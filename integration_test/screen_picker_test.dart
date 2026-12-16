import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hivecast/ui/screen_picker.dart';
import 'package:hivecast/ui/style.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'desktop preview decodes screen and application snapshots locally',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: const Scaffold(body: ScreenPicker()),
        ),
      );
      Future<void> waitForImage() async {
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 150));
          if (tester
              .widgetList<RawImage>(find.byType(RawImage))
              .any((image) => image.image != null)) {
            return;
          }
        }
        fail('No decoded source preview');
      }

      await waitForImage();
      await tester.tap(find.text('应用窗口'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await waitForImage();
      for (final title in [
        'HiveCast',
        'NVIDIA GeForce Overlay',
        'com.ccswitch.desktop-siw',
      ]) {
        expect(find.text(title), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
