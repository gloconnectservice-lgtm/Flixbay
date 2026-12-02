import 'package:flutter/material.dart';

// Palette Flixbay : noir profond + rouge sombre braisé
const kBlack = Color(0xFF0B0A0C);
const kWine = Color(0xFF1C0509);
const kDeepRed = Color(0xFF7A0C16);
const kRed = Color(0xFFD1202F);
const kSurface = Color(0xFF16121A);

ThemeData buildTheme() {
  final scheme = ColorScheme.dark(
    primary: kRed,
    secondary: kDeepRed,
    surface: kBlack,
    surfaceContainerHighest: kSurface,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBlack,
    visualDensity: VisualDensity.compact,
    appBarTheme: const AppBarTheme(
      backgroundColor: kBlack,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF100D12),
      indicatorColor: kDeepRed,
      surfaceTintColor: Colors.transparent,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: kSurface,
      side: BorderSide.none,
      labelStyle: const TextStyle(fontSize: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kRed,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    sliderTheme: const SliderThemeData(activeTrackColor: kRed, thumbColor: kRed),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kRed : Colors.grey),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? kDeepRed : Colors.white12),
    ),
  );
}

const kBrandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kRed, kDeepRed, kWine],
);
