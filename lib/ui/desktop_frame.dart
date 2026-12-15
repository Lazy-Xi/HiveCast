import 'dart:io';
import 'dart:async';
import 'dart:ffi' show Pointer, Void;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' as native;

import 'style.dart';

/// Binds to the native window created by this Flutter runner.
class DesktopWindow {
  DesktopWindow._(this.window);
  final native.Window window;
  VoidCallback? _restoreLobby;

  void setInRoom(bool connected) {
    if (connected == (_restoreLobby != null)) return;
    if (!connected) {
      final restore = _restoreLobby!;
      _restoreLobby = null;
      restore();
      return;
    }
    final bounds = window.bounds;
    final maximized = window.isMaximized;
    _restoreLobby = () {
      if (maximized) {
        if (!window.isMaximized) window.maximize();
      } else {
        if (window.isMaximized) window.unmaximize();
        window.bounds = bounds;
      }
    };
    if (!maximized) window.maximize();
  }

  static Future<DesktopWindow> attach() async {
    const channel = MethodChannel('hivecast/window');
    final handle = await channel.invokeMethod<int>('getHandle');
    if (handle == null || handle == 0) throw StateError('无法获取主窗口');
    final window = native.Window.createWithNativeWindow(
      Pointer<Void>.fromAddress(handle),
    );
    if (window == null) throw StateError('无法绑定主窗口');
    window.minimumSize = const Size(760, 520).toNative();
    window.titleBarStyle = native.TitleBarStyle.hidden;
    window.setCornerPreference(native.WindowCornerPreference.round);
    return DesktopWindow._(window);
  }
}

class DesktopFrame extends StatefulWidget {
  const DesktopFrame({
    super.key,
    required this.child,
    this.desktop,
    required this.onClose,
  });
  final Widget child;
  final DesktopWindow? desktop;
  final Future<bool> Function() onClose;
  @override
  State<DesktopFrame> createState() => _DesktopFrameState();
}

class _DesktopFrameState extends State<DesktopFrame>
    with WidgetsBindingObserver {
  native.ListenerId? _listener;
  bool _maximized = false, _closing = false;
  native.Window? get window => widget.desktop?.window;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _maximized = window?.isMaximized ?? false;
    _listener = window?.addListener((event) {
      if (event is native.WindowCloseRequestedEvent) {
        final decision = event.request.defer();
        if (decision != null) unawaited(_decideClose(decision));
      } else if (event is native.WindowMaximizedEvent ||
          event is native.WindowRestoredEvent) {
        _syncMaximized();
      }
    });
  }

  Future<void> _decideClose(native.EventDecision decision) async {
    if (_closing) {
      decision.cancel();
      return;
    }
    _closing = true;
    try {
      if (await widget.onClose()) {
        decision.accept();
      } else {
        decision.cancel();
      }
    } catch (_) {
      decision.cancel();
    } finally {
      _closing = false;
    }
  }

  void _syncMaximized() {
    final maximized = window?.isMaximized ?? false;
    if (mounted && maximized != _maximized) {
      setState(() => _maximized = maximized);
    }
  }

  @override
  void didChangeMetrics() => _syncMaximized();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_listener != null) window?.removeListener(_listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (Platform.isAndroid) return widget.child;
      // Windows may report a tiny client area while minimized. Avoid laying out
      // a full title bar and workspace in that transient native geometry.
      if (constraints.maxHeight < 36 || constraints.maxWidth < 320) {
        return const SizedBox.shrink();
      }
      final contents = _WindowScope(
        window: window,
        maximized: _maximized,
        controls: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _CaptionButton(
              tooltip: '最小化',
              icon: Icons.remove_rounded,
              onPressed: window?.minimize,
            ),
            _CaptionButton(
              tooltip: _maximized ? '还原' : '最大化',
              icon: _maximized
                  ? Icons.filter_none_rounded
                  : Icons.crop_square_rounded,
              onPressed: window == null
                  ? null
                  : () {
                      _maximized ? window!.unmaximize() : window!.maximize();
                    },
            ),
            _CaptionButton(
              tooltip: '最小化到托盘',
              icon: Icons.close_rounded,
              danger: true,
              onPressed: window == null ? null : () => window!.close(),
            ),
          ],
        ),
        child: widget.child,
      );
      if (window == null) return contents;
      return native.DragToResizeArea(
        window: window,
        resizeEdgeSize: _maximized ? 0 : 5,
        child: contents,
      );
    },
  );
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.tooltip,
    required this.icon,
    this.danger = false,
    this.onPressed,
  });
  final String tooltip;
  final IconData icon;
  final bool danger;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: SizedBox(
      width: 46,
      height: 40,
      child: TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: iconShape,
          foregroundColor: context.colors.onSurfaceVariant,
          overlayColor: danger
              ? const Color(0xFFE6536F)
              : context.colors.primary,
        ),
        onPressed: onPressed,
        child: Icon(icon, size: 18),
      ),
    ),
  );
}

class _WindowScope extends InheritedWidget {
  const _WindowScope({
    required this.window,
    required this.maximized,
    required this.controls,
    required super.child,
  });
  final native.Window? window;
  final bool maximized;
  final Widget controls;
  @override
  bool updateShouldNotify(_WindowScope old) =>
      old.maximized != maximized || old.window != window;
}

class WindowControls extends StatelessWidget {
  const WindowControls({super.key});
  @override
  Widget build(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_WindowScope>()?.controls ??
      const SizedBox.shrink();
}

class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final window = context
        .dependOnInheritedWidgetOfExactType<_WindowScope>()
        ?.window;
    return window == null
        ? child
        : native.DragToMoveArea(window: window, child: child);
  }
}
