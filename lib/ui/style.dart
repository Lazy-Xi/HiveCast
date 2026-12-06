import 'package:material_ui/material_ui.dart';

const accent = Color(0xFFA79AFF);
const mint = Color(0xFF6EE7BB);
const muted = Color(0xFF929BB3);
const panel = Color(0xFF191E30);
const line = Color(0xFF2C3248);
const appFontFamily = 'HiveSans';
const appCornerRadius = 20.0;
const appWindowInset = 24.0;
const appHeaderHeight = 56.0;

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/hivecast.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.high,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
  );
}

final appTheme = ThemeData(
  brightness: Brightness.dark,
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
  scaffoldBackgroundColor: const Color(0xFF0E111C),
  colorScheme: ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
    primary: accent,
    surface: panel,
    onSurface: const Color(0xFFF0F1FC),
  ),
  inputDecorationTheme: InputDecorationTheme(
    constraints: const BoxConstraints(minHeight: 60),
    filled: true,
    fillColor: const Color(0xFF111626),
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    prefixIconConstraints: const BoxConstraints(minWidth: 60, minHeight: 56),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: accent, width: 1.5),
    ),
    labelStyle: const TextStyle(color: muted),
    helperStyle: const TextStyle(
      fontFamily: appFontFamily,
      fontSize: 11,
      color: muted,
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: accent,
      foregroundColor: const Color(0xFF17132E),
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
      foregroundColor: const Color(0xFFDDE0EF),
      side: const BorderSide(color: line),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      textStyle: const TextStyle(
        fontFamily: appFontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    ),
  ),
  tooltipTheme: const TooltipThemeData(
    waitDuration: Duration(milliseconds: 400),
    textStyle: TextStyle(
      fontFamily: appFontFamily,
      fontSize: 11,
      color: Color(0xFFF0F1FC),
    ),
    decoration: BoxDecoration(
      color: Color(0xFF293047),
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
  ),
  dividerColor: line,
);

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
        const StatusPill('LAN', color: accent),
      ],
    ],
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.color = mint, this.dot = false});
  final String text;
  final Color color;
  final bool dot;
  @override
  Widget build(BuildContext context) => Container(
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

class ErrorStrip extends StatelessWidget {
  const ErrorStrip({super.key, required this.message, required this.onDismiss});
  final String message;
  final VoidCallback onDismiss;
  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFF3B2D22),
    padding: const EdgeInsets.only(left: 20, right: 8, top: 4, bottom: 4),
    child: Row(
      children: [
        const Icon(Icons.info_outline, color: Color(0xFFFFCE91), size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(color: Color(0xFFFFD6A5), fontSize: 13),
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
    style: const TextStyle(
      color: muted,
      fontSize: 11,
      letterSpacing: 1.8,
      fontWeight: FontWeight.w600,
    ),
  );
}
