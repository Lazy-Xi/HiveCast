import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import 'browser_kind.dart';
import 'linux_distribution.dart';
import 'protocol.dart';
import 'room_listener.dart';

class _Guest {
  _Guest(this.socket, this.ip);
  final String ip;
  String? backupInstance;
  int? backupPort;
  String? backupPin;
  final WebSocket socket;
  Member? member;
  Timer? deadline;
  int messages = 0;
  bool hidden = false;
  DateTime window = DateTime.now();
}

/// Owns membership and relays signaling only. No media passes through this server.
class SignalingServer {
  SignalingServer({this.loadAsset, this.onRenew});
  final void Function()? onRenew;
  RoomListener? _listener;
  String get pin => _listener!.pin;
  final Future<ByteData> Function(String)? loadAsset;
  final _assetTags = <String, String>{};
  final instanceId = newId();
  HttpServer? _server;
  final Set<_Guest> _guests = {};
  String? _hostId;
  String? _hostToken;
  bool _closing = false;
  Future<void>? _closeTask;
  String roomName = '共享房间';
  int get port => _server!.port;
  String get hostToken => _hostToken!;

  Future<void> start(String ip, int port, {String? name}) async {
    if (name != null) {
      if (name.trim().isEmpty || name.trim().length > 64) {
        throw const FormatException('房间名称需为 1–64 个字符');
      }
      roomName = name.trim();
    }
    if (_closing || _listener != null) throw StateError('房间服务已启动或关闭');
    final listener = await RoomListener.bind(ip, port, () {
      for (final guest in _guests) {
        if (guest.member != null) {
          _send(guest, {'type': 'certificate', 'pin': pin});
        }
      }
      onRenew?.call();
    });
    if (_closing || _listener != null) {
      await listener.close();
      throw StateError('房间服务已关闭');
    }
    _listener = listener;
    try {
      _server = HttpServer.listenOn(listener);
      _hostToken = newId();
      _server!.listen((request) async {
        try {
          final origin = request.headers.value('origin');
          if (origin != null && origin != request.requestedUri.origin) {
            request.response.statusCode = HttpStatus.forbidden;
            await request.response.close();
            return;
          }
          if (!_closing &&
              request.uri.path != '/signal' &&
              (request.method == 'GET' || request.method == 'HEAD')) {
            if (request.uri.path == '/api/room') {
              await _servePreview(request);
            } else {
              await _servePage(request);
            }
            return;
          }
          if (_closing ||
              request.uri.path != '/signal' ||
              !WebSocketTransformer.isUpgradeRequest(request)) {
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
            return;
          }
          final ip = request.connectionInfo!.remoteAddress.address;
          final socket = await WebSocketTransformer.upgrade(request);
          if (_closing) {
            await socket.close(1008, '房间已结束');
            return;
          }
          socket.pingInterval = const Duration(seconds: 10);
          final guest = _Guest(socket, ip);
          _guests.add(guest);
          guest.deadline = Timer(
            const Duration(seconds: 5),
            () => socket.close(1008, '加入超时'),
          );
          socket.listen(
            (raw) => _receive(guest, raw),
            onDone: () => _remove(guest),
            onError: (Object _) => _remove(guest),
            cancelOnError: true,
          );
        } catch (_) {
          // Malformed HTTP upgrades must not stop the listening server.
        }
      });
    } catch (_) {
      await close(ended: false);
      rethrow;
    }
  }

  // No guest registration, signaling IDs, stream generations or failover data.
  Future<void> _servePreview(HttpRequest request) async {
    final response = request.response;
    response.headers
      ..contentType = ContentType.json
      ..set('Cache-Control', 'no-store')
      ..set('Cross-Origin-Resource-Policy', 'same-origin')
      ..set('X-Content-Type-Options', 'nosniff');
    if (_hostId == null) {
      response.statusCode = HttpStatus.serviceUnavailable;
    } else if (request.method == 'GET') {
      response.write(
        jsonEncode({
          'roomName': roomName,
          'members': [
            for (final guest in _guests)
              if (guest.member case final member?)
                {
                  'name': member.name,
                  'host': member.id == _hostId,
                  'platform': member.platform,
                  'browser': member.browser.name,
                  'distribution': member.distribution.name,
                  'sharing': member.sharing,
                },
          ],
        }),
      );
    }
    await response.close();
  }

