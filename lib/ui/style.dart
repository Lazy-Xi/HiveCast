import 'dart:async';

import 'package:material_ui/material_ui.dart';

const brandAmber = Color(0xFFFFB743);

extension HiveColors on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  Color get sharingColor => colors.brightness == Brightness.dark
      ? const Color(0xFF82DAAD)
      : const Color(0xFF216349);
}

const appFontFamily = 'HiveSans';

const appWindowInset = 24.0;
const controlRadius = BorderRadius.all(Radius.circular(10));
const iconRadius = BorderRadius.all(Radius.circular(8));
const controlShape = RoundedRectangleBorder(borderRadius: controlRadius);
const iconShape = RoundedRectangleBorder(borderRadius: iconRadius);
const actionHeight = 48.0;
const actionGap = 8.0;

/// The ink surface and hit target use the same bounds, including on desktop.
ButtonStyle actionStyle({
  required double width,
  Color? foreground,
  Color? background,
}) => ButtonStyle(
  visualDensity: VisualDensity.standard,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  fixedSize: WidgetStatePropertyAll(Size(width, actionHeight)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
  shape: const WidgetStatePropertyAll(controlShape),
  foregroundColor: foreground == null
      ? null
      : WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? null : foreground,
        ),
  backgroundColor: background == null
      ? null
      : WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled) ? null : background,
        ),
);

final dialogActionStyle = actionStyle(width: 112);

/// Shared menu content for screen quality and local network interfaces.
class ChoiceMenuLabel extends StatelessWidget {
  const ChoiceMenuLabel({
    super.key,
    required this.label,
    required this.detail,
    required this.selected,
    this.stacked = false,
    this.labelWidth,
  });
  final String label, detail;
  final bool selected, stacked;
  final double? labelWidth;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = Text(
      label,
      maxLines: 1,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? colors.primary : colors.onSurface,
      ),
    );
    final description = Text(
      detail,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
    );
    return Semantics(
      selected: selected,
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: selected
                ? Icon(Icons.check_rounded, size: 18, color: colors.primary)
                : null,
          ),
          const SizedBox(width: 8),
          if (stacked)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: title),
                  description,
                ],
              ),
            )
          else ...[
            if (labelWidth == null)
              title
            else
              SizedBox(
                width: labelWidth,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: title,
                ),
              ),
            const SizedBox(width: 16),
            Flexible(child: description),
          ],
        ],
      ),
    );
  }
}

/// Shared trigger for the advanced connection options and screen quality menu.
class OptionsLabel extends StatelessWidget {
  const OptionsLabel(
    this.label, {
    super.key,
    this.expanded = false,
    this.enabled = true,
  });
  final String label;
  final bool expanded;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = enabled
        ? context.colors.onSurfaceVariant
        : Theme.of(context).disabledColor;
    return SizedBox(
      height: actionHeight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.tune_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontFamily: appFontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
          const SizedBox(width: 8),
          AnimatedRotation(
            turns: expanded ? .5 : 0,
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            child: Icon(Icons.expand_more_rounded, size: 18, color: color),
          ),
        ],
      ),
    );
  }
}

class AppNotice {
  OverlayEntry? _entry;
  Timer? _timer;

