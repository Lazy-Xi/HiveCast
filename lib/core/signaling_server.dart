import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'protocol.dart';

class _Guest {
  _Guest(this.socket, this.ip);
  final String ip;
  String? backupInstance;
  int? backupPort;
  final WebSocket socket;
  Member? member;
  Timer? deadline;
  int messages = 0;
  DateTime window = DateTime.now();
}

/// Owns membership and relays signaling only. No media passes through this server.
class SignalingServer {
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
    _server = await HttpServer.bind(ip, port);
    _hostToken = newId();
    _server!.listen((request) async {
      try {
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
          platform: const ['windows', 'linux', 'android'].contains(platform)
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
        case 'backup-ready':
          final port = data['port'];
          final instance = data['instance'];
          if (port is! int ||
              port < 1024 ||
              port > 65535 ||
              instance is! String ||
              !RegExp(r'^[0-9a-f]{32}$').hasMatch(instance)) {
            throw const FormatException('无效备用地址');
          }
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
    final guests = _guests.toList();
    _guests.clear();
    for (final guest in guests) {
      guest.deadline?.cancel();
      if (ended) _send(guest, {'type': 'server-closing'});
    }
    await Future.wait(guests.map((g) => g.socket.close(1001, '主机已结束会话')));
    await _server?.close(force: true);
  }
}
