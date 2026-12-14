import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' as native;
import 'package:hivecast/ui/desktop_frame.dart';
import 'package:hivecast/ui/style.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('frameless caption controls and native window geometry', (
    tester,
  ) async {
    // Saved by the runner before Flutter starts, so a later setFrameless call
    // cannot mask a regression in the initial native window geometry.
    expect(
      await const MethodChannel('hivecast/window')
          .invokeMethod<bool>('getBootstrapClientFillsWindow'),
      isTrue,
      reason: '原生窗口创建时就应无系统标题栏和边框',
    );
    final desktop = await DesktopWindow.attach();
    final window = desktop.window;
    Future<void> expectSystemCorners() async {
      expect(window.isShaped, isFalse, reason: '系统圆角不应叠加自定义窗口形状');
      expect(window.titleBarStyle, native.TitleBarStyle.hidden);
      if (native.Window.isCornerPreferenceSupported()) {
        expect(window.cornerPreference, native.WindowCornerPreference.round);
      }
      final state = await const MethodChannel('hivecast/window')
          .invokeMapMethod<String, bool>('getSystemWindowState');
      expect(state, {'customRegion': false, 'compositorFrame': true});
    }

    var closeRequests = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: DesktopFrame(
            desktop: desktop,
            onClose: () async {
              closeRequests++;
              return false;
            },
            child: const Row(
              children: [
                Expanded(child: WindowDragArea(child: Text('HiveCast'))),
                WindowControls(),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void> waitUntil(bool Function() predicate, String label) async {
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (!predicate()) {
        if (DateTime.now().isAfter(deadline)) fail('$label 超时');
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    }

    expect(window.minimumSize.width, 760);
    expect(window.minimumSize.height, 520);
    await expectSystemCorners();
    final initialSize = tester.view.physicalSize;
    for (var cycle = 0; cycle < 3; cycle++) {
      await tester.tap(find.byTooltip('最大化'));
      await waitUntil(
        () => window.isMaximized && find.byTooltip('还原').evaluate().isNotEmpty,
        '最大化并更新按钮',
      );
      await tester.pumpAndSettle();
      expect(window.isShaped, isFalse);
      expect(find.byType(WindowControls), findsOneWidget);
      await tester.tap(find.byTooltip('还原'));
      await waitUntil(
        () => !window.isMaximized &&
            tester.view.physicalSize == initialSize &&
            find.byTooltip('最大化').evaluate().isNotEmpty,
        '还原原始窗口尺寸和控件',
      );
    }
    await expectSystemCorners();
    window.setSize(const Size(1000, 680).toNative(), false);
    await waitUntil(() => (window.size.width - 1000).abs() < 3, '窗口尺寸变化');
    await tester.pumpAndSettle();
    await expectSystemCorners();
    await tester.tap(find.byTooltip('最小化'));
    await waitUntil(() => window.isMinimized, '最小化');
    window.restore();
    await waitUntil(() => !window.isMinimized, '恢复窗口');
    await expectSystemCorners();
    window.focus();
    await tester.pump();
    await tester.tap(find.byTooltip('最小化到托盘'));
    await waitUntil(() => closeRequests == 1, '关闭请求由应用处理');
    expect(window.isVisible, isTrue, reason: '取消关闭后窗口必须保留');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
