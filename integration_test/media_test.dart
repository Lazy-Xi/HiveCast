import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:hivecast/session/media_hub.dart';
import 'package:hivecast/session/session_controller.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native desktop: simultaneous sharing, late join, stop and host departure',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: Text('HiveCast · 原生媒体验收'))),
        ),
      );
      final host = SessionController();
      final viewer = SessionController();
      final late = SessionController();
      final reservation = await ServerSocket.bind('127.0.0.1', 0);
      final port = reservation.port;
      await reservation.close();
      Future<void> waitUntil(bool Function() predicate, String label) async {
        final deadline = DateTime.now().add(const Duration(seconds: 25));
        while (!predicate()) {
          if (DateTime.now().isAfter(deadline)) {
            fail(
              '$label 超时。host=${host.error} viewer=${viewer.error} late=${late.error}; '
              'media=${host.media?.errors}/${viewer.media?.errors}/${late.media?.errors}',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }

      bool received(SessionController receiver, String sender) =>
          (receiver.media?.rendererFor(sender)?.videoWidth ?? 0) > 0;
      try {
        await host.connect(
          ip: '127.0.0.1',
          port: port,
          name: 'Host',
          create: true,
        );
        expect(host.connected, isTrue, reason: host.error);
        final hostId = host.selfId!;
        final sources = await desktopCapturer.getSources(
          types: [SourceType.Screen],
        );
        expect(sources, isNotEmpty, reason: '需要可交互的 Windows 桌面');
        await host.startSharing(sources.first, ShareQuality.balanced);
        expect(host.sharing, isTrue, reason: host.error);
        expect(host.media!.localStream!.getAudioTracks(), isEmpty);
        final preview = host.media!.localRenderer!;
        await waitUntil(() => preview.videoWidth > 0, '本机预览');
        final initial = (preview.videoWidth, preview.videoHeight);
        final sizes = {initial};
        void recordSize() =>
            sizes.add((preview.videoWidth, preview.videoHeight));
        preview.addListener(recordSize);
        await viewer.connect(
          ip: '127.0.0.1',
          port: port,
          name: 'Viewer',
          create: false,
        );
        expect(viewer.connected, isTrue, reason: viewer.error);
        expect(viewer.roomName, host.roomName);
        final viewerId = viewer.selfId!;
        await waitUntil(() => received(viewer, hostId), '第一路桌面画面');
        await Future<void>.delayed(const Duration(seconds: 3));
        preview.removeListener(recordSize);
        expect(sizes, {initial}, reason: '首位观看者加入时本机预览尺寸应保持稳定');
        await viewer.startSharing(sources.first, ShareQuality.smooth);
        expect(viewer.sharing, isTrue, reason: viewer.error);
        expect(viewer.media!.localStream!.getAudioTracks(), isEmpty);
        await waitUntil(() => received(host, viewerId), '双向同时共享');
        await late.connect(
          ip: '127.0.0.1',
          port: port,
          name: 'Late viewer',
          create: false,
        );
        expect(late.connected, isTrue, reason: late.error);
        await waitUntil(
          () => received(late, hostId) && received(late, viewerId),
          '晚加入同时收到两路画面',
        );
        await viewer.stopSharing();
        await waitUntil(
          () => late.media?.rendererFor(viewerId) == null,
          '停止后回收接收画面',
        );
        expect(received(late, hostId), isTrue);
        expect(viewer.media!.localStream, isNull);
        await viewer.startSharing(sources.first, ShareQuality.smooth);
        await waitUntil(() => received(late, viewerId), '重新共享 generation 更新');
        final capture = viewer.media!.localStream;
        await host.leave(reason: '模拟房主掉线');
        await waitUntil(
          () =>
              viewer.isHost &&
              late.hostId == viewer.selfId &&
              received(late, viewer.selfId!),
          '接替房主后恢复共享画面',
        );
        expect(viewer.media!.localStream, same(capture));
        await viewer.leave();
        await waitUntil(
          () => !viewer.connected && !late.connected,
          '新房主主动结束房间',
        );
        expect(viewer.sharing, isFalse);
      } finally {
        await late.leave();
        await viewer.leave();
        await host.leave();
        late.dispose();
        viewer.dispose();
        host.dispose();
      }
    },
  );
}
