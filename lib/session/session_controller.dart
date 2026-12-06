import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/protocol.dart';
import '../core/signaling_server.dart';
import 'media_hub.dart';

class SessionController extends ChangeNotifier {
  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  SignalingServer? _server;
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
  }) async {
    if (busy || connected) return;
    busy = true;
    error = null;
    _changed();
    final epoch = ++_epoch;
    final welcome = Completer<void>();
    try {
      if (create) {
        _server = SignalingServer();
        await _server!.start(ip, port, name: roomName ?? '$name的房间');
      }
      address = '$ip:$port';
      _socket = await WebSocket.connect('ws://$address/signal')
          .timeout(const Duration(seconds: 8));
      _socket!.pingInterval = const Duration(seconds: 10);
      _subscription = _socket!.listen(
        (raw) {
          if (epoch != _epoch) return;
          try {
            final data = decodeMessage(raw);
            switch (data['type']) {
              case 'welcome':
                this.roomName = data['roomName'] as String? ?? '共享房间';
                selfId = data['selfId'] as String;
                hostId = data['hostId'] as String;
                media = MediaHub(
                  selfId: selfId!,
                  send: _send,
                  changed: _changed,
                  onCaptureEnded: () => unawaited(stopSharing()),
                );
                members = _readMembers(data);
                if (!welcome.isCompleted) welcome.complete();
                _changed();
              case 'members':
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
          }
          if (epoch == _epoch && connected) {
            unawaited(leave(reason: error ?? '与主机断开连接，请检查网络后重新加入'));
          }
        },
        onError: (Object e) {
          if (!welcome.isCompleted) welcome.completeError(e);
          if (epoch == _epoch && connected) unawaited(leave(reason: '连接中断：$e'));
        },
      );
      _send({
        'type': 'hello',
        'version': protocolVersion,
        'name': name,
        if (create) 'hostToken': _server!.hostToken,
      });
      await welcome.future.timeout(const Duration(seconds: 8));
    } catch (e) {
      await leave(reason: _connectionError(e));
    } finally {
      busy = false;
      _changed();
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
    if (_socket?.readyState == WebSocket.open) _socket!.add(jsonEncode(data));
  }

  Future<void> startSharing(
    DesktopCapturerSource source,
    ShareQuality quality,
  ) async {
    if (!connected || mediaBusy || sharing) return;
    mediaBusy = true;
    error = null;
    _changed();
    final epoch = _epoch;
    final hub = media!;
    final done = Completer<void>();
    _enqueue(() async {
      try {
        if (epoch != _epoch) return;
        await hub.start(source, quality);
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
    if (busy && selfId == null && _socket == null && _server == null) return;
    ++_epoch;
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
    await subscription?.cancel();
    await socket?.close();
    await server?.close();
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
