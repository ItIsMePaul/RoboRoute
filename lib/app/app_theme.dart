import 'package:flutter/material.dart';

ThemeData buildRoboRouteTheme() {
  const seed = Color(0xff13c8a3);
  final scheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.dark,
    surface: Color(0xff11181d),
  );
  final base = ThemeData.dark(useMaterial3: true);
  final textTheme = base.textTheme.apply(
    bodyColor: const Color(0xffe8eef2),
    displayColor: const Color(0xfff7fbfd),
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xff0b1115),
    visualDensity: VisualDensity.compact,
    textTheme: textTheme,
    dividerTheme: DividerThemeData(
      color: Colors.white.withValues(alpha: 0.08),
      thickness: 1,
      space: 1,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 350),
      decoration: BoxDecoration(
        color: const Color(0xff182229),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      textStyle: const TextStyle(
        color: Color(0xffe9eff2),
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: const Color(0xff0d1519),
      indicatorColor: seed.withValues(alpha: 0.16),
      selectedIconTheme: const IconThemeData(color: seed),
      unselectedIconTheme: const IconThemeData(color: Color(0xff9aa8af)),
      selectedLabelTextStyle: const TextStyle(
        color: seed,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: const TextStyle(
        color: Color(0xffc3ccd1),
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: const Color(0xff141c21),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.09)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xff008b75),
        foregroundColor: Colors.white,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xffe8eef2),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Color(0xff9aa8af),
      textColor: Color(0xffe8eef2),
      subtitleTextStyle: TextStyle(color: Color(0xffb2bec5), fontSize: 12),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? const Color(0xff0ad0a6)
            : const Color(0xff8c9aa2);
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? const Color(0xff0ad0a6).withValues(alpha: 0.35)
            : Colors.white.withValues(alpha: 0.16);
      }),
    ),
  );
}
