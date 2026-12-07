import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:flutter/services.dart' show rootBundle;

import 'session/session_controller.dart';
import 'ui/lobby.dart';
import 'ui/room.dart';
import 'ui/style.dart';
import 'ui/desktop_frame.dart';
import 'ui/tray_service.dart';
import 'core/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Noto Sans SC',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(const _StartupApp());
  await WidgetsBinding.instance.endOfFrame;
  final desktop = Platform.isAndroid ? null : await DesktopWindow.attach();
  final settings = await AppSettings.load();
  runApp(HiveCastApp(desktop: desktop, settings: settings));
  desktop?.window.show();
  desktop?.window.focus();
}

class _StartupApp extends StatelessWidget {
  const _StartupApp();
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: lightTheme,
    darkTheme: appTheme,
    home: const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(size: 112),
            SizedBox(height: 24),
            Text(
              'HiveCast',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
            ),
            SizedBox(height: 24),
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
      ),
    ),
  );
}

class HiveCastApp extends StatefulWidget {
  const HiveCastApp({super.key, this.desktop, this.settings});
  final DesktopWindow? desktop;
  final AppSettings? settings;
  @override
  State<HiveCastApp> createState() => HiveCastAppState();
}

class HiveCastAppState extends State<HiveCastApp> {
  final session = SessionController();
  final navigator = GlobalKey<NavigatorState>();
  late final AppSettings settings;
  late final Listenable changes;
  TrayService? _tray;
  TrayService? get tray => _tray;
  bool _exiting = false;
  @override
  void initState() {
    super.initState();
    settings = widget.settings ?? AppSettings.memory();
    changes = Listenable.merge([session, settings]);
    if (widget.desktop != null) {
      try {
        _tray = TrayService(onShow: _show, onExit: _exitFromTray)..start();
      } catch (e) {
        _tray = null;
        session.error = '托盘初始化失败，关闭时将退出应用：$e';
      }
    }
  }

  void _show() {
    final window = widget.desktop?.window;
    if (window?.isMinimized == true) window!.restore();
    window?.show();
    window?.focus();
  }

  Future<void> _exitFromTray() async {
    if (_exiting) return;
    _exiting = true;
    await settings.flush();
    await session.leave();
    _tray?.dispose();
    widget.desktop?.window.close();
  }

  Future<bool> _close() async {
    await settings.flush();
    if (!_exiting && await _tray?.canHideWindow() == true) {
      widget.desktop?.window.hide();
      return false;
    }
    await session.leave();
    return true;
  }

  @override
  void dispose() {
    _tray?.dispose();
    session.dispose();
    if (widget.settings == null) settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'HiveCast · 局域网屏幕共享',
    debugShowCheckedModeBanner: false,
    theme: lightTheme,
    darkTheme: appTheme,
    navigatorKey: navigator,
    home: AnimatedBuilder(
      animation: changes,
      builder: (context, _) => Scaffold(
        body: DesktopFrame(
          desktop: widget.desktop,
          onClose: _close,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    brandAmber.withValues(alpha: .065),
                    context.colors.surface,
                  ),
                  context.colors.surface,
                  context.colors.surfaceContainerLow,
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  if (session.error != null || settings.error != null)
                    ErrorStrip(
                      message: session.error ?? settings.error!,
                      onDismiss: () {
                        session.clearError();
                        settings.dismissError();
                      },
                    ),
                  Expanded(
                    child: session.connected
                        ? Room(session: session)
                        : Lobby(session: session, settings: settings),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
