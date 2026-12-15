import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/io.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/browser_kind.dart';
import '../core/linux_distribution.dart';
import '../core/protocol.dart';
import '../core/signaling_server.dart';
import 'media_hub.dart';

class SessionController extends ChangeNotifier {
  SessionController({
    this.redirect,
    this.checkCapture,
    this.browser = BrowserKind.other,
  });
  final BrowserKind browser;
  LinuxDistribution distribution = LinuxDistribution.other;
  final void Function(String address, String instance)? redirect;
  final String? Function()? checkCapture;
  String? captureRestriction;
  WebSocketChannel? _socket;
  Timer? _heartbeat;
  DateTime _lastMessage = DateTime.now();
  StreamSubscription<dynamic>? _subscription;
  SignalingServer? _server;
  SignalingServer? _standby;
  Map<String, dynamic>? _backup;
  String _name = '';
  String? _instance;
  bool waitingForHost = false;
  bool recovering = false;
  MediaHub? media;
  List<Member> members = [];
  String? selfId, hostId;
  String address = '';
  String roomName = '共享房间';
  String? error;
  bool busy = false, mediaBusy = false;
  int _epoch = 0;
  bool _disposed = false;
  Future<void> _work = Future.value();
  Future<void>? _leaving;
  bool get connected => selfId != null;
  bool get isHost => connected && selfId == hostId;
  bool get sharing => media?.sharing == true;
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Used by the isolated, disconnected room shown behind the web join form.
  void updatePreview(Map<String, dynamic>? data) {
    if (connected || busy || _disposed) return;
    final snapshot = (data?['members'] as List? ?? const [])
        .cast<Map<String, dynamic>>();
    final host = snapshot.indexWhere((entry) => entry['host'] == true);
    members = [
      for (final (index, entry) in snapshot.indexed)
        Member.fromJson({...entry, 'id': 'preview-$index'}),
    ];
    hostId = host < 0 ? null : 'preview-$host';
    roomName = data?['roomName'] as String? ?? '共享房间';
    error = data == null ? '暂时无法获取成员' : null;
    _changed();
  }

  void clearError() {
    error = null;
    _changed();
  }

  void _enqueue(Future<void> Function() action) {
    _work = _work.then((_) => action()).catchError((Object e) {
      error = '画面处理失败：$e';
      _changed();
    });
  }

