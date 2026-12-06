import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/session/media_hub.dart';
import 'package:hivecast/session/session_controller.dart';

// Run once per device with INTEROP_ADDRESS set to the desktop's bind address
// (desktop) or its reachable address (Android). Accept Android's two projection
// prompts, and stop the first projection using the Android system UI.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const ip = String.fromEnvironment('INTEROP_ADDRESS');
  const port = int.fromEnvironment('INTEROP_PORT', defaultValue: 47659);
  testWidgets(
    'desktop and Android exchange screens and Android takes over',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: Text('HiveCast 互联测试'))),
        ),
      );
      final s = SessionController();
      final late = SessionController();
      final mobile = Platform.isAndroid;
      Future<void> until(String label, bool Function() done) async {
        final deadline = DateTime.now().add(const Duration(minutes: 4));
        while (!done()) {
          if (DateTime.now().isAfter(deadline)) {
            fail(
              '$label: ${s.error}, members=${s.members.map((m) => m.name)}, media=${s.media?.errors}',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        debugPrint('HiveCast interop: $label');
      }

      bool received(SessionController peer, String name) {
        final source = peer.members
            .where((m) => m.name == name && m.sharing)
            .firstOrNull;
        return source != null &&
            (peer.media?.rendererFor(source.id)?.videoWidth ?? 0) > 0;
      }

      try {
        if (mobile) {
          final deadline = DateTime.now().add(const Duration(minutes: 4));
          debugPrint('HiveCast interop: waiting for desktop host');
          while (true) {
            try {
              final probe = await Socket.connect(
                ip,
                port,
                timeout: const Duration(seconds: 2),
              );
              probe.destroy();
              break;
            } on SocketException {
              if (DateTime.now().isAfter(deadline)) rethrow;
              await Future<void>.delayed(const Duration(seconds: 1));
            }
          }
        }
        await s.connect(
          ip: ip,
          port: port,
          name: mobile ? 'Android' : 'Desktop',
          create: !mobile,
        );
        expect(s.connected, isTrue, reason: s.error);
        expect(s.sharing, isFalse);
        if (!mobile) {
          final screens = await desktopCapturer.getSources(
            types: [SourceType.Screen],
          );
          await s.startSharing(screens.first, ShareQuality.smooth);
          expect(s.sharing, isTrue, reason: s.error);
          debugPrint('HiveCast interop: desktop ready');
          await until('desktop decoded Android', () => received(s, 'Android'));
          if (const bool.fromEnvironment('INTEROP_ROTATION')) {
            bool landscape() {
              final phone = s.members.firstWhere(
                (member) => member.name == 'Android',
              );
              final renderer = s.media!.rendererFor(phone.id)!;
              return renderer.videoWidth > renderer.videoHeight;
            }

            await until('desktop decoded landscape Android', landscape);
            await until('desktop decoded portrait Android', () => !landscape());
          }
          await until('desktop saw system stop', () => !received(s, 'Android'));
          await until(
            'desktop decoded second Android projection',
            () => received(s, 'Android'),
          );
          await s.leave(reason: '模拟房主掉线');
          return;
        }
        await until('Android decoded desktop', () => received(s, 'Desktop'));
        for (final first in [true, false]) {
          debugPrint('HiveCast interop: authorize projection');
          await s.startSharing(null, ShareQuality.smooth);
          expect(s.sharing, isTrue, reason: s.error);
          expect(s.media!.localStream!.getAudioTracks(), isEmpty);
          if (first) {
            await until('system stopped Android projection', () => !s.sharing);
            expect(s.connected, isTrue);
          }
        }
        await until(
          'Android promoted to host',
          () => s.isHost && !s.recovering,
        );
        final address = RoomAddress.tryParse(s.address)!;
        await late.connect(
          ip: address.ip,
          port: address.port,
          name: 'Late',
          create: false,
        );
        await until(
          'late join decoded Android after takeover',
          () => received(late, 'Android'),
        );
        await s.leave();
        await until('new host ended room', () => !late.connected);
      } finally {
        await late.leave();
        await s.leave();
        late.dispose();
        s.dispose();
      }
    },
    skip: ip.isEmpty,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
