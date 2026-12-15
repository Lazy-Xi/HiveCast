import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;
import 'package:material_ui/material_ui.dart';

import 'session/session_controller.dart';
import 'ui/room.dart';
import 'ui/style.dart';

void main() {
  final uri = Uri.base;
  final session = SessionController(
    canCapture: () =>
        web.window.isSecureContext &&
        web.window.navigator.has('mediaDevices') &&
        web.window.navigator.mediaDevices.has('getDisplayMedia'),
    redirect: (address, instance) {
      final target = Uri.parse('${uri.scheme}://$address/');
      if (!RegExp(r'^\d{1,3}(\.\d{1,3}){3}:\d{1,5}$').hasMatch(address)) {
        throw const FormatException('备用地址无效');
      }
      web.window.location.replace(
        target.replace(queryParameters: {'instance': instance}).toString(),
      );
    },
  );
  final instance = uri.queryParameters['instance'];
  Future<void> join() async {
    for (var i = 0; i < (instance == null ? 1 : 15); i++) {
      await session.connect(
        ip: uri.host,
        port: uri.port,
        name: '浏览器',
        create: false,
        instance: instance,
      );
      if (session.connected || !session.waitingForHost) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  join();
  runApp(
    MaterialApp(
      title: 'HiveCast',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: appTheme,
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) => Scaffold(
          body: SafeArea(
            child: session.connected
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      Room(session: session),
                      if (session.error != null)
                        NoticeBubble(
                          key: ValueKey(session.error),
                          message: session.error!,
                          error: true,
                          onDismiss: session.clearError,
                        ),
                    ],
                  )
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'HiveCast',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 24),
                        if (session.busy)
                          const CircularProgressIndicator()
                        else ...[
                          Text(session.error ?? '已离开房间'),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: join,
                            child: const Text('重新加入'),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ),
      ),
    ),
  );
}
