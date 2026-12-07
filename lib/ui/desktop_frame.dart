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
        if (mounted) {
          setState(
            () => _maximized =
                event is native.WindowMaximizedEvent ||
                (window?.isMaximized ?? false),
          );
        }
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

  @override
  void didChangeMetrics() {
    if (mounted) setState(() => _maximized = window?.isMaximized ?? false);
  }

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
      final contents = Column(
        children: [
          Container(
            height: 36,
            decoration: BoxDecoration(
              color: context.colors.surfaceContainer,
              border: Border(
                bottom: BorderSide(color: context.colors.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: native.DragToMoveArea(
                    window: window,
                    child: const SizedBox.expand(),
                  ),
                ),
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
                          _maximized
                              ? window!.unmaximize()
                              : window!.maximize();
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
          ),
          Expanded(child: widget.child),
        ],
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
      height: 36,
      child: TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: const RoundedRectangleBorder(),
          foregroundColor: context.colors.onSurfaceVariant,
          overlayColor: danger
              ? const Color(0xFFE6536F)
              : context.colors.primary,
        ),
        onPressed: onPressed,
        child: Icon(icon, size: 16),
      ),
    ),
  );
}
