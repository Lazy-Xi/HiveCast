import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/main.dart';
import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/session/session_controller.dart';
import 'package:hivecast/ui/room.dart';
import 'package:hivecast/ui/style.dart';
import 'package:hivecast/core/settings.dart';

void main() {
  testWidgets(
    'phone lobby keeps create, port and submit reachable with IME open',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.viewInsets = FakeViewPadding(bottom: 270);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const HiveCastApp());
      await tester.pump();
      await tester.tap(find.text('创建房间'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('高级设置'));
      await tester.tap(find.text('高级设置'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('signal-port')), findsOneWidget);
      final submit = find.widgetWithText(FilledButton, '创建房间');
      await tester.ensureVisible(submit);
      expect(submit.hitTestable(), findsOneWidget);
    },
  );
  testWidgets('lobby validates address and has no accidental capture', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const HiveCastApp());
    await tester.pump();
    expect(find.text('进入同一个视野'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '加入房间'));
    await tester.pump();
    expect(find.text('请输入有效的 IPv4 地址'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lobby has compact action and integrated caption', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const HiveCastApp());
    await tester.pump();
    expect(find.byTooltip('最小化'), findsOneWidget);
    expect(find.byTooltip('最大化'), findsOneWidget);
    expect(find.byTooltip('最小化到托盘'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    expect(find.textContaining('加入后默认仅观看'), findsNothing);
    expect(find.textContaining('WINDOWS  /'), findsNothing);
    final button = find.widgetWithText(FilledButton, '加入房间');
    expect(tester.getSize(button), const Size(160, 48));
    final field = find.descendant(
      of: find.byKey(const ValueKey('host-address')),
      matching: find.byType(InputDecorator),
    );
    expect(tester.getSize(field).height, 60);
    expect(find.text('当前设备'), findsNothing);
    expect(find.textContaining('个可用网卡地址'), findsNothing);
    final nameRect = tester.getRect(find.byKey(const ValueKey('device-name')));
    expect(nameRect.top, lessThan(tester.getRect(field).top));
    expect(nameRect.center.dx, greaterThan(720));
    expect(
      tester
          .widget<FilledButton>(button)
          .style!
          .textStyle!
          .resolve({})!
          .fontSize,
      16,
    );
    expect(find.text('好想法，\n值得一起看。'), findsNothing);
    await tester.tap(find.text('高级设置'));
    await tester.pumpAndSettle();
    expect(find.text('信令端口'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, 'abc');
    await tester.tap(find.text('高级设置'));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining('1024–65535'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('create mode names room and cache follows edited device name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = AppSettings.memory(deviceName: '设备甲');
    await tester.pumpWidget(HiveCastApp(settings: settings));
    await tester.pump();
    await tester.tap(find.text('创建房间'));
    await tester.pumpAndSettle();
    expect(find.text('开启一场共鸣'), findsOneWidget);
    expect(find.text('设备甲的房间'), findsOneWidget);
    expect(find.byKey(const ValueKey('device-name-editor')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('device-name')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('device-name-editor')),
      '  ',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('请输入设备名称'), findsOneWidget);
    expect(settings.deviceName, '设备甲');
    await tester.enterText(
      find.byKey(const ValueKey('device-name-editor')),
      ' 设备乙 ',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(settings.deviceName, '设备乙');
    expect(find.text('设备乙的房间'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('room-name')), '协作间');
    expect(settings.roomName, '协作间');
    await tester.tap(find.byKey(const ValueKey('device-name')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('device-name-editor')),
      '设备丙',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(settings.deviceName, '设备乙');
    expect(settings.roomName, '协作间');
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets(
    'join validation cannot leak into create mode and names are preserved',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = AppSettings.memory(deviceName: '设备甲', roomName: '讨论间');
      await tester.pumpWidget(HiveCastApp(settings: settings));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('host-address')),
        'bad-ip',
      );
      await tester.tap(find.widgetWithText(FilledButton, '加入房间'));
      await tester.pump();
      expect(find.text('请输入有效的 IPv4 地址'), findsOneWidget);
      await tester.tap(find.text('创建房间'));
      await tester.pumpAndSettle();
      expect(find.text('请输入有效的 IPv4 地址'), findsNothing);
      expect(find.text('讨论间'), findsOneWidget);
      expect(find.text('设备甲'), findsOneWidget);
      await tester.tap(find.text('加入房间'));
      await tester.pumpAndSettle();
      expect(find.text('bad-ip'), findsOneWidget);
      expect(find.text('请输入有效的 IPv4 地址'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, '加入房间'));
      await tester.pump();
      expect(find.text('请输入有效的 IPv4 地址'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      settings.dispose();
    },
  );

  testWidgets('room layouts fit desktop and compact windows', (tester) async {
    final session = SessionController()
      ..selfId = 'self'
      ..hostId = 'self'
      ..roomName = '讨论间'
      ..address = '192.168.1.12:45888'
      ..members = [const Member(id: 'self', name: '本机')];
    for (final size in [const Size(1280, 720), const Size(640, 600)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(body: Room(session: session)),
        ),
      );
      await tester.pump();
      expect(find.text('暂无共享画面'), findsOneWidget);
      expect(find.text('这里，留给你们的屏幕'), findsNothing);
      expect(find.text('分享第一块屏幕'), findsNothing);
      expect(find.text('房间已就绪，等待一个好想法。'), findsNothing);
      expect(find.widgetWithText(FilledButton, '结束房间'), findsOneWidget);
      expect(
        tester.getRect(find.text('讨论间')).bottom,
        lessThan(
          tester.getRect(find.byKey(const ValueKey('room-address'))).top,
        ),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('leave-room'))).height,
        52,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('share-screen'))).height,
        52,
      );
      expect(find.byTooltip('复制房间地址'), findsOneWidget);
      expect(find.text('邀请伙伴'), findsNothing);
      expect(find.text('每个人都能分享'), findsNothing);
      expect(find.text('你正在观看'), findsNothing);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    session.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets(
    'minimum window keeps header identity and advanced port without vertical scrolling',
    (tester) async {
      tester.view.physicalSize = const Size(760, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = AppSettings.memory(deviceName: '设备甲', roomName: '讨论间');
      await tester.pumpWidget(HiveCastApp(settings: settings));
      await tester.pump();
      await tester.tap(find.text('创建房间'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('高级设置'));
      await tester.pumpAndSettle();
      final deviceRect = tester.getRect(
        find.byKey(const ValueKey('device-name')),
      );
      final roomRect = tester.getRect(find.byKey(const ValueKey('room-name')));
      expect(deviceRect.bottom, lessThan(roomRect.top));
      final portRect = tester.getRect(
        find.byKey(const ValueKey('signal-port')),
      );
      final addressRect = tester.getRect(
        find.byKey(const ValueKey('local-address')),
      );
      expect(portRect.top, closeTo(addressRect.top, .01));
      expect(portRect.left, greaterThan(addressRect.right));
      final verticalScrollers = tester
          .widgetList<Scrollable>(find.byType(Scrollable))
          .where(
            (s) =>
                s.axisDirection == AxisDirection.down ||
                s.axisDirection == AxisDirection.up,
          );
      expect(verticalScrollers, isEmpty);
      await tester.enterText(find.byKey(const ValueKey('room-name')), '');
      await tester.enterText(find.byKey(const ValueKey('signal-port')), 'abc');
      await tester.tap(find.widgetWithText(FilledButton, '创建房间'));
      await tester.pumpAndSettle();
      for (final height in [
        520.0,
        540.0,
        560.0,
        580.0,
        600.0,
        620.0,
        640.0,
        680.0,
      ]) {
        tester.view.physicalSize = Size(760, height);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.widgetWithText(FilledButton, '创建房间')).bottom,
          lessThanOrEqualTo(height),
        );
        expect(tester.takeException(), isNull, reason: '窗口高度 $height 的错误态布局');
      }
      await tester.pumpWidget(const SizedBox());
      settings.dispose();
    },
  );
}
