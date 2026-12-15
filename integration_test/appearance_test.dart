import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hivecast/main.dart';
import 'package:hivecast/core/settings.dart';
import 'package:hivecast/ui/desktop_frame.dart';
import 'package:hivecast/ui/style.dart';
import 'package:hivecast/ui/address_menu.dart';
import 'package:window_manager/window_manager.dart' as native;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('render desktop connection states for visual inspection', (
    tester,
  ) async {
    // Integration bindings use the real IME by default. Stub its channel so
    // test text updates cannot race native focus changes after a dialog action.
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);
    final boundaryKey = GlobalKey();
    final settings = AppSettings.memory(deviceName: '工作站');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    final desktop = await DesktopWindow.attach();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: HiveCastApp(settings: settings, desktop: desktop),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final file = File('build/preview-$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(data!.buffer.asUint8List());
      });
    }

    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      final logo = tester.widget<Image>(find.byType(Image).first);
      final resized = logo.image as ResizeImage;
      expect(
        (resized.imageProvider as AssetImage).assetName,
        'assets/brand/hivecast-${brightness.name}.png',
      );
      await capture('join-${brightness.name}');
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
    await tester.pumpAndSettle();
    await capture('join');
    desktop.window.setSize(const Size(760, 520).toNative(), false);
    await tester.pumpAndSettle();
    await capture('join-min');
    await tester.tap(find.text('创建房间'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('高级设置'));
    await tester.pumpAndSettle();
    await capture('create');
    await tester.tap(find.byKey(const ValueKey('local-address')));
    await tester.pumpAndSettle();
    await capture('address-menu');
    final fieldRect = tester.getRect(
      find.byKey(const ValueKey('local-address')),
    );
    final menuRect = tester.getRect(find.byType(PopupMenuItem<String>).first);
    expect(
      tester.getSize(find.byType(AddressMenu)).width,
      closeTo(fieldRect.width, 1),
    );
    expect(menuRect.left, closeTo(fieldRect.left, 1));
    expect(menuRect.height, actionHeight);
    final interfaces = tester.widgetList<ChoiceMenuLabel>(
      find.byType(ChoiceMenuLabel),
    );
    expect(interfaces.where((item) => item.selected), hasLength(1));
    Navigator.of(tester.element(find.byType(PopupMenuItem<String>).first))
        .pop();
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final nameRect = tester.getRect(find.byKey(const ValueKey('device-name')));
    await mouse.moveTo(nameRect.center);
    await tester.pumpAndSettle();
    await capture('name-hover');
    expect(tester.getRect(find.byKey(const ValueKey('device-name'))), nameRect);
    final pencil = find.ancestor(
      of: find.byIcon(Icons.edit_outlined),
      matching: find.byType(Opacity),
    );
    expect(tester.widget<Opacity>(pencil).opacity, 1);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(tester.widget<Opacity>(pencil).opacity, 0);
    await tester.tap(find.byKey(const ValueKey('device-name')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('device-name-editor')),
      '',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('请输入设备名称'), findsOneWidget);
    expect(settings.deviceName, '工作站');
    await capture('name-edit');
    await tester.enterText(
      find.byKey(const ValueKey('device-name-editor')),
      '我的工作站',
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('device-name-editor')),
          )
          .controller!
          .text,
      '我的工作站',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(settings.deviceName, '我的工作站');
    expect(settings.roomName, '我的工作站的房间');
    await tester.enterText(find.byKey(const ValueKey('room-name')), '');
    await tester.enterText(find.byKey(const ValueKey('signal-port')), 'abc');
    await tester.tap(find.widgetWithText(FilledButton, '创建房间'));
    await tester.pumpAndSettle();
    await capture('create-errors');
    expect(
      tester.getRect(find.widgetWithText(FilledButton, '创建房间')).bottom,
      lessThanOrEqualTo(520),
    );
    expect(tester.takeException(), isNull);
    for (final height in [
      520.0,
      540.0,
      560.0,
      580.0,
      600.0,
      620.0,
      640.0,
      680.0,
      800.0,
      1000.0,
    ]) {
      desktop.window.setSize(Size(760, height).toNative(), false);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.widgetWithText(FilledButton, '创建房间')).bottom,
        lessThanOrEqualTo(height),
      );
      expect(tester.takeException(), isNull, reason: '高度 $height 的实际字体错误态布局');
      expect(
        tester.getSize(find.widgetWithText(FilledButton, '创建房间')).height,
        48,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('lobby-title')))
            .style!
            .fontSize,
        22,
      );
      final card = tester.getRect(
        find.byKey(const ValueKey('connection-panel')),
      );
      expect(card.left, greaterThanOrEqualTo(24));
      expect(card.right, lessThanOrEqualTo(736));
      expect(card.bottom, lessThanOrEqualTo(height - 24));
    }
    desktop.window.setSize(const Size(760, 520).toNative(), false);
    await tester.pumpAndSettle();
    final state = tester.state<HiveCastAppState>(find.byType(HiveCastApp));
    final reservation = await ServerSocket.bind('127.0.0.1', 0);
    final port = reservation.port;
    await reservation.close();
    await state.session.connect(
      ip: '127.0.0.1',
      port: port,
      name: '工作站',
      create: true,
      roomName: '一起看见 · 灵感讨论间',
    );
    expect(state.session.connected, isTrue, reason: state.session.error);
    await tester.pumpAndSettle();
    await capture('room-min');
    final leave = find.byKey(const ValueKey('leave-room'));
    final share = find.byKey(const ValueKey('share-screen'));
    expect(tester.getSize(leave).height, 48);
    expect(tester.getSize(share).height, 48);
    expect(
      tester.widget<FilledButton>(leave).style!.padding!.resolve({}),
      tester.widget<FilledButton>(share).style!.padding!.resolve({}),
    );
    final address = find.byKey(const ValueKey('room-address'));
    expect(tester.getRect(address).top, greaterThan(400));
    expect(
      tester.getRect(find.text('已连接')).center.dy,
      closeTo(tester.getRect(address).center.dy, 1),
    );
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    try {
      await tester.tap(find.byTooltip('复制房间地址'));
      await tester.pumpAndSettle();
      expect(copied, state.session.address);
      expect(find.text('房间地址已复制'), findsOneWidget);
    } finally {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    }
    await tester.pump(const Duration(seconds: 2));
    desktop.window.setSize(const Size(980, 640).toNative(), false);
    await tester.pumpAndSettle();
    await capture('room');
    await state.session.leave();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });
}