  void show(BuildContext context, String message, {bool error = false}) {
    dismiss();
    final entry = OverlayEntry(
      builder: (context) {
        final colors = context.colors;
        return SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 44, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  elevation: 3,
                  color: colors.surfaceContainerHigh,
                  shape: RoundedRectangleBorder(
                    borderRadius: controlRadius,
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          error
                              ? Icons.error_outline
                              : Icons.check_circle_outline,
                          size: 18,
                          color: error ? colors.error : context.sharingColor,
                        ),
                        const SizedBox(width: 8),
                        Flexible(child: Text(message)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    _entry = entry;
    Overlay.of(context).insert(entry);
    _timer = Timer(Duration(seconds: error ? 5 : 2), dismiss);
  }

  void dismiss() {
    _timer?.cancel();
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    context.colors.brightness == Brightness.dark
        ? 'assets/brand/hivecast-dark.png'
        : 'assets/brand/hivecast-light.png',
    gaplessPlayback: true,
    width: size,
    height: size,
    filterQuality: FilterQuality.high,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
  );
}

final appTheme = buildAppTheme(Brightness.dark);
final lightTheme = buildAppTheme(Brightness.light);

ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF00776D),
    primaryContainer: isDark
        ? const Color(0xFF154740)
        : const Color(0xFFD3F4EB),
    onPrimaryContainer: isDark
        ? const Color(0xFFC2FFF1)
        : const Color(0xFF064C43),
    outlineVariant: isDark ? const Color(0xFF37474D) : const Color(0xFFCCD7DA),
    surfaceContainer: isDark
        ? const Color(0xFF142229)
        : const Color(0xFFF5F8FA),
    surfaceContainerHigh: isDark
        ? const Color(0xFF24353C)
        : const Color(0xFFE9F0F3),
    surfaceContainerLowest: isDark ? const Color(0xFF0A1418) : Colors.white,
    surfaceContainerLow: isDark
        ? const Color(0xFF19282E)
        : const Color(0xFFF1F6F7),
    surfaceContainerHighest: isDark
        ? const Color(0xFF304249)
        : const Color(0xFFDEE9EB),
    brightness: brightness,
    primary: isDark ? const Color(0xFF93E9D8) : const Color(0xFF006E62),
    onPrimary: isDark ? const Color(0xFF103932) : Colors.white,
    surface: isDark ? const Color(0xFF101C22) : const Color(0xFFFCFDFE),
    onSurface: isDark ? const Color(0xFFF1F7F9) : const Color(0xFF122C34),
    onSurfaceVariant: isDark
        ? const Color(0xFFB2C6CD)
        : const Color(0xFF496169),
  );
  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: appFontFamily,
    textTheme: const TextTheme(
      bodyLarge: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 14,
        height: 1.5,
        fontWeight: FontWeight.w400,
      ),
      bodyMedium: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 14,
        height: 1.5,
        fontWeight: FontWeight.w400,
      ),
      bodySmall: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 12,
        height: 1.5,
        fontWeight: FontWeight.w400,
      ),
      labelLarge: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      labelMedium: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      labelSmall: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 11,
        fontWeight: FontWeight.w500,
      ),
    ),
    hoverColor: scheme.primary.withValues(alpha: .08),
    focusColor: scheme.primary.withValues(alpha: .14),
    splashColor: scheme.primary.withValues(alpha: .12),
    highlightColor: scheme.primary.withValues(alpha: .06),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: iconShape,
        overlayColor: scheme.primary,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(64, actionHeight),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: controlShape,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: isDark ? .48 : .22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      titleTextStyle: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shadowColor: Colors.black.withValues(alpha: isDark ? .44 : .2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    scaffoldBackgroundColor: scheme.surface,
    colorScheme: scheme,
    inputDecorationTheme: InputDecorationTheme(
      constraints: const BoxConstraints(minHeight: actionHeight),
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      prefixIconConstraints: const BoxConstraints(
        minWidth: actionHeight,
        minHeight: actionHeight,
      ),
      border: OutlineInputBorder(
        borderRadius: controlRadius,
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: controlRadius,
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: controlRadius,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant),
      helperStyle: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 11,
        color: scheme.onSurfaceVariant,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        elevation: 0,
        shadowColor: Colors.transparent,
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(64, actionHeight),
        backgroundColor: brandAmber,
        foregroundColor: const Color(0xFF321E00),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: controlShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        minimumSize: const Size(64, actionHeight),
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: controlShape,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: Duration(milliseconds: 400),
      textStyle: TextStyle(
        fontFamily: appFontFamily,
        fontSize: 11,
        color: scheme.onSurface,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
    ),
    dividerColor: scheme.outlineVariant,
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppLogo(size: compact ? 34 : 42),
      const SizedBox(width: 12),
      Text(
        'HiveCast',
        style: TextStyle(
          fontSize: compact ? 20 : 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -.8,
        ),
      ),
    ],
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.color, this.dot = false});
  final String text;
  final Color? color;
  final bool dot;
  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.sharingColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Icon(Icons.circle, size: 6, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class NoticeBubble extends StatefulWidget {
  const NoticeBubble({
    super.key,
    required this.message,
    required this.error,
    required this.onDismiss,
  });
  final String message;
  final bool error;
  final VoidCallback onDismiss;

  @override
  State<NoticeBubble> createState() => _NoticeBubbleState();
}

class _NoticeBubbleState extends State<NoticeBubble> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(
      Duration(seconds: widget.error ? 6 : 2),
      () => widget.onDismiss(),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Semantics(
            liveRegion: true,
            child: Material(
              elevation: 3,
              color: colors.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.error
                          ? Icons.error_outline
                          : Icons.check_circle_outline,
                      size: 18,
                      color: widget.error ? colors.error : context.sharingColor,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Tooltip(
                        message: widget.message,
                        child: Text(
                          widget.message,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                    if (widget.error)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                        padding: EdgeInsets.zero,
                        tooltip: '关闭提示',
                        onPressed: widget.onDismiss,
                        icon: const Icon(Icons.close, size: 16),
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
}

class ErrorStrip extends StatelessWidget {
  const ErrorStrip({super.key, required this.message, required this.onDismiss});
  final String message;
  final VoidCallback onDismiss;
  @override
  Widget build(BuildContext context) => Container(
    color: context.colors.errorContainer,
    padding: const EdgeInsets.only(left: 20, right: 8, top: 4, bottom: 4),
    child: Row(
      children: [
        Icon(
          Icons.info_outline,
          color: context.colors.onErrorContainer,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              color: context.colors.onErrorContainer,
              fontSize: 13,
            ),
          ),
        ),
        IconButton(
          onPressed: onDismiss,
          tooltip: '关闭提示',
          icon: const Icon(Icons.close, size: 18),
        ),
      ],
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: context.colors.onSurfaceVariant,
      fontSize: 11,
      letterSpacing: 1.8,
      fontWeight: FontWeight.w600,
    ),
  );
}
