import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/ui/style.dart';
import 'package:hivecast/core/settings.dart';
import 'package:hivecast/ui/web_join_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('waits for a valid participant name and submits only once', (
    tester,
  ) async {
    final names = <String>[];
    final joining = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: WebJoinDialog(
            settings: AppSettings.memory(deviceName: '浏览器'),
            address: '192.168.1.10:45888',
            initialName: '',
            onJoin: (name) {
              names.add(name);
              return joining.future;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Brand), findsOneWidget);
    expect(find.text('192.168.1.10:45888'), findsOneWidget);
    expect(names, isEmpty);
    final field = find.byType(TextFormField);
    final submit = find.byKey(const ValueKey('submit-name'));
    await tester.enterText(field, '   ');
    await tester.tap(submit);
    await tester.pump();
    expect(find.text('请输入参与名称'), findsOneWidget);
    expect(names, isEmpty);
    await tester.enterText(field, '  小林  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(submit);
    expect(names, ['小林']);
    joining.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'keeps the editable name without stale disconnect notices on a compact dark screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: WebJoinDialog(
              settings: AppSettings.memory(deviceName: '浏览器'),
              address: '192.168.1.10:45888',
              initialName: '小林',
              message: '主机已结束房间',
              onJoin: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('小林'), findsOneWidget);
      expect(find.text('主机已结束房间'), findsNothing);
      expect(find.text('离开房间'), findsNothing);
      await tester.ensureVisible(find.widgetWithText(FilledButton, '加入房间'));
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('theme changes before joining preserve the edited name', (
    tester,
  ) async {
    final settings = AppSettings.memory(deviceName: '浏览器');
    addTearDown(settings.dispose);
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 400);
    final joined = <String>[];
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: settings,
        builder: (_, _) => MaterialApp(
          theme: lightTheme,
          darkTheme: appTheme,
          themeMode: settings.themeMode,
          home: Scaffold(
            body: WebJoinDialog(
              settings: settings,
              address: '127.0.0.1:45888',
              initialName: 'Firefox',
              onJoin: (name) async {
                joined.add(name);
              },
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), '小林');
    final gear = find.byTooltip('设置');
    expect(tester.getRect(gear).right, 344);
    expect(
      tester.getRect(gear).bottom,
      lessThan(tester.getRect(find.byType(Form)).top),
    );
    await tester.tap(gear);
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.byType(WebJoinDialog))).brightness,
      Brightness.dark,
    );
    expect(find.text('小林'), findsOneWidget);
    expect(joined, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, '加入房间'));
    await tester.pumpAndSettle();
    expect(joined, ['小林']);
  });
  testWidgets(
    'pending form updates members without exposing streams or losing edits',
    (tester) async {
      final settings = AppSettings.memory(deviceName: '浏览器');
      addTearDown(settings.dispose);
      var count = 0;
      final joined = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: WebJoinDialog(
              settings: settings,
              address: '127.0.0.1:45888',
              initialName: 'Edge',
              onJoin: (name) async {
                joined.add(name);
              },
              fetchPreview: () async => {
                'roomName': '讨论间',
                'members': [
                  {
                    'name': '主持人',
                    'host': true,
                    'sharing': true,
                    'platform': 'windows',
                  },
                  if (count++ > 0) {'name': '新成员', 'host': false},
                ],
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('待加入'), findsOneWidget);
      expect(find.text('主持人'), findsOneWidget);
      expect(find.text('主机 · 共享中'), findsOneWidget);
      expect(find.byTooltip('聚焦观看'), findsNothing);
      expect(find.text('（你）'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('share-screen')))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextFormField), '正在编辑');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('新成员'), findsOneWidget);
      expect(find.text('正在编辑'), findsOneWidget);
      expect(joined, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