  Future<void> connect({
    required String ip,
    required int port,
    required String name,
    required bool create,
    String? roomName,
    String? instance,
  }) async {
    if (busy || connected) return;
    busy = true;
    error = null;
    _changed();
    waitingForHost = false;
    final epoch = ++_epoch;

    try {
      if (create && !kIsWeb) {
        _server = SignalingServer(loadAsset: rootBundle.load);
        await _server!.start(ip, port, name: roomName ?? '$name的房间');
      }
      _name = name;
      if (!kIsWeb && Platform.isLinux) {
        distribution = await LinuxDistribution.local;
      }
      await _attach(
        '$ip:${_server?.port ?? port}',
        epoch,
        token: _server?.hostToken,
        instance: instance,
      );
    } catch (e) {
      await leave(reason: _connectionError(e));
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> _attach(
    String target,
    int epoch, {
    String? token,
    String? instance,
  }) async {
    final welcome = Completer<void>();
    final scheme = kIsWeb && Uri.base.scheme == 'https' ? 'wss' : 'ws';
    final url = Uri.parse('$scheme://$target/signal');
    final socket = kIsWeb
        ? WebSocketChannel.connect(url)
        : IOWebSocketChannel.connect(
            url,
            pingInterval: const Duration(seconds: 10),
            connectTimeout: const Duration(seconds: 3),
          );
    if (epoch != _epoch) {
      await socket.sink.close();
      throw StateError('房间已离开');
    }
    _socket = socket;
    _subscription = socket.stream.listen(
      (raw) {
        _lastMessage = DateTime.now();
        if (epoch != _epoch || _socket != socket) return;
        try {
          final data = decodeMessage(raw);
          switch (data['type']) {
            case 'welcome':
              captureRestriction = checkCapture?.call();
              address = target;
              _instance = data['instance'] as String?;
              _backup = data['backup'] as Map<String, dynamic>?;
              roomName = data['roomName'] as String? ?? '共享房间';
              selfId = data['selfId'] as String;
              hostId = data['hostId'] as String;
              media?.selfId = selfId!;
              media ??= MediaHub(
                selfId: selfId!,
                send: _send,
                changed: _changed,
                onCaptureEnded: () => unawaited(stopSharing()),
              );
              members = _readMembers(data);
              if (sharing) {
                _send({
                  'type': 'sharing',
                  'active': true,
                  'generation': media!.generation,
                });
              }
              if (!kIsWeb && token == null && data['localIp'] is String) {
                unawaited(_prepareStandby(data['localIp'] as String, epoch));
              }
              if (!welcome.isCompleted) welcome.complete();
              _changed();
            case 'members':
              _backup = data['backup'] as Map<String, dynamic>?;
              final snapshot = _readMembers(data);
              _enqueue(() async {
                if (epoch != _epoch) return;
                members = snapshot;
                await media?.sync(members);
                _changed();
              });
            case 'relay':
              _enqueue(() async {
                if (epoch == _epoch) await media?.signal(data, members);
              });
            case 'error':
              waitingForHost = data['code'] == 'host-pending';
              error = data['message'] as String? ?? '房间通信失败';
              if (!welcome.isCompleted) {
                welcome.completeError(StateError(error!));
              }
              _changed();
            case 'server-closing':
              unawaited(leave(reason: '主机已结束房间'));
          }
        } catch (e) {
          if (!welcome.isCompleted) welcome.completeError(e);
        }
      },
      onDone: () {
        if (!welcome.isCompleted) {
          welcome.completeError(StateError('主机关闭了连接'));
        } else if (epoch == _epoch && _socket == socket && connected) {
          unawaited(_recover(epoch));
        }
      },
      onError: (Object e) {
        if (!welcome.isCompleted) {
          welcome.completeError(e);
        } else if (epoch == _epoch && _socket == socket && connected) {
          unawaited(_recover(epoch));
        }
      },
    );
    _send({
      'type': 'hello',
      'platform': kIsWeb ? 'web' : Platform.operatingSystem,
      if (kIsWeb) 'browser': browser.name,
      if (distribution != LinuxDistribution.other)
        'distribution': distribution.name,
      'version': protocolVersion,
      'name': _name,
      'hostToken': ?token,
      'instance': ?instance,
    });
    unawaited(
      socket.ready.catchError((Object e) {
        if (!welcome.isCompleted) welcome.completeError(e);
      }),
    );
    await welcome.future.timeout(const Duration(seconds: 8));
    if (kIsWeb && epoch == _epoch) {
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 5), (_) {
        if (DateTime.now().difference(_lastMessage).inSeconds > 20) {
          unawaited(_recover(epoch));
        } else {
          _send({'type': 'ping'});
        }
      });
    }
  }

  Future<void> _prepareStandby(String ip, int epoch) async {
    final standby = _standby ?? SignalingServer(loadAsset: rootBundle.load);
    try {
      if (_standby == null) await standby.start(ip, 0, name: roomName);
      if (epoch != _epoch) {
        if (!identical(_standby, standby)) await standby.close();
        return;
      }
      _standby = standby;
      _send({
        'type': 'backup-ready',
        'port': standby.port,
        'instance': standby.instanceId,
      });
    } on SocketException {
      // A member unable to listen can still follow the selected backup.
    }
  }