  Future<void> _servePage(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path == '/'
        ? 'index.html'
        : request.uri.path.substring(1);
    final key = base64Url.encode(utf8.encode(path));
    final mime = switch (path.split('.').last) {
      'html' => 'text/html; charset=utf-8',
      'js' => 'text/javascript; charset=utf-8',
      'wasm' => 'application/wasm',
      'json' => 'application/json',
      'png' => 'image/png',
      'ttf' => 'font/ttf',
      'otf' => 'font/otf',
      _ => 'application/octet-stream',
    };
    try {
      if (loadAsset == null || key.length > 240) throw const FormatException();
      final data = await loadAsset!('assets/web/$key.gz');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final tag = _assetTags.putIfAbsent(
        key,
        () => '"${sha256.convert(bytes)}"',
      );
      response.headers
        ..set('Content-Type', mime)
        ..set('ETag', tag)
        ..set('Cache-Control', 'no-cache')
        ..set('X-Content-Type-Options', 'nosniff')
        ..set('X-Frame-Options', 'DENY');
      final matches = request.headers['if-none-match']?.any(
        (line) => line
            .split(',')
            .any(
              (v) =>
                  v.trim() == '*' ||
                  v.trim().replaceFirst(RegExp(r'^W/'), '') == tag,
            ),
      );
      if (matches == true) {
        response.statusCode = HttpStatus.notModified;
      } else {
        response.headers.set('Content-Encoding', 'gzip');
        response.contentLength = bytes.length;
        if (request.method != 'HEAD') response.add(bytes);
      }
    } catch (_) {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }

  void _send(_Guest guest, Map<String, dynamic> data) {
    if (guest.socket.readyState == WebSocket.open) {
      guest.socket.add(jsonEncode(data));
    }
  }

  List<Map<String, dynamic>> get _members => [
    for (final guest in _guests)
      if (guest.member != null) guest.member!.toJson(),
  ];

  Map<String, dynamic>? get _backup {
    for (final guest in _guests) {
      if (guest.member != null &&
          guest.member!.id != _hostId &&
          guest.backupPort != null) {
        return {
          'id': guest.member!.id,
          'address': '${guest.ip}:${guest.backupPort}',
          'instance': guest.backupInstance,
          'pin': guest.backupPin,
        };
      }
    }
    return null;
  }

  void _broadcast() {
    for (final guest in _guests) {
      if (guest.member != null) {
        _send(guest, {
          'type': 'members',
          'members': _members,
          'backup': _backup,
        });
      }
    }
  }

  void _receive(_Guest guest, dynamic raw) {
    try {
      if (DateTime.now().difference(guest.window).inSeconds >= 1) {
        guest.window = DateTime.now();
        guest.messages = 0;
      }
      if (++guest.messages > 200) throw const FormatException('消息过于频繁');
      final data = decodeMessage(raw);
      if (guest.member == null) {
        if (data['type'] != 'hello' || data['version'] != protocolVersion) {
          throw const FormatException('应用版本不兼容');
        }
        if (data['instance'] != null && data['instance'] != instanceId) {
          throw const FormatException('房间已更换');
        }
        final name = data['name'];
        if (name is! String || name.trim().isEmpty || name.trim().length > 32) {
          throw const FormatException('设备名称需为 1–32 个字符');
        }
        final isHost = data['hostToken'] == _hostToken && _hostId == null;
        if (_hostId == null && !isHost) throw const FormatException('主机尚未就绪');
        final platform = data['platform'];
        guest.member = Member(
          id: newId(),
          name: name.trim(),
          distribution: platform == 'linux'
              ? LinuxDistribution.parse(data['distribution'])
              : LinuxDistribution.other,
          browser: platform == 'web'
              ? BrowserKind.parse(data['browser'])
              : BrowserKind.other,
          platform:
              const ['windows', 'linux', 'android', 'web'].contains(platform)
              ? platform as String
              : '',
        );
        if (isHost) _hostId = guest.member!.id;
        guest.deadline?.cancel();
        _send(guest, {
          'type': 'welcome',
          'localIp': guest.ip,
          'instance': instanceId,
          'backup': _backup,
          'selfId': guest.member!.id,
          'hostId': _hostId,
          'roomName': roomName,
          'members': _members,
        });
        _broadcast();
        return;
      }
      final member = guest.member!;
      switch (data['type']) {
        case 'ping':
          final hidden = data['hidden'];
          if (member.platform == 'web' &&
              hidden is bool &&
              guest.hidden != hidden) {
            guest.hidden = hidden;
            guest.socket.pingInterval = Duration(seconds: hidden ? 60 : 10);
          }
          _send(guest, {'type': 'pong'});
        case 'backup-ready':
          if (member.platform == 'web') {
            throw const FormatException('浏览器不能接替主机');
          }
          final port = data['port'];
          final pin = data['pin'];
          final instance = data['instance'];
          if (pin is! String ||
              !RegExp(r'^[0-9a-f]{64}$').hasMatch(pin) ||
              port is! int ||
              port < 1024 ||
              port > 65535 ||
              instance is! String ||
              !RegExp(r'^[0-9a-f]{32}$').hasMatch(instance)) {
            throw const FormatException('无效备用地址');
          }
          guest.backupPin = pin;
          guest.backupPort = port;
          guest.backupInstance = instance;
          _broadcast();
        case 'sharing':
          final active = data['active'];
          final generation = data['generation'];
          if (active is! bool ||
              generation is! String ||
              generation.length > 64 ||
              (active && generation.isEmpty)) {
            throw const FormatException('无效共享状态');
          }
          guest.member = Member(
            id: member.id,
            name: member.name,
            platform: member.platform,
            browser: member.browser,
            distribution: member.distribution,
            sharing: active,
            generation: active ? generation : '',
          );
          _broadcast();
        case 'relay':
          final target = _guests
              .where((g) => g.member?.id == data['to'])
              .firstOrNull;
          if (target == null || target == guest) return;
          final kind = data['kind'];
          if (!['offer', 'answer', 'ice'].contains(kind) ||
              data['payload'] is! Map) {
            throw const FormatException('无效连接消息');
          }
          final publisher = data['publisher'];
          if (publisher != member.id && publisher != target.member!.id) return;
          final source = publisher == member.id ? member : target.member!;
          if (!source.sharing || source.generation != data['generation']) {
            return;
          }
          if ((kind == 'offer' && publisher != member.id) ||
              (kind == 'answer' && publisher == member.id)) {
            return;
          }
          _send(target, {...data, 'from': member.id});
        default:
          throw const FormatException('未知消息类型');
      }
    } catch (e) {
      _send(guest, {
        'type': 'error',
        if (_hostId == null && e is FormatException && e.message == '主机尚未就绪')
          'code': 'host-pending',
        'message': e is FormatException ? e.message : '消息处理失败',
      });
      unawaited(guest.socket.close(1008, '协议错误'));
    }
  }

  void _remove(_Guest guest) {
    guest.deadline?.cancel();
    if (!_guests.remove(guest) || _closing) return;
    if (guest.member != null && guest.member!.id == _hostId) {
      unawaited(close(ended: false));
    } else {
      _broadcast();
    }
  }

  Future<void> close({bool ended = true}) => _closeTask ??= _shutdown(ended);

  Future<void> _shutdown(bool ended) async {
    _closing = true;
    final listener = _listener;
    _listener = null;
    final server = _server;
    _server = null;
    _hostToken = null;
    final guests = _guests.toList();
    _guests.clear();
    for (final guest in guests) {
      guest.deadline?.cancel();
      if (ended) _send(guest, {'type': 'server-closing'});
    }
    await Future.wait<void>([
      if (listener != null) listener.close().then<void>((_) {}),
      if (server != null) server.close(force: true).then<void>((_) {}),
      for (final guest in guests)
        guest.socket
            .close(1001, '主机已结束会话')
            .then<void>((_) {})
            .timeout(const Duration(seconds: 2), onTimeout: () {}),
    ]);
  }
}
