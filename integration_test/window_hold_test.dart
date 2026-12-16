import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:hivecast/session/media_hub.dart';
import 'package:hivecast/session/session_controller.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'window holds on minimize, resumes on restore and stops on close',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      final title = 'Window Test $pid';
      final dir = await Directory.systemTemp.createTemp('hivecast-frame-');
      Future<void> command(String name) =>
          File('${dir.path}/$name').writeAsString('');
      final fixture = await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-STA',
          '-Command',
          r'''
Add-Type -AssemblyName System.Windows.Forms
$form=New-Object System.Windows.Forms.Form
$form.Text=$env:FIXTURE_TITLE
$form.BackColor=[Drawing.Color]::Red
$form.Width=820
$form.Height=540
$form.StartPosition='CenterScreen'
$form.ShowInTaskbar=$true
$timer=New-Object System.Windows.Forms.Timer
$timer.Interval=50
$timer.Add_Tick({
  if ([IO.File]::Exists("$env:FIXTURE_DIR/exit")) { $form.Close(); return }
  if ([IO.File]::Exists("$env:FIXTURE_DIR/restore")) {
    if ($form.WindowState -eq 'Minimized') {
      $form.BackColor=[Drawing.Color]::Lime
      $form.WindowState='Normal'
      [Console]::WriteLine($form.WindowState.ToString())
    }
  } elseif ([IO.File]::Exists("$env:FIXTURE_DIR/min") -and $form.WindowState -ne 'Minimized') {
    $form.WindowState='Minimized'
    [Console]::WriteLine($form.WindowState.ToString())
  }
  if ($form.BackColor.R -gt 0) {
    $form.BackColor=[Drawing.Color]::FromArgb((490-$form.BackColor.R),0,0)
  } else {
    $form.BackColor=[Drawing.Color]::FromArgb(0,(490-$form.BackColor.G),0)
  }
  $form.Refresh()
})
$form.Add_Shown({$form.Activate();[Console]::WriteLine('ready');[Console]::WriteLine($form.Handle.ToInt64())})
$timer.Start()
[Windows.Forms.Application]::Run($form)
$timer.Dispose()
$form.Dispose()
''',
        ],
        environment: {'FIXTURE_TITLE': title, 'FIXTURE_DIR': dir.path},
      );
      fixture.stderr.transform(utf8.decoder).listen(debugPrint);
      final output = StreamIterator(
        fixture.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );
      final host = SessionController();
      final viewer = SessionController();
      final lateViewer = SessionController();
      try {
        Future<void> state(String expected) async {
          expect(
            await output.moveNext().timeout(const Duration(seconds: 10)),
            isTrue,
          );
          expect(output.current, expected);
          debugPrint(expected);
          await Future<void>.delayed(const Duration(milliseconds: 900));
        }

        await state('ready');
        await host.connect(
          ip: '127.0.0.1',
          port: 0,
          name: 'host',
          create: true,
        );
        expect(host.connected, isTrue, reason: host.error);
        await output.moveNext();
        final sources = await desktopCapturer.getSources(
          types: [SourceType.Screen, SourceType.Window],
        );
        final source = sources.singleWhere((w) => w.id == output.current);
        await host.startSharing(source, ShareQuality.balanced);
        expect(host.sharing, isTrue, reason: host.error);
        Future<void> join(SessionController viewer, String name) async {
          await viewer.connect(
            ip: '127.0.0.1',
            port: int.parse(host.address.split(':').last),
            name: name,
            create: false,
          );
          for (
            int i = 0;
            i < 100 && !viewer.media!.hasFrame(host.selfId!);
            i++
          ) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          expect(viewer.media!.hasFrame(host.selfId!), isTrue);
        }

        Future<void> checkColor(SessionController viewer, int channel) async {
          final track = viewer.media!
              .rendererFor(host.selfId!)!
              .srcObject!
              .getVideoTracks()
              .first;
          final file = File('${dir.path}/received.png');
          await const MethodChannel('FlutterWebRTC.Method')
              .invokeMethod('captureFrame', {
                'trackId': track.id,
                'peerConnectionId': viewer.media!
                    .rendererFor(host.selfId!)!
                    .srcObject!
                    .ownerTag,
                'path': file.path,
              });
          final codec = await ui.instantiateImageCodec(
            await file.readAsBytes(),
          );
          final image = (await codec.getNextFrame()).image;
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final offset =
              4 * ((image.height ~/ 2) * image.width + image.width ~/ 2);
          expect(bytes.getUint8(offset + channel), greaterThan(180));
          expect(bytes.getUint8(offset + 1 - channel), lessThan(70));
          image.dispose();
          codec.dispose();
        }

        await join(viewer, 'viewer');
        await checkColor(viewer, 0);
        await command('min');
        await state('Minimized');
        await checkColor(viewer, 0);
        await join(lateViewer, 'late');
        await checkColor(lateViewer, 0);
        await command('restore');
        await state('Normal');
        await checkColor(viewer, 1);
        await checkColor(lateViewer, 1);
        await command('exit');
        expect(await fixture.exitCode.timeout(const Duration(seconds: 5)), 0);
        bool stillSharing() =>
            host.sharing ||
            viewer.media!.hasFrame(host.selfId!) ||
            lateViewer.media!.hasFrame(host.selfId!);
        for (var i = 0; i < 50 && stillSharing(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(stillSharing(), isFalse);
        expect(
          host.connected && viewer.connected && lateViewer.connected,
          isTrue,
        );
      } finally {
        await command('exit');
        await fixture.exitCode.timeout(
          const Duration(seconds: 3),
          onTimeout: () {
            fixture.kill();
            return -1;
          },
        );
        await output.cancel();
        await lateViewer.leave();
        await viewer.leave();
        await host.leave();
        await dir.delete(recursive: true);
      }
    },
    skip: !Platform.isWindows,
  );
}
