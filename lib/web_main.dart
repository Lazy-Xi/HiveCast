import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;
import 'package:material_ui/material_ui.dart';

import 'core/settings.dart';
import 'core/web_capture.dart';
import 'core/web_fonts.dart';
import 'core/browser_kind.dart';
import 'core/browser_preferences.dart';
import 'session/session_controller.dart';
import 'ui/room.dart';
import 'ui/style.dart';
import 'ui/web_join_dialog.dart';

Future<Map<String, dynamic>> _fetchPreview() async {
  final response = await web.window.fetch('/api/room'.toJS).toDart;
  if (!response.ok) throw StateError('无法获取房间成员');
  final body = await response.text().toDart;
  return jsonDecode(body.toDart) as Map<String, dynamic>;
}

void main() {
  final uri = Uri.base;
  final instance = uri.queryParameters['instance'];
  // A fragment stays local to the browser during cross-origin host migration.
  var name = '';
  String? resumedMode;
  if (instance != null &&
      RegExp(r'^[0-9a-f]{32}$').hasMatch(instance) &&
      uri.fragment.startsWith('resume=')) {
    try {
      final fields = Uri.splitQueryString(uri.fragment);
      resumedMode = fields['theme'];
      final resumed = fields['resume']!.trim();
      if (participantNameError(resumed) == null) name = resumed;
    } on FormatException {
      // Invalid UTF-8 cannot represent a participant name.
    } on ArgumentError {
      // Fall back to the name prompt for an invalid fragment.
    }
    web.window.history.replaceState(null, '', uri.removeFragment().toString());
  }
  final browser = BrowserKind.detect(
    web.window.navigator.userAgent,
    isBrave: web.window.navigator.has('brave'),
  );
  final preferences = BrowserPreferences();
  final resuming = ValueNotifier(name.isNotEmpty);
  if (!resuming.value) {
    final cached = preferences.read('name')?.trim();
    name = participantNameError(cached) == null ? cached! : browser.label;
  }
  final settings = AppSettings.memory(deviceName: browser.label);
  final mode = resumedMode ?? preferences.read('themeMode');
  settings.updateThemeMode(
    ThemeMode.values.firstWhere(
      (item) => item.name == mode,
      orElse: () => ThemeMode.system,
    ),
  );
  settings.addListener(
    () => preferences.write('themeMode', settings.themeMode.name),
  );
  final session = SessionController(
    browser: browser,
    checkCapture: checkDisplayCapture,
    redirect: (address, instance) {
      final target = Uri.parse('https://$address/');
      if (!RegExp(r'^\d{1,3}(\.\d{1,3}){3}:\d{1,5}$').hasMatch(address)) {
        throw const FormatException('备用地址无效');
      }
      web.window.location.replace(
        '${target.replace(queryParameters: {'instance': instance})}#resume=${Uri.encodeComponent(name)}&theme=${settings.themeMode.name}',
      );
    },
  );
  session.setPageHidden(web.document.hidden);
  // Chromium exposes webkitHidden too. Listen for the standard event directly.
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) => session.setPageHidden(web.document.hidden)).toJS,
  );
  final roomTitle = ValueNotifier<String>('');
  ensureNameFonts(name);
  session.addListener(() {
    if (session.connected) {
      roomTitle.value = session.roomName;
      ensureNameFonts(session.roomName);
      for (final member in session.members) {
        ensureNameFonts(member.name);
      }
    }
  });

  Future<Map<String, dynamic>> preview() async {
    final data = await _fetchPreview();
    if (!session.connected) roomTitle.value = data['roomName'] as String? ?? '';
    ensureNameFonts(roomTitle.value);
    for (final member in data['members'] as List) {
      ensureNameFonts(member['name'] as String);
    }
    return data;
  }

  Future<void> join(String participant) async {
    name = participant;
    for (var i = 0; i < (instance == null ? 1 : 15); i++) {
      await session.connect(
        ip: uri.host,
        port: uri.port,
        name: name,
        create: false,
        instance: instance,
      );
      if (session.connected) {
        preferences.write('name', participant);
        if (resumedMode != null) {
          preferences.write('themeMode', settings.themeMode.name);
        }
        return;
      }
      if (!session.waitingForHost) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  if (resuming.value) join(name).whenComplete(() => resuming.value = false);
  runApp(
    ListenableBuilder(
      listenable: Listenable.merge([settings, roomTitle]),
      builder: (context, _) => MaterialApp(
        themeMode: settings.themeMode,
        themeAnimationDuration: Duration.zero,
        title: roomTitle.value.isEmpty
            ? 'HiveCast'
            : 'HiveCast · ${roomTitle.value}',
        debugShowCheckedModeBanner: false,
        theme: lightTheme,
        darkTheme: appTheme,
        home: ListenableBuilder(
          listenable: Listenable.merge([session, resuming]),
          builder: (context, _) => Scaffold(
            body: SafeArea(
              child: session.connected
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Room(session: session, settings: settings),
                        if (session.error != null)
                          NoticeBubble(
                            key: ValueKey(session.error),
                            message: session.error!,
                            error: true,
                            onDismiss: session.clearError,
                          ),
                      ],
                    )
                  : resuming.value
                  ? const Center(child: CircularProgressIndicator())
                  : WebJoinDialog(
                      settings: settings,
                      address: uri.authority,
                      fetchPreview: preview,
                      browser: browser,
                      initialName: name,
                      onNameChanged: ensureNameFonts,
                      message: session.error,
                      onJoin: join,
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}
