import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'room_certificate.dart';

/// Only completed TLS connections reach HttpServer. Plain HTTP is limited to
/// a single redirect on the same IP and port, never a WebSocket upgrade.
class RoomListener extends Stream<Socket> implements ServerSocket {
  RoomListener._(this._raw, this._context, this.pin, this.onRenew) {
    _raw.listen(_accept, onError: _secure.addError, onDone: _secure.close);
    _schedule(const Duration(hours: 23));
  }
  final ServerSocket _raw;
  SecurityContext? _context;
  String pin;
  final void Function()? onRenew;
  Timer? _renewal;
  final _pending = <Socket, Timer>{};
  final _secure = StreamController<Socket>(sync: true);

  static Future<RoomListener> bind(
    String ip,
    int port,
    void Function()? onRenew,
  ) async {
    final (context, pin) = await roomContext(ip);
    return RoomListener._(
      await ServerSocket.bind(ip, port),
      context,
      pin,
      onRenew,
    );
  }

  void _schedule(Duration delay) {
    _renewal = Timer(delay, () async {
      try {
        final (context, next) = await roomContext(address.address);
        if (_context == null) return;
        _context = context;
        pin = next;
        onRenew?.call();
      } catch (_) {
        if (_context != null) _schedule(const Duration(minutes: 5));
        return;
      }
      if (_context != null) _schedule(const Duration(hours: 23));
    });
  }

  @override
  int get port => _raw.port;
  @override
  InternetAddress get address => _raw.address;
  @override
  StreamSubscription<Socket> listen(
    void Function(Socket)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _secure.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  void _drop(Socket socket) {
    _pending.remove(socket)?.cancel();
    socket.destroy();
  }

  void _accept(Socket socket) {
    if (_context == null || _pending.length >= 128) {
      socket.destroy();
      return;
    }
    _pending[socket] = Timer(const Duration(seconds: 8), () => _drop(socket));
    final header = StringBuffer();
    late final StreamSubscription<List<int>> sub;
    sub = socket.listen(
      (data) async {
        if (data.isEmpty) return;
        if (header.isEmpty && data.first == 0x16) {
          sub.pause();
          try {
            final tls = await SecureSocket.secureServer(
              socket,
              _context,
              bufferedData: data,
            );
            final timer = _pending.remove(socket);
            timer?.cancel();
            if (timer == null || _context == null) {
              tls.destroy();
              return;
            }
            _secure.add(tls);
          } catch (_) {
            _drop(socket);
          }
          return;
        }
        if (header.length + data.length > 16384) {
          _drop(socket);
          return;
        }
        header.write(latin1.decode(data));
        final raw = header.toString();
        if (!raw.contains('\r\n\r\n')) return;
        sub.pause();
        try {
          final line = raw.split('\r\n').first;
          final match = RegExp(r'^(GET|HEAD) (/[!-~]*) HTTP/1\.[01]$')
              .firstMatch(line);
          final path = match?.group(2);
          if (path == null || path.split('?').first == '/signal') {
            socket.write(
              'HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n',
            );
          } else {
            socket.write(
              'HTTP/1.1 307 Temporary Redirect\r\nLocation: https://${address.address}:$port$path\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Length: 0\r\n\r\n',
            );
          }
          await socket.flush();
          await socket.close();
        } catch (_) {
          // Peer disconnected during the redirect.
        } finally {
          _drop(socket);
        }
      },
      onError: (Object _) => _drop(socket),
      onDone: () => _drop(socket),
    );
  }

  @override
  Future<ServerSocket> close() async {
    _renewal?.cancel();
    _context = null;
    pin = '';
    for (final socket in _pending.keys.toList()) {
      _drop(socket);
    }
    await _raw.close();
    return this;
  }
}
