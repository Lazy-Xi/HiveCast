import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/core/browser_kind.dart';
import 'package:hivecast/core/protocol.dart';
import 'package:hivecast/core/linux_distribution.dart';
import 'package:hivecast/core/settings.dart';
import 'package:hivecast/session/session_controller.dart';
import 'package:hivecast/session/media_hub.dart';
import 'package:hivecast/ui/room.dart';
import 'package:hivecast/ui/style.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('browser identification prioritizes derivatives and iOS tokens', () {
    for (final entry in {
      'Chrome/130 Safari/537.36 Edg/130': BrowserKind.edge,
      'Chrome/130 Safari/537.36 EdgA/130': BrowserKind.edge,
      'EdgiOS/130 Safari/605': BrowserKind.edge,
      'Chrome/130 OPR/90': BrowserKind.opera,
      'Chrome/130 MicroMessenger/8': BrowserKind.wechat,
      'Chrome/130 MQQBrowser/9': BrowserKind.qq,
      'Chrome/130 SamsungBrowser/20': BrowserKind.samsung,
      'Firefox/130': BrowserKind.firefox,
      'FxiOS/130 Safari/605': BrowserKind.firefox,
      'CriOS/130 Safari/605': BrowserKind.chrome,
      'Version/17 Safari/605': BrowserKind.safari,
      'Mozilla/5.0': BrowserKind.other,
    }.entries) {
      expect(BrowserKind.detect(entry.key), entry.value);
    }
    expect(BrowserKind.detect('Chrome/130', isBrave: true), BrowserKind.brave);
    expect(BrowserKind.parse('future'), BrowserKind.other);
    expect(
      Member.fromJson({'id': '1', 'name': 'x', 'platform': 'web'}).browser,
      BrowserKind.other,
    );
  });

  testWidgets(
    'theme can change in gallery and focus without leaving the stream',
    (tester) async {
      final settings = AppSettings.memory();
      final session = SessionController()
        ..selfId = 'self'
        ..members = [
          const Member(
            id: 'remote',
            name: '小林',
            platform: 'web',
            browser: BrowserKind.edge,
            sharing: true,
          ),
        ];
      addTearDown(settings.dispose);
      addTearDown(session.dispose);
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1050, 680);
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: settings,
          builder: (_, _) => MaterialApp(
            themeMode: settings.themeMode,
            theme: lightTheme,
            darkTheme: appTheme,
            home: Scaffold(
              body: Room(session: session, settings: settings),
            ),
          ),
        ),
      );
      expect(find.byTooltip('Microsoft Edge'), findsOneWidget);
      Future<void> choose(String label) async {
        await tester.tap(find.byTooltip('设置'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }

      await choose('深色');
      expect(settings.themeMode, ThemeMode.dark);
      await tester.tap(find.byTooltip('聚焦观看'));
      await tester.pump();
      tester.view.physicalSize = const Size(360, 640);
      await tester.pump();
      await choose('浅色');
      expect(settings.themeMode, ThemeMode.light);
      expect(find.byTooltip('返回画廊'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'view-only mode disables publishing and keeps the warning in focus',
    (tester) async {
      final settings = AppSettings.memory();
      final session = SessionController()
        ..selfId = 'me'
        ..captureRestriction = '当前连接不支持屏幕共享';
      addTearDown(settings.dispose);
      addTearDown(session.dispose);
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      Future<void> render() => tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: Room(session: session, settings: settings),
          ),
        ),
      );
      final notice = find.byKey(const ValueKey('view-only'));
      for (final size in [
        const Size(320, 640),
        const Size(740, 410),
        const Size(1024, 768),
      ]) {
        tester.view.physicalSize = size;
        await render();
        expect(notice, findsOneWidget);
        expect(tester.getSize(notice).height, greaterThanOrEqualTo(40));
        if (size.width >= 740) {
          expect(
            tester.getRect(find.byTooltip('设置')).left -
                tester.getRect(notice).right,
            greaterThanOrEqualTo(12),
          );
        }
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
        expect(
          tester.widget<Text>(find.textContaining('仅可观看')).style?.fontSize,
          14,
        );
        expect(find.text('等待成员共享'), findsOneWidget);
        expect(find.textContaining('或选择'), findsNothing);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const ValueKey('share-screen')))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<PopupMenuButton<ShareQuality>>(
                find.byType(PopupMenuButton<ShareQuality>),
              )
              .enabled,
          isFalse,
        );
        expect(tester.takeException(), isNull);
      }
      session.members = [const Member(id: 'other', name: '共享者', sharing: true)];
      await render();
      await tester.tap(find.byTooltip('聚焦观看'));
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == '共享我的屏幕',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(notice, findsOneWidget);
      await tester.tap(find.byTooltip('隐藏观看控件'));
      await tester.pump(const Duration(seconds: 10));
      expect(notice, findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'Linux ID is read from os-release and preserved by member snapshots',
    () {
      for (final entry in {
        'ubuntu': LinuxDistribution.ubuntu,
        'debian': LinuxDistribution.debian,
        'arch': LinuxDistribution.arch,
        'opensuse-leap': LinuxDistribution.opensuse,
        'unknown': LinuxDistribution.other,
      }.entries) {
        final dist = LinuxDistribution.fromRelease(
          'ID_LIKE=debian\nID="${entry.key}"\nVERSION_ID="19"',
        );
        expect(dist, entry.value);
        final member = Member(
          id: 'host',
          name: 'PC',
          platform: 'linux',
          distribution: dist,
        );
        expect(Member.fromJson(member.toJson()).distribution, dist);
      }
    },
  );
  testWidgets(
    'member list reserves the self marker and distinguishes native platforms',
    (tester) async {
      final settings = AppSettings.memory();
      const longName = 'abcdefghijklmnopqrstuvwxyz123456';
      final session = SessionController()
        ..selfId = 'me'
        ..hostId = 'ubuntu'
        ..members = [
          const Member(id: 'me', name: longName),
          const Member(
            id: 'ubuntu',
            name: 'room',
            platform: 'linux',
            distribution: LinuxDistribution.ubuntu,
          ),
          const Member(
            id: 'debian',
            name: 'pc',
            platform: 'linux',
            distribution: LinuxDistribution.debian,
          ),
          const Member(id: 'windows', name: 'laptop', platform: 'windows'),
        ];
      addTearDown(settings.dispose);
      addTearDown(session.dispose);
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1050, 680);
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: Room(session: session, settings: settings),
          ),
        ),
      );
      void checkMarker() {
        final marker = find.text('（你）');
        expect(marker, findsOneWidget);
        expect(
          tester.getRect(marker).left,
          greaterThanOrEqualTo(tester.getRect(find.text(longName)).right),
        );
        expect(tester.getSize(marker).width, greaterThan(0));
        expect(
          tester.widget<Text>(find.text(longName)).overflow,
          TextOverflow.ellipsis,
        );
      }

      checkMarker();
      for (final label in ['Windows', 'Ubuntu', 'Debian']) {
        expect(find.byTooltip(label), findsWidgets);
      }
      tester.view.physicalSize = const Size(360, 740);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('members-action')));
      await tester.pumpAndSettle();
      checkMarker();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'pin self then current host once and preserve everyone else in join order',
    (tester) async {
      final settings = AppSettings.memory();
      final session = SessionController()
        ..selfId = 'self'
        ..members = const [
          Member(id: 'a', name: '甲'),
          Member(id: 'b', name: '乙'),
          Member(id: 'c', name: '丙'),
          Member(id: 'self', name: '本机'),
        ];
      addTearDown(settings.dispose);
      addTearDown(session.dispose);
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1050, 680);
      Future<void> render(String host) async {
        session.hostId = host;
        await tester.pumpWidget(
          MaterialApp(
            theme: lightTheme,
            home: Scaffold(
              body: Room(session: session, settings: settings),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      void check(List<String> expected) {
        final rows = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byType(ListView),
                matching: find.byType(Text),
              ),
            )
            .map((text) => text.data)
            .where(expected.contains);
        expect(rows, orderedEquals(expected));
        expect(find.text('（你）'), findsOneWidget);
        expect(find.textContaining('主机 · '), findsOneWidget);
        expect(
          session.members.map((m) => m.name),
          orderedEquals(['甲', '乙', '丙', '本机']),
        );
      }

      await render('c');
      check(['本机', '丙', '甲', '乙']);
      await render('b');
      check(['本机', '乙', '甲', '丙']);
      await render('self');
      check(['本机', '甲', '乙', '丙']);
      tester.view.physicalSize = const Size(360, 740);
      await render('c');
      await tester.tap(find.byKey(const ValueKey('members-action')));
      await tester.pumpAndSettle();
      check(['本机', '丙', '甲', '乙']);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
