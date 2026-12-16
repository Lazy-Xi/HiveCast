import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:hivecast/ui/screen_picker.dart';
import 'package:hivecast/ui/style.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'dark=$dark picker remembers scroll and selection per type and returns only the chosen window',
      (tester) async {
        final requests = <String>[];
        var windows = 24;
        const channel = MethodChannel('FlutterWebRTC.Method');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('FlutterWebRTC.Event'),
          (call) async => null,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('hivecast/window'),
          (call) async => 123,
        );
        final bytes = File('assets/brand/hivecast.png').readAsBytesSync();
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            if (call.method == 'getDesktopSources') {
              expect(call.arguments['types'], ['screen', 'window']);
              return {
                'sources': [
                  {
                    'id': '123',
                    'name': 'Renamed',
                    'type': 'window',
                    'thumbnailSize': {'width': 0, 'height': 0},
                  },
                  {
                    'id': 'own',
                    'type': 'window',
                    'name': 'HiveCast',
                    'thumbnailSize': {'width': 0, 'height': 0},
                  },
                  for (var i = 0; i <= windows; i++)
                    {
                      'id': 'id$i',
                      'name': i == 0
                          ? 'Primary'
                          : 'Window $i — Conference notes and documents',
                      'type': i == 0 ? 'screen' : 'window',
                      'thumbnailSize': {'width': 0, 'height': 0},
                    },
                ],
              };
            }
            if (call.method == 'getDesktopSourceThumbnail') {
              final id = call.arguments['sourceId'] as String;
              requests.add(id);
              return id == 'id2' ? null : bytes;
            }
            return null;
          },
        );
        await tester.binding.setSurfaceSize(const Size(940, 720));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        DesktopCapturerSource? result;

        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? appTheme : lightTheme,
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    result = await showDialog<DesktopCapturerSource>(
                      context: context,
                      builder: (_) => const ScreenPicker(),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        Future<void> tap(String label) async {
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
        }

        await tap('open');
        expect(requests, isNot(contains('own')));
        expect(requests.toSet(), hasLength(25));
        await tap('应用窗口');
        expect(find.text('暂无预览'), findsOneWidget);
        await tap('开始共享');
        expect(result, isNull);
        await tester.tap(find.textContaining('Window 1 —'));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(GridView), const Offset(0, -540));
        await tester.pumpAndSettle();
        double offset() =>
            tester.widget<GridView>(find.byType(GridView)).controller!.offset;
        final saved = offset();
        expect(saved, greaterThan(0));
        await tap('整个屏幕');
        expect(offset(), 0);
        await tap('应用窗口');
        expect(offset(), closeTo(saved, 1));
        await tap('开始共享');
        expect(result?.id, 'id1');
        windows = 0;
        await tester.binding.setSurfaceSize(const Size(410, 390));
        await tap('open');
        await tap('应用窗口');
        expect(find.textContaining('没有可共享'), findsOneWidget);
        windows = 4;
        await tester.tap(find.byTooltip('刷新预览'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Window 1 —'), findsOneWidget);
        await tap('取消');
        expect(result, isNull);
      },
    );
  }
}