  Future<void> _recover(int epoch) async {
    if (epoch != _epoch || recovering) return;
    final backup = _backup;
    if (backup == null || isHost) {
      await leave(reason: '与主机断开连接，没有可用的备用主机');
      return;
    }
    _heartbeat?.cancel();
    recovering = true;
    final recoveryEpoch = ++_epoch;
    final promote = backup['id'] == selfId;
    final original = address;
    final originalInstance = _instance;
    _changed();
    try {
      await _work;
      if (recoveryEpoch != _epoch) return;
      await _subscription?.cancel();
      unawaited(_socket?.sink.close());
      _socket = null;
      await media?.resetConnections();
      for (
        var attempt = 0;
        attempt < 16 && recoveryEpoch == _epoch;
        attempt++
      ) {
        final retryOriginal = attempt == 0;
        if (!retryOriginal && redirect != null) {
          redirect!(backup['address'] as String, backup['instance'] as String);
          return;
        }
        if (!retryOriginal && promote && _server == null) {
          _server = _standby;
          _standby = null;
        }
        try {
          await _attach(
            retryOriginal ? original : backup['address'] as String,
            recoveryEpoch,
            instance: retryOriginal
                ? originalInstance
                : backup['instance'] as String,
            token: retryOriginal ? null : _server?.hostToken,
          );
          error = null;
          return;
        } catch (_) {
          if (recoveryEpoch != _epoch) return;
          final socket = _socket;
          _socket = null;
          await _subscription?.cancel();
          unawaited(socket?.sink.close());
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      if (recoveryEpoch == _epoch) await leave(reason: '无法连接备用主机，请检查网络');
    } catch (e) {
      if (recoveryEpoch == _epoch) await leave(reason: '房间恢复失败：$e');
    } finally {
      if (recoveryEpoch == _epoch) {
        recovering = false;
        _changed();
      }
    }
  }

  List<Member> _readMembers(Map<String, dynamic> data) =>
      (data['members'] as List)
          .map((m) => Member.fromJson(Map<String, dynamic>.from(m as Map)))
          .toList();

  String _connectionError(Object e) {
    if (e is TimeoutException) return '连接超时，请确认主机地址、网络和防火墙设置';
    if (e is SocketException) {
      return '无法连接：请确认所选网卡可用、主机已创建房间，且端口未被占用。${e.osError?.message ?? ''}';
    }
    return '加入失败：$e';
  }

  void _send(Map<String, dynamic> data) {
    _socket?.sink.add(jsonEncode(data));
  }

  Future<void> startSharing(
    DesktopCapturerSource? source,
    ShareQuality quality,
  ) async {
    if (recovering || !connected || mediaBusy || sharing) return;
    mediaBusy = true;
    error = null;
    _changed();
    final epoch = _epoch;
    final hub = media!;
    final done = Completer<void>();
    _enqueue(() async {
      try {
        if (epoch != _epoch) return;
        captureRestriction = checkCapture?.call();
        if (captureRestriction != null) {
          error = captureRestriction;
          return;
        }
        await hub.start(source, quality);
        if (!hub.sharing) return;
        if (epoch != _epoch) {
          await hub.stop();
          return;
        }
        _send({
          'type': 'sharing',
          'active': true,
          'generation': hub.generation,
        });
      } catch (e) {
        error = '无法共享屏幕：$e';
      } finally {
        mediaBusy = false;
        _changed();
        done.complete();
      }
    });
    await done.future;
  }

  Future<void> stopSharing() async {
    if (mediaBusy || !sharing) return;
    mediaBusy = true;
    _changed();
    final hub = media;
    final done = Completer<void>();
    _enqueue(() async {
      try {
        _send({'type': 'sharing', 'active': false, 'generation': ''});
        await hub?.stop();
      } finally {
        mediaBusy = false;
        _changed();
        done.complete();
      }
    });
    await done.future;
  }

  Future<void> leave({String? reason}) =>
      _leaving ??= _leave(reason).whenComplete(() => _leaving = null);

  Future<void> _leave(String? reason) async {
    ++_epoch;
    recovering = false;
    _heartbeat?.cancel();
    _backup = null;
    busy = true;
    final hub = media;
    final socket = _socket;
    final server = _server;
    final subscription = _subscription;
    media = null;
    _socket = null;
    _server = null;
    _subscription = null;
    selfId = null;
    hostId = null;
    members = [];
    error = reason;
    _changed();
    final standby = _standby;
    _standby = null;
    await server?.close(ended: reason == null);
    await standby?.close();
    await subscription?.cancel();
    unawaited(socket?.sink.close());
    await _work;
    await hub?.close();
    mediaBusy = false;
    busy = false;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(leave());
    super.dispose();
  }
}
