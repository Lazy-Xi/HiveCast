import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/core/signaling_server.dart';
import 'package:hivecast/session/session_controller.dart';

class Client {
  Client(this.socket) {
    socket.listen((raw) {
      messages.add(decodeMessage(raw));
    }, onDone: () => closed = true);
  }
  final WebSocket socket;
  final List<Map<String, dynamic>> messages = [];
  bool closed = false;
  String get id =>
      messages.firstWhere((m) => m['type'] == 'welcome')['selfId'] as String;
  void send(Map<String, dynamic> data) => socket.add(jsonEncode(data));
  Future<Map<String, dynamic>> waitFor(
    bool Function(Map<String, dynamic>) match,
  ) async {
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(deadline)) {
      final found = messages.where(match).firstOrNull;
      if (found != null) return found;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('等待信令超时: $messages');
  }
}

void main() {
  late SignalingServer server;
  late List<Client> clients;
  HttpClient trustedClient() {
    final client = HttpClient()
      ..badCertificateCallback = (cert, host, port) =>
          host == '127.0.0.1' &&
          port == server.port &&
          sha256.convert(cert.der).toString() == server.pin;
    addTearDown(() => client.close(force: true));
    return client;
  }

  Future<Client> join(String name, {bool host = false}) async {
    final c = Client(
      await WebSocket.connect(
        'wss://127.0.0.1:${server.port}/signal',
        customClient: trustedClient(),
      ),
    );
    clients.add(c);
    c.send({
      'type': 'hello',
      'version': 1,
      'name': name,
      if (host) 'hostToken': server.hostToken,
    });
    await c.waitFor((m) => m['type'] == 'welcome');
    return c;
  }

  setUp(() async {
    server = SignalingServer(
      loadAsset: (key) async {
        if (key !=
            'assets/web/${base64Url.encode(utf8.encode('index.html'))}.gz') {
          throw const FormatException();
        }
        return ByteData.sublistView(
          Uint8List.fromList(gzip.encode(utf8.encode('HiveCast'))),
        );
      },
    );
    clients = [];
    await server.start('127.0.0.1', 0, name: '设计讨论');
  });
  tearDown(() async {
    for (final c in clients) {
      await c.socket.close();
    }
    await server.close();
  });

  test(
    'web entry works without a publisher and rejects other origins',
    () async {
      await join('host', host: true);
      final http = trustedClient();

      final base = Uri.parse('http://127.0.0.1:${server.port}');
      final page = await (await http.getUrl(base.resolve('/?instance=x')))
          .close();
      expect(page.redirects.single.statusCode, 307);
      expect(
        page.redirects.single.location,
        base.replace(scheme: 'https', path: '/', query: 'instance=x'),
      );
      expect(page.statusCode, 200);
      expect(page.headers.contentType?.mimeType, 'text/html');
      expect(await utf8.decoder.bind(page).join(), 'HiveCast');
      final tag = page.headers.value('etag')!;
      final url = base.replace(scheme: 'https', path: '/');
      final repeat = await http.getUrl(url);
      repeat.headers.set('if-none-match', '"old", W/$tag');
      final cached = await repeat.close();
      expect(cached.statusCode, 304);
      expect(cached.headers.value('etag'), tag);
      expect(await cached.toList(), isEmpty);
      final stale = await http.getUrl(url);
      stale.headers.set('if-none-match', '"old"');
      expect(await utf8.decoder.bind(await stale.close()).join(), 'HiveCast');
      final missing = await (await http.getUrl(base.resolve('/pubspec.yaml')))
          .close();
      expect(missing.statusCode, 404);
      final request = await http.getUrl(
        base.replace(scheme: 'https', path: '/signal'),
      );
      request.headers.set('origin', 'http://other.invalid');
      expect((await request.close()).statusCode, 403);
      final ws = await WebSocket.connect(
        'wss://127.0.0.1:${server.port}/signal',
        headers: {'Origin': 'https://127.0.0.1:${server.port}'},
        customClient: http,
      );
      await ws.close();
      await expectLater(
        WebSocket.connect('ws://127.0.0.1:${server.port}/signal'),
        throwsA(isA<WebSocketException>()),
      );
    },
  );

  test('shutdown closes idle sockets and reopening generates a fresh IP certificate', () async {
    final port = server.port;
    final first = server.pin;
    final tls = await SecureSocket.connect(
      '127.0.0.1',
      port,
      onBadCertificate: (cert) => sha256.convert(cert.der).toString() == first,
    );
    final cert = tls.peerCertificate!;
    expect(cert.subject, contains('127.0.0.1'));
    expect(cert.der, containsAllInOrder([0x87, 4, 127, 0, 0, 1]));
    tls.destroy();
    final idle = await Socket.connect('127.0.0.1', port);
    addTearDown(idle.destroy);
    final done = idle.drain<void>();
    await Future.wait([server.close(), server.close()]);
    await done.timeout(const Duration(seconds: 2));
    server = SignalingServer();
    await server.start('127.0.0.1', port);
    expect(server.pin, isNot(first));
    await join('host', host: true);
  });

  test('close during key generation cannot leave a listener behind', () async {
    final port = server.port;
    await server.close();
    final pending = SignalingServer();
    final started = expectLater(
      pending.start('127.0.0.1', port),
      throwsStateError,
    );
    await pending.close();
    await started;
    final probe = await ServerSocket.bind('127.0.0.1', port);
    await probe.close();
  });

  test('unexpected disconnect redirects to the elected instance', () async {
    final host = await join('host', host: true);
    final backup = await join('backup');
    final instance = newId();
    backup.send({
      'type': 'backup-ready',
      'port': 49671,
      'pin': server.pin,
      'instance': instance,
    });
    await host.waitFor((m) => m['backup'] != null);
    final redirected = Completer<(String, String)>();
    final page = SessionController(
      redirect: (address, id) => redirected.complete((address, id)),
    );
    addTearDown(page.leave);
    await page.connect(
      ip: '127.0.0.1',
      port: server.port,
      name: 'page',
      create: false,
    );
    await host.socket.close();
    expect(await redirected.future.timeout(const Duration(seconds: 8)), (
      '127.0.0.1:49671',
      instance,
    ));
  });

  test('browser visibility changes preserve membership and sharing', () async {
    final host = await join('host', host: true);
    final viewer = Client(
      await WebSocket.connect(
        'wss://127.0.0.1:${server.port}/signal',
        customClient: trustedClient(),
      ),
    );
    clients.add(viewer);
    viewer.send({
      'type': 'hello',
      'version': 1,
      'name': 'Alex',
      'platform': 'web',
      'browser': 'edge',
    });
    await viewer.waitFor((m) => m['type'] == 'welcome');
    viewer.send({'type': 'sharing', 'active': true, 'generation': 'stream'});
    final snapshot = await host.waitFor(
      (m) =>
          m['type'] == 'members' &&
          (m['members'] as List).last['sharing'] == true,
    );
    final member = (snapshot['members'] as List).last as Map;
    expect(member['name'], 'Alex');
    expect(member['platform'], 'web');
    expect(member['browser'], 'edge');
    for (final hidden in [true, false]) {
      viewer.messages.removeWhere((m) => m['type'] == 'pong');
      viewer.send({'type': 'ping', 'hidden': hidden});
      await viewer.waitFor((m) => m['type'] == 'pong');
      expect(viewer.closed, isFalse);
    }
    host.messages.clear();
    viewer.send({'type': 'sharing', 'active': false, 'generation': ''});
    await host.waitFor(
      (m) =>
          m['type'] == 'members' &&
          (m['members'] as List).any(
            (e) =>
                e['id'] == member['id'] &&
                e['browser'] == 'edge' &&
                e['sharing'] == false,
          ),
    );
  });

  test('IPv4 validation and protocol shape', () {
    expect(RoomAddress.tryParse('192.168.1.12:45900')?.port, 45900);
    expect(RoomAddress.tryParse('192.168.1.12')?.port, defaultPort);
    expect(RoomAddress.tryParse('192.168.1.12:abc'), isNull);
    expect(isIPv4('192.168.1.20'), isTrue);
    for (final value in ['0.0.0.0', '999.1.1.1', '::1', 'hello', '224.0.0.1']) {
      expect(isIPv4(value), isFalse);
    }
    expect(() => decodeMessage('[1]'), throwsFormatException);
    expect(() => decodeMessage({'type': 'hello'}), throwsFormatException);
  });

  test(
    'no member cap: twelve clients join with authoritative membership',
    () async {
      final host = await join('host', host: true);
      for (var i = 0; i < 11; i++) {
        await join('device $i');
      }
      final snapshot = await host.waitFor(
        (m) => m['type'] == 'members' && (m['members'] as List).length == 12,
      );
      final members = snapshot['members'] as List;
      expect(members.map((m) => (m as Map)['id']).toSet().length, 12);
      expect(clients.last.messages.first['hostId'], host.id);
      expect(members.every((m) => (m as Map)['sharing'] == false), isTrue);
    },
  );

  test('late join sees sharing; relay sender is authoritative; stale generation is dropped', () async {
    final host = await join('host', host: true);
    host.send({'type': 'sharing', 'active': true, 'generation': 'g1'});
    await host.waitFor(
      (m) =>
          m['type'] == 'members' &&
          (m['members'] as List).any((v) => (v as Map)['sharing'] == true),
    );
    final viewer = await join('viewer');
    final welcome = viewer.messages.first;
    expect(welcome['roomName'], '设计讨论');
    expect(((welcome['members'] as List).first as Map)['generation'], 'g1');
    host.send({
      'type': 'relay',
      'from': 'spoof',
      'to': viewer.id,
      'publisher': host.id,
      'generation': 'g1',
      'kind': 'offer',
      'payload': {'sdp': 'test', 'type': 'offer'},
    });
    final offer = await viewer.waitFor((m) => m['type'] == 'relay');
    expect(offer['from'], host.id);
    host.send({'type': 'sharing', 'active': false, 'generation': ''});
    await host.waitFor(
      (m) =>
          m['type'] == 'members' &&
          (m['members'] as List).length == 2 &&
          (m['members'] as List).every((v) => (v as Map)['sharing'] == false),
    );
    host.send({
      'type': 'relay',
      'to': viewer.id,
      'publisher': host.id,
      'generation': 'g1',
      'kind': 'offer',
      'payload': {'sdp': 'stale'},
    });
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(viewer.messages.where((m) => m['type'] == 'relay').length, 1);
  });

  test('member leaves; explicit room shutdown notifies guests', () async {
    final host = await join('host', host: true);
    final viewer = await join('viewer');
    await host.waitFor(
      (m) => m['type'] == 'members' && (m['members'] as List).length == 2,
    );
    host.messages.clear();
    await viewer.socket.close();
    await host.waitFor(
      (m) => m['type'] == 'members' && (m['members'] as List).length == 1,
    );
    final other = await join('other');
    await server.close();
    await other.waitFor((m) => m['type'] == 'server-closing');
  });

  test('host loss migrates survivors, accepts a late join and preserves explicit end', () async {
    final host = await join('host', host: true);
    final first = SessionController();
    final second = SessionController();
    final late = SessionController();
    addTearDown(() async {
      await late.leave();
      await second.leave();
      await first.leave();
    });
    Future<void> until(bool Function() condition) async {
      final deadline = DateTime.now().add(const Duration(seconds: 12));
      while (!condition()) {
        if (DateTime.now().isAfter(deadline)) {
          fail('房间状态超时：${first.error} / ${second.error} / ${late.error}');
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    await first.connect(
      ip: '127.0.0.1',
      port: server.port,
      name: 'first',
      create: false,
    );
    await host.waitFor((m) => m['backup']?['id'] == first.selfId);
    await second.connect(
      ip: '127.0.0.1',
      port: server.port,
      name: 'second',
      create: false,
    );
    await until(() => first.members.length == 3 && second.members.length == 3);
    final firstHub = first.media;
    final secondHub = second.media;
    await host.socket.close();
    await until(
      () =>
          first.isHost &&
          second.hostId == first.selfId &&
          first.members.length == 2 &&
          second.members.length == 2,
    );
    expect(first.media, same(firstHub));
    expect(second.media, same(secondHub));
    expect(second.roomName, '设计讨论');
    expect(first.address, second.address);
    final address = RoomAddress.tryParse(first.address)!;
    await late.connect(
      ip: address.ip,
      port: address.port,
      name: 'late',
      create: false,
    );
    await until(() => second.members.length == 3);
    await first.leave(reason: '模拟接替后的主机掉线');
    await until(
      () =>
          second.isHost &&
          late.hostId == second.selfId &&
          second.members.length == 2,
    );
    await second.leave();
    await until(() => !late.connected);
    expect(late.error, contains('结束'));
  });

  test('bad version is rejected without killing room', () async {
    await join('host', host: true);
    final bad = Client(
      await WebSocket.connect(
        'wss://127.0.0.1:${server.port}/signal',
        customClient: trustedClient(),
      ),
    );
    clients.add(bad);
    bad.send({'type': 'hello', 'version': 999, 'name': 'bad'});
    expect(
      (await bad.waitFor((m) => m['type'] == 'error'))['message'],
      contains('版本'),
    );
    await join('healthy');
  });

  test('watcher cannot issue offers for another publisher', () async {
    final host = await join('host', host: true);
    final viewer = await join('viewer');
    host.send({'type': 'sharing', 'active': true, 'generation': 'g1'});
    await viewer.waitFor(
      (m) =>
          m['type'] == 'members' &&
          (m['members'] as List).any((v) => (v as Map)['sharing'] == true),
    );
    viewer.send({
      'type': 'relay',
      'to': host.id,
      'publisher': host.id,
      'generation': 'g1',
      'kind': 'offer',
      'payload': {'sdp': 'spoof'},
    });
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(host.messages.where((m) => m['type'] == 'relay'), isEmpty);
  });
  test('preview shows current members without registering or exposing signaling data', () async {
    final host = await join('host', host: true);
    host.send({
      'type': 'sharing',
      'active': true,
      'generation': 'private-stream-id',
    });
    await host.waitFor(
      (m) =>
          m['type'] == 'members' &&
          (m['members'] as List).first['sharing'] == true,
    );
    final http = trustedClient();

    Future<List> preview() async {
      final response = await (await http.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/api/room'),
      )).close();
      expect(response.statusCode, 200);
      expect(response.headers.value('cache-control'), 'no-store');
      final body = await utf8.decoder.bind(response).join();
      expect(body, isNot(contains('private-stream-id')));
      expect(body, isNot(contains(host.id)));
      final json = jsonDecode(body) as Map;
      expect(json['roomName'], '设计讨论');
      expect(json.keys, unorderedEquals(['roomName', 'members']));
      return json['members'] as List;
    }

    final first = await preview();
    expect(first, hasLength(1));
    expect(first.single['host'], true);
    expect(first.single['sharing'], true);
    final peer = await join('viewer');
    expect((peer.messages.first['members'] as List), hasLength(2));
    expect((await preview()).map((m) => m['name']), ['host', 'viewer']);
  });
}
