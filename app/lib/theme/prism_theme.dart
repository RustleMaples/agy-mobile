import 'package:flutter/material.dart';

enum PrismThemeId {
  auto,
  obsidianDark,
  warmCharcoal,
  daylightCrystal,
  warmAlabaster,
}

enum AppFont {
  system,
  googleSansFlex,
  jetBrainsMono,
}

extension PrismThemeIdMeta on PrismThemeId {
  String get label {
    switch (this) {
      case PrismThemeId.auto:
        return 'Auto';
      case PrismThemeId.obsidianDark:
        return 'Obsidian Dark';
      case PrismThemeId.warmCharcoal:
        return 'Warm Charcoal';
      case PrismThemeId.daylightCrystal:
        return 'Daylight Crystal';
      case PrismThemeId.warmAlabaster:
        return 'Warm Alabaster';
    }
  }

  String get subtitle {
    switch (this) {
      case PrismThemeId.auto:
        return 'Follow system light/dark';
      case PrismThemeId.obsidianDark:
        return 'Deep faceted obsidian + sapphire';
      case PrismThemeId.warmCharcoal:
        return 'Smoked espresso + warm amber';
      case PrismThemeId.daylightCrystal:
        return 'Crisp porcelain + cobalt crystal';
      case PrismThemeId.warmAlabaster:
        return 'Warm paper + bronze ink';
    }
  }
}

extension AppFontMeta on AppFont {
  String get label {
    switch (this) {
      case AppFont.system:
        return 'System Default';
      case AppFont.googleSansFlex:
        return 'Google Sans Flex';
      case AppFont.jetBrainsMono:
        return 'JetBrains Mono';
    }
  }

  String? get fontFamily {
    switch (this) {
      case AppFont.system:
        return null;
      case AppFont.googleSansFlex:
        return 'GoogleSansFlex';
      case AppFont.jetBrainsMono:
        return 'JetBrainsMono';
    }
  }
}

@immutable
class PrismPalette extends ThemeExtension<PrismPalette> {
  final Brightness brightness;
  final Color bg;
  final Color sidebar;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color accent;
  final Color accentSecondary;
  final Color textPrimary;
  final Color textSecondary;
  final Color success;
  final Color warning;
  final Color danger;

  const PrismPalette({
    required this.brightness,
    required this.bg,
    required this.sidebar,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.accent,
    required this.accentSecondary,
    required this.textPrimary,
    required this.textSecondary,
    required this.success,
    required this.warning,
    required this.danger,
  });

  static PrismPalette of(BuildContext context) {
    return Theme.of(context).extension<PrismPalette>() ?? obsidianDark;
  }

  static const obsidianDark = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0B0F17),
    sidebar: Color(0xFF0E131D),
    surface: Color(0xFF131A26),
    surfaceElevated: Color(0xFF1A2233),
    border: Color(0xFF243047),
    accent: Color(0xFF3B82F6),
    accentSecondary: Color(0xFF8B5CF6),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  );

  static const warmCharcoal = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF141210),
    sidebar: Color(0xFF181512),
    surface: Color(0xFF1F1B17),
    surfaceElevated: Color(0xFF29231E),
    border: Color(0xFF352E27),
    accent: Color(0xFFE09145),
    accentSecondary: Color(0xFF818CF8),
    textPrimary: Color(0xFFF5F0EB),
    textSecondary: Color(0xFFA89F95),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  );

  static const daylightCrystal = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF4F7FB),
    sidebar: Color(0xFFECF1F8),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF8FAFD),
    border: Color(0xFFDCE4F0),
    accent: Color(0xFF2563EB),
    accentSecondary: Color(0xFF7C3AED),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static const warmAlabaster = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFFAF8F5),
    sidebar: Color(0xFFF3EFE9),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF7F4EF),
    border: Color(0xFFE5DDD2),
    accent: Color(0xFFB45309),
    accentSecondary: Color(0xFF4F46E5),
    textPrimary: Color(0xFF1C1917),
    textSecondary: Color(0xFF57534E),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static PrismPalette resolve(PrismThemeId id, Brightness systemBrightness) {
    switch (id) {
      case PrismThemeId.auto:
        return systemBrightness == Brightness.dark ? obsidianDark : daylightCrystal;
      case PrismThemeId.obsidianDark:
        return obsidianDark;
      case PrismThemeId.warmCharcoal:
        return warmCharcoal;
      case PrismThemeId.daylightCrystal:
        return daylightCrystal;
      case PrismThemeId.warmAlabaster:
        return warmAlabaster;
    }
  }

  @override
  PrismPalette copyWith({
    Brightness? brightness,
    Color? bg,
    Color? sidebar,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? accent,
    Color? accentSecondary,
    Color? textPrimary,
    Color? textSecondary,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return PrismPalette(
      brightness: brightness ?? this.brightness,
      bg: bg ?? this.bg,
      sidebar: sidebar ?? this.sidebar,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  PrismPalette lerp(covariant ThemeExtension<PrismPalette>? other, double t) {
    if (other is! PrismPalette) return this;
    return PrismPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

ThemeData buildPrismTheme(PrismPalette p, AppFont font) {
  final isDark = p.brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: p.brightness,
    primary: p.accent,
    onPrimary: Colors.white,
    secondary: p.accentSecondary,
    onSecondary: Colors.white,
    error: p.danger,
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.textPrimary,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    fontFamily: font.fontFamily,
    dividerColor: p.border,
    extensions: [p],
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border, width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceElevated,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: p.accent, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? p.surfaceElevated : p.textPrimary,
      contentTextStyle: TextStyle(color: isDark ? p.textPrimary : Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}
