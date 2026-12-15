import 'package:flutter_test/flutter_test.dart';

import 'dart:io';

import 'package:flutter/widgets.dart' show SizedBox, Text, ValueKey;
import 'package:integration_test/integration_test.dart';
import 'package:hivecast/main.dart' as app;
import 'package:hivecast/ui/style.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:hivecast/session/media_hub.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('application boots through branded first frame into lobby', (
    tester,
  ) async {
    final boot = app.main();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.runAsync(() => boot.timeout(const Duration(seconds: 15)));
    await tester.pumpAndSettle();
    expect(find.byType(app.HiveCastApp), findsOneWidget);
    expect(
      tester.widget<app.HiveCastApp>(find.byType(app.HiveCastApp)).desktop,
      isNotNull,
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lobby-title'))).data,
      '加入房间',
    );
    expect(find.byTooltip('最小化'), findsOneWidget);
    final state = tester.state<app.HiveCastAppState>(
      find.byType(app.HiveCastApp),
    );
    expect(
      state.tray?.available,
      isTrue,
      reason: tester
          .widgetList<NoticeBubble>(find.byType(NoticeBubble))
          .map((e) => e.message)
          .join('; '),
    );
    expect(state.tray?.identifier, 'icu.lazyxi.hivecast');
    final desktop = tester
        .widget<app.HiveCastApp>(find.byType(app.HiveCastApp))
        .desktop!;
    final reservation = await ServerSocket.bind('127.0.0.1', 0);
    final port = reservation.port;
    await reservation.close();
    await state.session.connect(
      ip: '127.0.0.1',
      port: port,
      name: '托盘验收',
      create: true,
      roomName: '后台共享房间',
    );
    expect(state.session.connected, isTrue, reason: state.session.error);
    final screens = await desktopCapturer.getSources(
      types: [SourceType.Screen],
    );
    await state.session.startSharing(screens.first, ShareQuality.smooth);
    expect(state.session.sharing, isTrue, reason: state.session.error);
    await tester.pump();
    await tester.tap(find.byTooltip('最小化到托盘'));
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (desktop.window.isVisible && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
    expect(desktop.window.isVisible, isFalse);
    expect(state.tray!.available, isTrue);
    expect(state.session.connected, isTrue);
    expect(state.session.sharing, isTrue);
    expect(
      state.session.media!.localStream!.getVideoTracks().first.enabled,
      isTrue,
    );
    state.tray!.onShow();
    await tester.pump();
    expect(desktop.window.isVisible, isTrue);
    await state.session.leave();
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
