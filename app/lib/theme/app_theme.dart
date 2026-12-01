import 'dart:ui';
import 'package:flutter/material.dart';

enum AppFont { googleSansFlex, system }

/// Helper to build Google Sans Flex variable-font styles (`wght`, `ROND`, `wdth`)
/// with matching `fontWeight` so CJK fallback fonts (e.g. MiSans) stay crisp and bold.
TextStyle flexStyle({
  required bool useFlex,
  double? fontSize,
  double wght = 420,
  double rond = 40,
  double wdth = 100,
  Color? color,
  double? height,
  TextDecoration? decoration,
}) {
  final fw = wght >= 680
      ? FontWeight.w700
      : (wght >= 580 ? FontWeight.w600 : (wght >= 480 ? FontWeight.w500 : FontWeight.w400));
  if (!useFlex) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fw,
      color: color,
      height: height,
      decoration: decoration,
    );
  }
  return TextStyle(
    fontFamily: 'GoogleSansFlex',
    fontSize: fontSize,
    fontWeight: fw,
    color: color,
    height: height,
    decoration: decoration,
    fontVariations: [
      FontVariation('wght', wght.clamp(100, 1000)),
      FontVariation('ROND', rond.clamp(0, 100)),
      FontVariation('wdth', wdth.clamp(25, 151)),
    ],
  );
}

ThemeData buildExpressiveTheme(Brightness brightness, AppFont appFont) {
  final useFlex = appFont == AppFont.googleSansFlex;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF4285F4),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.expressive,
  );
  final baseText = brightness == Brightness.dark
      ? Typography.material2021().white
      : Typography.material2021().black;
  final textTheme = useFlex
      ? baseText.apply(fontFamily: 'GoogleSansFlex').copyWith(
          displaySmall: flexStyle(useFlex: true, fontSize: 32, wght: 620, rond: 100, wdth: 104, color: scheme.onSurface),
          headlineSmall: flexStyle(useFlex: true, fontSize: 22, wght: 640, rond: 90, color: scheme.onSurface),
          titleMedium: flexStyle(useFlex: true, fontSize: 16, wght: 620, rond: 80, color: scheme.onSurface),
          titleSmall: flexStyle(useFlex: true, fontSize: 14, wght: 600, rond: 70, color: scheme.onSurface),
          bodyLarge: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, height: 1.5, color: scheme.onSurface),
          bodyMedium: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, height: 1.48, color: scheme.onSurface),
          labelLarge: flexStyle(useFlex: true, fontSize: 13.5, wght: 580, rond: 85, color: scheme.onSurface),
        )
      : baseText;

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: useFlex ? 'GoogleSansFlex' : null,
    textTheme: textTheme,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      toolbarHeight: 48,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: scheme.surface,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: true,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant.withOpacity(0.45)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
