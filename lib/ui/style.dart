import 'package:material_ui/material_ui.dart';

const brandAmber = Color(0xFFFFB62F);

extension HiveColors on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  Color get sharingColor => colors.brightness == Brightness.dark
      ? const Color(0xFF82DAAD)
      : const Color(0xFF216349);
}

const appFontFamily = 'HiveSans';
const appCornerRadius = 20.0;
const appWindowInset = 24.0;
const appHeaderHeight = 56.0;

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    context.colors.brightness == Brightness.dark
        ? 'assets/brand/hivecast-dark.png'
        : 'assets/brand/hivecast-light.png',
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
    seedColor: brandAmber,
    brightness: brightness,
    primary: isDark ? brandAmber : const Color(0xFF865000),
    onPrimary: isDark ? const Color(0xFF321E00) : Colors.white,
    surface: isDark ? const Color(0xFF22211F) : const Color(0xFFFFFBF5),
    onSurface: isDark ? const Color(0xFFF7F2EA) : const Color(0xFF28241E),
    onSurfaceVariant: isDark
        ? const Color(0xFFC1B9AA)
        : const Color(0xFF655D51),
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
    scaffoldBackgroundColor: scheme.surface,
    colorScheme: scheme,
    inputDecorationTheme: InputDecorationTheme(
      constraints: const BoxConstraints(minHeight: 60),
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      prefixIconConstraints: const BoxConstraints(minWidth: 60, minHeight: 56),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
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
        backgroundColor: brandAmber,
        foregroundColor: const Color(0xFF321E00),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 19),
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outlineVariant),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        textStyle: const TextStyle(
          fontFamily: appFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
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
      if (!compact) ...[
        const SizedBox(width: 12),
        StatusPill('LAN', color: context.colors.primary),
      ],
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
