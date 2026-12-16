import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/main.dart';
import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/session/session_controller.dart';
import 'package:hivecast/session/media_hub.dart';
import 'package:hivecast/ui/room.dart';
import 'package:hivecast/ui/style.dart';
import 'package:hivecast/core/settings.dart';

class _SharingSession extends SessionController {
  bool stopped = false;

  @override
  bool get sharing => !stopped;

  @override
  Future<void> stopSharing() async {
    stopped = true;
  }
}

void main() {
  testWidgets(
    'device tooltip stays clear of the hover surface in both themes',
    (tester) async {
      final settings = AppSettings.memory(deviceName: '设备甲');
      await tester.pumpWidget(HiveCastApp(settings: settings));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      final name = find.byKey(const ValueKey('device-name'));
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        settings.updateThemeMode(mode);
        await tester.pumpAndSettle();
        expect(find.byTooltip('修改设备名称'), findsOneWidget);
        await mouse.moveTo(tester.getCenter(name));
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        final theme = Theme.of(tester.element(name));
        final surface = find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration == theme.tooltipTheme.decoration,
        );
        expect(
          tester.getRect(name).top - tester.getRect(surface).bottom,
          greaterThanOrEqualTo(12),
        );
        expect(
          theme.tooltipTheme.textStyle!.color,
          theme.colorScheme.onInverseSurface,
        );
        await mouse.moveTo(Offset.zero);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
      }
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
      settings.dispose();
    },
  );

  testWidgets(
    'room actions use equal ink surfaces and quality selection persists',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = SessionController()
        ..selfId = 'a'
        ..hostId = 'a'
        ..address = '192.168.1.153:45888'
        ..members = [const Member(id: 'a', name: '本机')];
      Finder keyed(String key) => find.byKey(ValueKey(key));
      Rect ink(Finder button) => tester.getRect(
        find.descendant(of: button, matching: find.byType(Material)).first,
      );
      for (final width in [760.0, 1280.0]) {
        tester.view.physicalSize = Size(width, 520);
        await tester.pumpWidget(
          MaterialApp(
            theme: lightTheme,
            home: Scaffold(
              body: Room(session: session, settings: AppSettings.memory()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final surfaces = [
          ink(keyed('members-action')),
          ink(keyed('share-screen')),
          tester.getRect(keyed('quality-action')),
          ink(keyed('leave-room')),
        ];
        expect(surfaces[1].center.dx, closeTo(width / 2, .01));
        expect(
          surfaces.last.right,
          closeTo(width - (width < 800 ? 16 : 24), .01),
        );
        for (var i = 1; i < surfaces.length; i++) {
          expect(surfaces[i].size, surfaces.first.size);
          expect(surfaces[i].top, surfaces.first.top);
          if (i < 3) {
            expect(surfaces[i].left - surfaces[i - 1].right, closeTo(8, .01));
          }
        }
        await tester.tap(keyed('leave-room'));
        await tester.pumpAndSettle();
        final end = ink(find.widgetWithText(TextButton, '结束房间'));
        final stay = ink(find.widgetWithText(FilledButton, '继续协作'));
        expect(end.size, stay.size);
        expect(end.height, 48);
        expect(stay.left - end.right, 8);
        await tester.tap(find.text('继续协作'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('共享画质'));
      await tester.pumpAndSettle();
      final menu = tester.widget<PopupMenuButton<ShareQuality>>(
        find.byType(PopupMenuButton<ShareQuality>),
      );
      expect(menu.menuPadding, EdgeInsets.zero);
      await tester.tap(find.text('流畅'));
      await tester.pumpAndSettle();
      expect(find.text('流畅'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
    },
  );

  testWidgets('theme changes preserve focused address and switch immediately', (
    tester,
  ) async {
    final settings = AppSettings.memory();
    await tester.pumpWidget(HiveCastApp(settings: settings));
    final field = find.byKey(const ValueKey('host-address'));
    await tester.enterText(field, '192.168.1.12:45900');
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      settings.updateThemeMode(mode);
      await tester.pump();
      final theme = Theme.of(tester.element(field));
      expect(
        theme.brightness,
        mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
      );
      expect(
        theme.inputDecorationTheme.fillColor,
        theme.colorScheme.surfaceContainerLow,
      );
      final editable = tester.widget<EditableText>(find.byType(EditableText));
      expect(editable.focusNode.hasFocus, isTrue);
      expect(editable.controller.text, '192.168.1.12:45900');
    }
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('theme menu applies overrides and restores system brightness', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const HiveCastApp());
    for (final option in [
      ('浅色', Brightness.light),
      ('深色', Brightness.dark),
      ('跟随系统', Brightness.dark),
    ]) {
      await tester.tap(find.byTooltip('设置'));
      await tester.pumpAndSettle();
      final tiles = find.byType(ListTile);
      for (var i = 1; i < 3; i++) {
        expect(
          tester.getRect(tiles.at(i)).top -
              tester.getRect(tiles.at(i - 1)).bottom,
          4,
        );
      }
      await tester.tap(find.text(option.$1));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold))).brightness,
        option.$2,
      );
    }
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold))).brightness,
      Brightness.light,
    );
    expect(
      tester.getCenter(find.byTooltip('最小化')).dy,
      closeTo(tester.getCenter(find.text('HiveCast')).dy, 3),
    );
  });
  testWidgets('navigation and actions stay fixed as room fields change', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in [
      const Size(360, 720),
      const Size(760, 520),
      const Size(1280, 720),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(const HiveCastApp());
      await tester.pump();
      final join = find.byKey(const ValueKey('nav-join'));
      final create = find.byKey(const ValueKey('nav-create'));
      List<Rect> positions() => [
        tester.getRect(join),
        tester.getRect(create),
        tester.getRect(find.byType(FilledButton)),
      ];
      final before = positions();
      expect(before.map((r) => r.height), everyElement(actionHeight));
      expect(
        tester.getSize(find.byKey(const ValueKey('host-address'))).height,
        actionHeight,
      );
      final advanced = find.widgetWithText(OutlinedButton, '高级设置');
      expect(advanced, findsNothing);
      if (size.width >= 760) {
        final divider = tester.getRect(find.byType(Divider).first);
        expect(before.first.top - divider.bottom, before.first.left);
        expect(208 - before.first.right, before.first.left);
        expect(size.width - before.last.right, 24);
        expect(size.height - before.last.bottom, 24);
        final name = tester.getRect(find.byKey(const ValueKey('device-name')));
        expect(name.height, actionHeight);
        final settings = tester.getRect(
          find.widgetWithIcon(IconButton, Icons.settings_outlined),
        );
        final separator = tester.getRect(find.byType(Divider).last);
        expect(settings.height, actionHeight);
        expect(settings.top - separator.bottom, name.left);
        expect(size.height - settings.bottom, name.left);
        expect(208 - settings.right, name.left);
        expect(
          name.right - tester.getRect(find.byIcon(Icons.edit_outlined)).right,
          12,
        );
      }
      expect(find.text('局域网共享'), findsNothing);
      for (final action in [
        create,
        find.text('高级设置'),
        join,
        find.widgetWithText(FilledButton, '加入房间'),
      ]) {
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(positions(), before);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('stop sharing remains accessible over a focused remote screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final session = _SharingSession()
      ..selfId = 'self'
      ..members = [
        const Member(id: 'self', name: '本机', sharing: true),
        const Member(id: 'remote', name: '会议室演示电脑', sharing: true),
      ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Room(session: session, settings: AppSettings.memory()),
        ),
      ),
    );
    expect(find.text('停止共享').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('隐藏观看控件'));
    await tester.pump();
    expect(find.byTooltip('返回画廊'), findsNothing);
    await tester.tap(find.text('停止共享'));
    expect(session.stopped, isTrue);
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });
  testWidgets(
    'landscape starts on a remote screen and keeps controls reachable',
    (tester) async {
      tester.view.physicalSize = const Size(780, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = SessionController()
        ..selfId = 'a'
        ..members = [
          const Member(id: 'a', name: '本机', sharing: true),
          const Member(id: 'b', name: '手机', sharing: true),
        ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Room(session: session, settings: AppSettings.memory()),
          ),
        ),
      );
      expect(find.text('HiveCast'), findsOneWidget);
      expect(find.text('手机'), findsOneWidget);
      double center(String label) => tester.getCenter(find.byTooltip(label)).dx;
      final spacing = center('返回画廊') - center('查看房间成员');
      expect(center('查看房间成员') - center('共享中 · 等待画面'), spacing);
      expect(center('设置') - center('返回画廊'), spacing);
      await tester.dragFrom(const Offset(500, 180), const Offset(-170, 0));
      await tester.pump();
      expect(find.text('本机'), findsOneWidget);
      await tester.tapAt(const Offset(390, 180));
      await tester.pump();
      expect(find.byTooltip('返回画廊'), findsNothing);
      await tester.tapAt(const Offset(390, 180));
      await tester.pump();
      await tester.tap(find.byTooltip('返回画廊'));
      await tester.pump();
      expect(find.byTooltip('聚焦观看'), findsNWidgets(2));
      expect(find.text('HiveCast'), findsOneWidget);
      tester.view.physicalSize = const Size(1280, 720);
      await tester.pump();
      final sidebar = find.byKey(const ValueKey('member-sidebar'));
      double panelWidth() => tester.getSize(sidebar).width;
      final openWidth = panelWidth();
      await tester.tap(find.byTooltip('收起成员列表'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(panelWidth(), inExclusiveRange(0, openWidth));
      await tester.pump(const Duration(milliseconds: 150));
      expect(panelWidth(), 0);
      expect(find.text('房间成员'), findsNothing);
      await tester.tap(find.byTooltip('查看房间成员'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(panelWidth(), inExclusiveRange(0, openWidth));
      await tester.pump(const Duration(milliseconds: 150));
      expect(panelWidth(), openWidth);
      expect(find.text('房间成员'), findsOneWidget);
      await tester.tap(find.byTooltip('聚焦观看').first);
      await tester.pump();
      expect(find.text('其他共享'), findsOneWidget);
      await tester.tap(find.text('手机'));
      await tester.pump();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.text('1 / 2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byTooltip('聚焦观看'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
    },
  );
  testWidgets('member device and video status stay distinct in both views', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final hub = MediaHub(
      selfId: 'self',
      send: (_) {},
      changed: () {},
      onCaptureEnded: () {},
    );
    final session = SessionController()
      ..selfId = 'self'
      ..media = hub
      ..members = [
        const Member(id: 'self', name: '本机'),
        const Member(
          id: 'phone',
          name: '伙伴',
          platform: 'android',
          sharing: true,
        ),
      ];
    Future<void> render() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Room(session: session, settings: AppSettings.memory()),
        ),
      ),
    );
    await render();
    expect(find.byTooltip('Android'), findsOneWidget);
    expect(find.text('共享中 · 等待画面'), findsOneWidget);
    hub.errors[('phone', 'self')] = '未收到画面';
    await render();
    expect(find.text('共享中 · 画面异常'), findsOneWidget);
    for (final focused in [false, true]) {
      final control = find.byTooltip(focused ? '返回画廊' : '聚焦观看');
      final tiles = tester.widgetList<Container>(
        find.ancestor(of: control, matching: find.byType(Container)),
      );
      expect(
        tiles.any(
          (tile) =>
              tile.clipBehavior == Clip.antiAlias &&
              (tile.foregroundDecoration as BoxDecoration?)?.border != null,
        ),
        isTrue,
      );
      await tester.tap(control);
      await tester.pump();
    }
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });
  testWidgets(
    'phone lobby keeps create, port and submit reachable with IME open',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      tester.view.viewInsets = FakeViewPadding(bottom: 270);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const HiveCastApp());
      await tester.pump();
      expect(find.text('HiveCast'), findsOneWidget);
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
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lobby-title'))).data,
      '加入房间',
    );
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
    expect(tester.getSize(field).height, tester.getSize(button).height);
    expect(find.text('当前设备'), findsNothing);
    expect(find.textContaining('个可用网卡地址'), findsNothing);
    final nameRect = tester.getRect(find.byKey(const ValueKey('device-name')));
    expect(nameRect.top, greaterThan(tester.getRect(field).bottom));
    expect(nameRect.right, lessThan(208));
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
    expect(find.text('高级设置'), findsNothing);
    expect(find.text('信令端口'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('host-address')),
      '192.168.1.12:abc',
    );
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
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('lobby-title'))).data,
      '创建房间',
    );
    expect(find.text('设备甲的房间'), findsOneWidget);
    expect(find.byKey(const ValueKey('device-name-editor')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('device-name')));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(const ValueKey('device-name-editor'))).height,
      actionHeight,
    );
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
    for (final size in [
      const Size(1280, 720),
      const Size(780, 360),
      const Size(640, 600),
      const Size(360, 640),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: Room(session: session, settings: AppSettings.memory()),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('暂无共享画面'), findsOneWidget);
      expect(find.text('HiveCast'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('room-header'))).height,
        tester.getSize(find.byKey(const ValueKey('room-toolbar'))).height,
      );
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
        48,
      );
      final share = tester.getRect(find.byKey(const ValueKey('share-screen')));
      final toolbar = tester.getRect(
        find.byKey(const ValueKey('room-toolbar')),
      );
      expect(share.height, 48);
      expect(share.center.dx, closeTo(size.width / 2, .01));
      final quality = tester.getRect(find.byType(OptionsLabel));
      expect(quality.height, share.height);
      expect(quality.center.dy, share.center.dy);
      expect(share.top - toolbar.top, greaterThanOrEqualTo(10));
      expect(toolbar.bottom - share.bottom, greaterThanOrEqualTo(10));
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
    'minimum window keeps sidebar identity and advanced port without vertical scrolling',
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
      expect(deviceRect.top, greaterThan(roomRect.bottom));
      final portRect = tester.getRect(
        find.byKey(const ValueKey('signal-port')),
      );
      final addressRect = tester.getRect(
        find.byKey(const ValueKey('local-address')),
      );
      expect(roomRect.height, actionHeight);
      expect(addressRect.height, actionHeight);
      expect(portRect.top, closeTo(addressRect.top, .01));
      expect(portRect.height, closeTo(addressRect.height, .01));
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
