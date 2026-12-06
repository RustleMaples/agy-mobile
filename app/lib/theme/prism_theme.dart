import 'dart:ui' show FontVariation;

import 'package:flutter/material.dart';

enum PrismThemeId {
  auto,
  desktopDark,
  desktopLight,
  mistDark,
  mistLight,
  obsidianDark,
  warmCharcoal,
  daylightCrystal,
  warmAlabaster,
}

enum AppFont {
  googleSansFlex,
  system,
  jetBrainsMono,
}

extension PrismThemeIdMeta on PrismThemeId {
  String get label {
    switch (this) {
      case PrismThemeId.auto:
        return '自动跟随系统';
      case PrismThemeId.desktopDark:
        return 'Antigravity Dark';
      case PrismThemeId.desktopLight:
        return 'Antigravity Light';
      case PrismThemeId.mistDark:
        return '深海石板';
      case PrismThemeId.mistLight:
        return '晨雾蓝玻璃';
      case PrismThemeId.obsidianDark:
        return '黑曜暗黑';
      case PrismThemeId.warmCharcoal:
        return '暖炭黑';
      case PrismThemeId.daylightCrystal:
        return '日光冷晶';
      case PrismThemeId.warmAlabaster:
        return '暖雪花石膏';
    }
  }

  String get subtitle {
    switch (this) {
      case PrismThemeId.auto:
        return '暗色使用 Antigravity Dark，亮色使用 Antigravity Light（默认推荐）';
      case PrismThemeId.desktopDark:
        return 'Antigravity Desktop 官方纯黑极简暗色 · 发丝线描边';
      case PrismThemeId.desktopLight:
        return 'Antigravity Desktop 官方纯白极简亮色 · 清晰高对比';
      case PrismThemeId.mistDark:
        return 'DSH Go 同款低饱和深海石板 · 护眼不晕';
      case PrismThemeId.mistLight:
        return 'DSH Go 同款晨雾冷蓝纸面 · 冷静克制';
      case PrismThemeId.obsidianDark:
        return '零色偏中性黑曜钛金 · 高对比暗色';
      case PrismThemeId.warmCharcoal:
        return '暖调编辑暗黑 · 陶土柔光';
      case PrismThemeId.daylightCrystal:
        return '白昼冷晶棱镜 · 清晰矿物描边';
      case PrismThemeId.warmAlabaster:
        return '暖白画册折光 · 赭石墨韵';
    }
  }
}

extension AppFontMeta on AppFont {
  String get label {
    switch (this) {
      case AppFont.googleSansFlex:
        return 'Google Sans Flex';
      case AppFont.system:
        return '系统默认字体';
      case AppFont.jetBrainsMono:
        return 'JetBrains Mono';
    }
  }

  String get subtitle {
    switch (this) {
      case AppFont.googleSansFlex:
        return 'Google 可变光学字体 · 兼顾中文系统粗体兼容';
      case AppFont.system:
        return '跟随系统无衬线字体（如 MiSans / 苹方）';
      case AppFont.jetBrainsMono:
        return '高辨识度等宽编程字体';
    }
  }

  String? get fontFamily {
    switch (this) {
      case AppFont.googleSansFlex:
        return 'GoogleSansFlex';
      case AppFont.system:
        return null;
      case AppFont.jetBrainsMono:
        return 'JetBrainsMono';
    }
  }
}

/// Gemini 4-Stop Optical Prism Spectrum.
const List<Color> kPrismSpectrum = [
  Color(0xFF4C8DF6), // Cobalt
  Color(0xFF9B72CB), // Iris
  Color(0xFFEA5A60), // Coral
  Color(0xFFF2B84B), // Amber
];

/// Builds Google Sans Flex variable-font styles (`wght`, `ROND`, `wdth`) with
/// matching `fontWeight` so CJK fallback fonts (e.g. MiSans) render crisp bold.
TextStyle flexStyle({
  required bool useFlex,
  double? fontSize,
  double wght = 500,
  double rond = 60,
  double wdth = 100,
  Color? color,
  double? height,
  double? letterSpacing,
  TextDecoration? decoration,
}) {
  final fw = wght >= 680
      ? FontWeight.w700
      : (wght >= 580
          ? FontWeight.w600
          : (wght >= 480 ? FontWeight.w500 : FontWeight.w400));
  if (!useFlex) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fw,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
    );
  }
  return TextStyle(
    fontFamily: 'GoogleSansFlex',
    fontSize: fontSize,
    fontWeight: fw,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    fontVariations: [
      FontVariation('wght', wght.clamp(100, 1000)),
      FontVariation('ROND', rond.clamp(0, 100)),
      FontVariation('wdth', wdth.clamp(25, 151)),
    ],
  );
}

@immutable
class PrismPalette extends ThemeExtension<PrismPalette> {
  final Brightness brightness;
  final Color bg;
  final Color sidebar;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceHover;
  final Color codeBg;
  final Color codeHeaderBg;
  final Color userBubble;
  final Color border;
  final Color borderEtched;
  final Color specular;
  final Color selectionWash;
  final Color ambientGlowA;
  final Color ambientGlowB;
  final List<Color> heatLevels;
  final Color sendButtonBg;
  final Color sendButtonFg;
  final Color accent;
  final Color accentSecondary;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color placeholder;
  final Color success;
  final Color warning;
  final Color danger;
  final Color poolGemini;
  final Color poolPro;
  final Color poolClaude;

  const PrismPalette({
    required this.brightness,
    required this.bg,
    required this.sidebar,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceHover,
    required this.codeBg,
    required this.codeHeaderBg,
    required this.userBubble,
    required this.border,
    required this.borderEtched,
    required this.specular,
    required this.selectionWash,
    required this.ambientGlowA,
    required this.ambientGlowB,
    required this.heatLevels,
    required this.sendButtonBg,
    required this.sendButtonFg,
    required this.accent,
    required this.accentSecondary,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.placeholder,
    required this.success,
    required this.warning,
    required this.danger,
    required this.poolGemini,
    required this.poolPro,
    required this.poolClaude,
  });

  static PrismPalette of(BuildContext context) {
    return Theme.of(context).extension<PrismPalette>() ?? desktopDark;
  }

  /// Antigravity Desktop Official Dark Palette (Default Dark)
  static const desktopDark = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0D0E11),
    sidebar: Color(0xFF121316),
    surface: Color(0xFF16171C),
    surfaceElevated: Color(0xFF1C1E25),
    surfaceHover: Color(0xFF22242C),
    codeBg: Color(0xFF0A0B0E),
    codeHeaderBg: Color(0xFF14151A),
    userBubble: Color(0xFF18191F),
    border: Color(0xFF262830),
    borderEtched: Color(0xFF1F2129),
    specular: Color(0x14FFFFFF),
    selectionWash: Color(0xFF22242C),
    ambientGlowA: Color(0xFF3B82F6),
    ambientGlowB: Color(0xFF60A5FA),
    heatLevels: [
      Color(0x0AFFFFFF),
      Color(0x363B82F6),
      Color(0x663B82F6),
      Color(0x9960A5FA),
      Color(0xCC60A5FA),
      Color(0xFF93C5FD),
    ],
    sendButtonBg: Color(0xFFECEEF2),
    sendButtonFg: Color(0xFF0D0E11),
    accent: Color(0xFF3B82F6),
    accentSecondary: Color(0xFF60A5FA),
    textPrimary: Color(0xFFECEEF2),
    textSecondary: Color(0xFFA0A4B0),
    textMuted: Color(0xFF6D7280),
    placeholder: Color(0xFF525766),
    success: Color(0xFF34D399),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    poolGemini: Color(0xFF3B82F6),
    poolPro: Color(0xFF8B5CF6),
    poolClaude: Color(0xFF38BDF8),
  );

  /// Antigravity Desktop Official Light Palette (Default Light)
  static const desktopLight = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFFFFFFF),
    sidebar: Color(0xFFF7F8FA),
    surface: Color(0xFFF4F5F7),
    surfaceElevated: Color(0xFFECEEF2),
    surfaceHover: Color(0xFFE5E7EB),
    codeBg: Color(0xFFF3F4F6),
    codeHeaderBg: Color(0xFFEAECEF),
    userBubble: Color(0xFFF4F5F7),
    border: Color(0xFFE5E7EB),
    borderEtched: Color(0xFFEAECEF),
    specular: Color(0xFFFFFFFF),
    selectionWash: Color(0xFFEAECEF),
    ambientGlowA: Color(0xFF2563EB),
    ambientGlowB: Color(0xFF4F46E5),
    heatLevels: [
      Color(0x0D111318),
      Color(0x362563EB),
      Color(0x662563EB),
      Color(0x994F46E5),
      Color(0xCC4F46E5),
      Color(0xFF1D4ED8),
    ],
    sendButtonBg: Color(0xFF111318),
    sendButtonFg: Color(0xFFFFFFFF),
    accent: Color(0xFF2563EB),
    accentSecondary: Color(0xFF4F46E5),
    textPrimary: Color(0xFF111318),
    textSecondary: Color(0xFF4B5563),
    textMuted: Color(0xFF6B7280),
    placeholder: Color(0xFF9CA3AF),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    poolGemini: Color(0xFF2563EB),
    poolPro: Color(0xFF4F46E5),
    poolClaude: Color(0xFF0284C7),
  );

  /// Quadrant 0A (Default Dark): Deep Slate Mist · Calm DSH Go inspired
  static const mistDark = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF1B1F29),
    sidebar: Color(0xFF141720),
    surface: Color(0xFF232834),
    surfaceElevated: Color(0xFF2B313F),
    surfaceHover: Color(0xFF323848),
    codeBg: Color(0xFF141821),
    codeHeaderBg: Color(0x09FFFFFF),
    userBubble: Color(0xFF293142),
    border: Color(0x22FFFFFF),
    borderEtched: Color(0x16FFFFFF),
    specular: Color(0x16FFFFFF),
    selectionWash: Color(0x14FFFFFF),
    ambientGlowA: Color(0xFF6E8BFF),
    ambientGlowB: Color(0xFF8B7CE8),
    heatLevels: [
      Color(0x0AFFFFFF),
      Color(0x366E8BFF),
      Color(0x666E8BFF),
      Color(0x998B7CE8),
      Color(0xCC9C8AF0),
      Color(0xF2B5A7FA),
    ],
    sendButtonBg: Color(0xFFE6E9F0),
    sendButtonFg: Color(0xFF141720),
    accent: Color(0xFF6E8BFF),
    accentSecondary: Color(0xFF9E8CF2),
    textPrimary: Color(0xFFE6E9F0),
    textSecondary: Color(0xFFB6BBC5),
    textMuted: Color(0xFF8F95A3),
    placeholder: Color(0xFF696F7D),
    success: Color(0xFF53AD82),
    warning: Color(0xFFE8B454),
    danger: Color(0xFFE5645D),
    poolGemini: Color(0xFF6E8BFF),
    poolPro: Color(0xFF9E8CF2),
    poolClaude: Color(0xFF60A7C7),
  );

  /// Quadrant 0B (Default Light): Morning Mist Blue · Calm DSH Go inspired
  static const mistLight = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF0F4FC),
    sidebar: Color(0xFFE5ECF8),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF6F8FD),
    surfaceHover: Color(0xFFE8EEF9),
    codeBg: Color(0xFFEBF0F9),
    codeHeaderBg: Color(0x0A0B152D),
    userBubble: Color(0xFFE0E8F9),
    border: Color(0x1E0B152D),
    borderEtched: Color(0x140B152D),
    specular: Color(0xF5FFFFFF),
    selectionWash: Color(0x100B152D),
    ambientGlowA: Color(0xFF4F6EF7),
    ambientGlowB: Color(0xFF7B68EE),
    heatLevels: [
      Color(0x0D0B152D),
      Color(0x364F6EF7),
      Color(0x664F6EF7),
      Color(0x996B63F0),
      Color(0xCC7B68EE),
      Color(0xFF5B4BDB),
    ],
    sendButtonBg: Color(0xFF181C25),
    sendButtonFg: Color(0xFFFFFFFF),
    accent: Color(0xFF4F6EF7),
    accentSecondary: Color(0xFF7B68EE),
    textPrimary: Color(0xFF181C25),
    textSecondary: Color(0xFF4A5263),
    textMuted: Color(0xFF6B7384),
    placeholder: Color(0xFF8F96A6),
    success: Color(0xFF1B8A5A),
    warning: Color(0xFFD17D0A),
    danger: Color(0xFFD63636),
    poolGemini: Color(0xFF4F6EF7),
    poolPro: Color(0xFF7B68EE),
    poolClaude: Color(0xFF1D89B8),
  );

  /// Quadrant 1 (Flagship): Obsidian Neutral · Dark
  static const obsidianDark = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF101115),
    sidebar: Color(0xFF08080A),
    surface: Color(0xFF17181E),
    surfaceElevated: Color(0xFF1F2129),
    surfaceHover: Color(0xFF24242B),
    codeBg: Color(0xFF09090B),
    codeHeaderBg: Color(0x08FFFFFF),
    userBubble: Color(0xFF19191F),
    border: Color(0x1DFFFFFF),
    borderEtched: Color(0x13FFFFFF),
    specular: Color(0x18FFFFFF),
    selectionWash: Color(0x12FFFFFF),
    ambientGlowA: Color(0xFF4C8DF6),
    ambientGlowB: Color(0xFF9B72CB),
    heatLevels: [
      Color(0x0AFFFFFF),
      Color(0x335B89D6),
      Color(0x61668ED6),
      Color(0x947686DA),
      Color(0xC78A7EDE),
      Color(0xF0B0A2F0),
    ],
    sendButtonBg: Color(0xFFF2F2F5),
    sendButtonFg: Color(0xFF0E0E11),
    accent: Color(0xFF5B89D6),
    accentSecondary: Color(0xFF9B72CB),
    textPrimary: Color(0xFFF2F2F5),
    textSecondary: Color(0xFFBDBDC8),
    textMuted: Color(0xFF8F8F9C),
    placeholder: Color(0xFF62626F),
    success: Color(0xFF50A37B),
    warning: Color(0xFFF2B84B),
    danger: Color(0xFFE5534B),
    poolGemini: Color(0xFF5B89D6),
    poolPro: Color(0xFF846DC9),
    poolClaude: Color(0xFF629EBD),
  );

  /// Quadrant 2 (Alt Dark): Warm Charcoal · Dark
  static const warmCharcoal = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF151413),
    sidebar: Color(0xFF0E0E0D),
    surface: Color(0xFF1D1C1A),
    surfaceElevated: Color(0xFF252320),
    surfaceHover: Color(0xFF2A2824),
    codeBg: Color(0xFF0F0F0E),
    codeHeaderBg: Color(0x09F5F0E6),
    userBubble: Color(0xFF23211E),
    border: Color(0x1DF5F0E6),
    borderEtched: Color(0x13F5F0E6),
    specular: Color(0x17FFFAF2),
    selectionWash: Color(0x12F5F0E6),
    ambientGlowA: Color(0xFFD97757),
    ambientGlowB: Color(0xFFC28A52),
    heatLevels: [
      Color(0x0EF5F0E6),
      Color(0x3DD97757),
      Color(0x70D97757),
      Color(0xA8D97757),
      Color(0xFFD97757),
      Color(0xFFEC9A7E),
    ],
    sendButtonBg: Color(0xFFF2EFE9),
    sendButtonFg: Color(0xFF141413),
    accent: Color(0xFFD97757),
    accentSecondary: Color(0xFFC28A52),
    textPrimary: Color(0xFFF2EFE9),
    textSecondary: Color(0xFFCEC8BC),
    textMuted: Color(0xFFA39E93),
    placeholder: Color(0xFF6E6A61),
    success: Color(0xFF5FA882),
    warning: Color(0xFFD9A05B),
    danger: Color(0xFFE27872),
    poolGemini: Color(0xFFD97757),
    poolPro: Color(0xFFC28A52),
    poolClaude: Color(0xFF5FA882),
  );

  /// Quadrant 3 (Default Light): Daylight Crystal · Light
  static const daylightCrystal = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF9FBFE),
    sidebar: Color(0xFFEAEFF6),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF1F5FB),
    surfaceHover: Color(0xFFE1E9F4),
    codeBg: Color(0xFFEDF2F9),
    codeHeaderBg: Color(0x090F172A),
    userBubble: Color(0xFFEAF1FB),
    border: Color(0x1D0F172A),
    borderEtched: Color(0x120F172A),
    specular: Color(0xF5FFFFFF),
    selectionWash: Color(0x100F172A),
    ambientGlowA: Color(0xFF4C8DF6),
    ambientGlowB: Color(0xFF9B72CB),
    heatLevels: [
      Color(0x0E0F172A),
      Color(0x382563EB),
      Color(0x6B2563EB),
      Color(0x9E4F46E5),
      Color(0xD17C3AED),
      Color(0xFF6D28D9),
    ],
    sendButtonBg: Color(0xFF0F172A),
    sendButtonFg: Color(0xFFFFFFFF),
    accent: Color(0xFF2563EB),
    accentSecondary: Color(0xFF7C3AED),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF5B6B82),
    placeholder: Color(0xFF8392A7),
    success: Color(0xFF168055),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    poolGemini: Color(0xFF2563EB),
    poolPro: Color(0xFF7C3AED),
    poolClaude: Color(0xFF0284C7),
  );

  /// Quadrant 4 (Alt Light): Warm Alabaster · Light
  static const warmAlabaster = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFFAF8F4),
    sidebar: Color(0xFFEFECE5),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF4F1EA),
    surfaceHover: Color(0xFFE5E0D3),
    codeBg: Color(0xFFEFEAE0),
    codeHeaderBg: Color(0x092A2014),
    userBubble: Color(0xFFEFECE2),
    border: Color(0x1F2A2014),
    borderEtched: Color(0x152A2014),
    specular: Color(0xF5FFFFFF),
    selectionWash: Color(0x102A2014),
    ambientGlowA: Color(0xFFC96442),
    ambientGlowB: Color(0xFFF2B84B),
    heatLevels: [
      Color(0x0E2A2014),
      Color(0x38C96442),
      Color(0x70C96442),
      Color(0xADC96442),
      Color(0xFFC96442),
      Color(0xFFAB4E30),
    ],
    sendButtonBg: Color(0xFF181715),
    sendButtonFg: Color(0xFFFFFFFF),
    accent: Color(0xFFC96442),
    accentSecondary: Color(0xFFB07428),
    textPrimary: Color(0xFF181715),
    textSecondary: Color(0xFF3C3934),
    textMuted: Color(0xFF625D54),
    placeholder: Color(0xFF8F897D),
    success: Color(0xFF2C7A56),
    warning: Color(0xFFB46D1E),
    danger: Color(0xFFC44E47),
    poolGemini: Color(0xFFC96442),
    poolPro: Color(0xFFB07428),
    poolClaude: Color(0xFF2C7A56),
  );

  static PrismPalette resolve(PrismThemeId id, Brightness systemBrightness) {
    switch (id) {
      case PrismThemeId.auto:
        return systemBrightness == Brightness.dark
            ? desktopDark
            : desktopLight;
      case PrismThemeId.desktopDark:
        return desktopDark;
      case PrismThemeId.desktopLight:
        return desktopLight;
      case PrismThemeId.mistDark:
        return mistDark;
      case PrismThemeId.mistLight:
        return mistLight;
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
    Color? surfaceHover,
    Color? codeBg,
    Color? codeHeaderBg,
    Color? userBubble,
    Color? border,
    Color? borderEtched,
    Color? specular,
    Color? selectionWash,
    Color? ambientGlowA,
    Color? ambientGlowB,
    List<Color>? heatLevels,
    Color? sendButtonBg,
    Color? sendButtonFg,
    Color? accent,
    Color? accentSecondary,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? placeholder,
    Color? success,
    Color? warning,
    Color? danger,
    Color? poolGemini,
    Color? poolPro,
    Color? poolClaude,
  }) {
    return PrismPalette(
      brightness: brightness ?? this.brightness,
      bg: bg ?? this.bg,
      sidebar: sidebar ?? this.sidebar,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceHover: surfaceHover ?? this.surfaceHover,
      codeBg: codeBg ?? this.codeBg,
      codeHeaderBg: codeHeaderBg ?? this.codeHeaderBg,
      userBubble: userBubble ?? this.userBubble,
      border: border ?? this.border,
      borderEtched: borderEtched ?? this.borderEtched,
      specular: specular ?? this.specular,
      selectionWash: selectionWash ?? this.selectionWash,
      ambientGlowA: ambientGlowA ?? this.ambientGlowA,
      ambientGlowB: ambientGlowB ?? this.ambientGlowB,
      heatLevels: heatLevels ?? this.heatLevels,
      sendButtonBg: sendButtonBg ?? this.sendButtonBg,
      sendButtonFg: sendButtonFg ?? this.sendButtonFg,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      placeholder: placeholder ?? this.placeholder,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      poolGemini: poolGemini ?? this.poolGemini,
      poolPro: poolPro ?? this.poolPro,
      poolClaude: poolClaude ?? this.poolClaude,
    );
  }

  @override
  PrismPalette lerp(covariant ThemeExtension<PrismPalette>? other, double t) {
    if (other is! PrismPalette) return this;
    final nHeat = heatLevels.length < other.heatLevels.length
        ? heatLevels.length
        : other.heatLevels.length;
    return PrismPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceHover: Color.lerp(surfaceHover, other.surfaceHover, t)!,
      codeBg: Color.lerp(codeBg, other.codeBg, t)!,
      codeHeaderBg: Color.lerp(codeHeaderBg, other.codeHeaderBg, t)!,
      userBubble: Color.lerp(userBubble, other.userBubble, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderEtched: Color.lerp(borderEtched, other.borderEtched, t)!,
      specular: Color.lerp(specular, other.specular, t)!,
      selectionWash: Color.lerp(selectionWash, other.selectionWash, t)!,
      ambientGlowA: Color.lerp(ambientGlowA, other.ambientGlowA, t)!,
      ambientGlowB: Color.lerp(ambientGlowB, other.ambientGlowB, t)!,
      heatLevels: List<Color>.generate(
        nHeat,
        (i) => Color.lerp(heatLevels[i], other.heatLevels[i], t)!,
      ),
      sendButtonBg: Color.lerp(sendButtonBg, other.sendButtonBg, t)!,
      sendButtonFg: Color.lerp(sendButtonFg, other.sendButtonFg, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSecondary: Color.lerp(accentSecondary, other.accentSecondary, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      placeholder: Color.lerp(placeholder, other.placeholder, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      poolGemini: Color.lerp(poolGemini, other.poolGemini, t)!,
      poolPro: Color.lerp(poolPro, other.poolPro, t)!,
      poolClaude: Color.lerp(poolClaude, other.poolClaude, t)!,
    );
  }
}

/// Refined minimal geometric 4-point Antigravity/Prism mark — no heavy dark box.
class AgyBrandMark extends StatelessWidget {
  final double size;
  final Color? color;

  const AgyBrandMark({super.key, this.size = 18, this.color});

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return CustomPaint(
      size: Size.square(size),
      painter: _AgyBrandMarkPainter(
        accent: color ?? p.accent,
        secondary: p.accentSecondary,
      ),
    );
  }
}

/// Kept as an alias so any legacy reference renders the clean [AgyBrandMark].
class ObsidianPrismLogo extends StatelessWidget {
  final double size;

  const ObsidianPrismLogo({super.key, this.size = 18});

  @override
  Widget build(BuildContext context) => AgyBrandMark(size: size);
}

class _AgyBrandMarkPainter extends CustomPainter {
  final Color accent;
  final Color secondary;

  const _AgyBrandMarkPainter({
    required this.accent,
    required this.secondary,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final r = s * 0.44;
    final inner = s * 0.14;

    final star = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + inner * 0.35, c.dy - inner * 0.35, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + inner * 0.35, c.dy + inner * 0.35, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - inner * 0.35, c.dy + inner * 0.35, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - inner * 0.35, c.dy - inner * 0.35, c.dx, c.dy - r)
      ..close();

    final rect = Rect.fromLTWH(0, 0, s, s);
    canvas.drawPath(
      star,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent, secondary],
        ).createShader(rect),
    );

    final core = Path()
      ..moveTo(c.dx, c.dy - r * 0.34)
      ..lineTo(c.dx + r * 0.34, c.dy)
      ..lineTo(c.dx, c.dy + r * 0.34)
      ..lineTo(c.dx - r * 0.34, c.dy)
      ..close();
    canvas.drawPath(core, Paint()..color = Colors.white.withAlpha(220));
  }

  @override
  bool shouldRepaint(covariant _AgyBrandMarkPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.secondary != secondary;
}

/// Obsidian Prism razor-thin 1px Google 4-stop top edge specular filament.
class PrismTopFilament extends StatelessWidget {
  final double leftFraction;
  final double widthFraction;
  final double opacity;

  const PrismTopFilament({
    super.key,
    this.leftFraction = 0.08,
    this.widthFraction = 0.40,
    this.opacity = 0.72,
  });

  @override
  Widget build(BuildContext context) {
    final a = (opacity.clamp(0.0, 1.0) * 255).round();
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final maxW = constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
          final left = maxW * leftFraction;
          final width = maxW * widthFraction;
          return Align(
            alignment: Alignment.topLeft,
            child: Container(
              margin: EdgeInsets.only(left: left),
              width: width,
              height: 1.2,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    const Color(0xFF4C8DF6).withAlpha(a),
                    const Color(0xFF9B72CB).withAlpha(a),
                    const Color(0xFFEA5A60).withAlpha(a),
                    const Color(0xFFF2B84B).withAlpha(a),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.22, 0.48, 0.72, 0.88, 1.0],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Optical surface decoration matching Obsidian Prism's faceted etched hairline
/// borders and dual-depth shadow layering.
BoxDecoration prismSurfaceDecoration(
  PrismPalette p, {
  double radius = 10,
  Color? fill,
  bool elevated = false,
  Color? borderColor,
}) {
  final isDark = p.brightness == Brightness.dark;
  return BoxDecoration(
    color: fill ?? (elevated ? p.surfaceElevated : p.surface),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor ?? p.borderEtched, width: 1),
    boxShadow: [
      if (isDark)
        BoxShadow(
          color: Colors.black.withAlpha(elevated ? 96 : 64),
          blurRadius: elevated ? 22 : 12,
          offset: Offset(0, elevated ? 8 : 3),
        )
      else
        BoxShadow(
          color: const Color(0xFF0F172A).withAlpha(elevated ? 22 : 14),
          blurRadius: elevated ? 20 : 10,
          offset: Offset(0, elevated ? 6 : 2),
        ),
    ],
  );
}

/// JetBrains IDE "Islands" floating panel decoration calibrated separately for
/// light & dark surfaces against the recessed matte backdrop (`p.sidebar`).
BoxDecoration islandDecoration(
  PrismPalette p, {
  double radius = 22,
  Color? fill,
  Color? borderColor,
  double shadowScale = 1.0,
}) {
  final isDark = p.brightness == Brightness.dark;
  return BoxDecoration(
    color: fill ?? p.surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: borderColor ??
          (isDark ? const Color(0x20FFFFFF) : const Color(0x180B152D)),
      width: 1,
    ),
    boxShadow: [
      BoxShadow(
        color: (isDark ? const Color(0xFF03060D) : const Color(0xFF0B152D))
            .withAlpha(((isDark ? 98 : 18) * shadowScale).round().clamp(0, 255)),
        blurRadius: isDark ? 22 * shadowScale : 18 * shadowScale,
        offset: Offset(0, 5 * shadowScale),
      ),
      if (!isDark)
        BoxShadow(
          color: const Color(0xFF0B152D)
              .withAlpha((9 * shadowScale).round().clamp(0, 255)),
          blurRadius: 5 * shadowScale,
          offset: const Offset(0, 1),
        ),
    ],
  );
}

/// Gemini 5.20 Neural Expressive flowing 4-stop gradient aura bar.
/// Zero animation cost when [active] is false.
class NeuralAuraBar extends StatefulWidget {
  final bool active;

  const NeuralAuraBar({super.key, required this.active});

  @override
  State<NeuralAuraBar> createState() => _NeuralAuraBarState();
}

class _NeuralAuraBarState extends State<NeuralAuraBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant NeuralAuraBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) {
          final shift = _ctrl.value * 2.0;
          final flowGradient = LinearGradient(
            begin: Alignment(-1.0 + shift, 0),
            end: Alignment(1.0 + shift, 0),
            tileMode: TileMode.mirror,
            colors: const [
              Color(0xFF4C8DF6),
              Color(0xFF9B72CB),
              Color(0xFFEA5A60),
              Color(0xFFF2B84B),
              Color(0xFF4C8DF6),
            ],
          );
          final softTint = Color.lerp(
            const Color(0xFF4C8DF6),
            const Color(0xFF9B72CB),
            (_ctrl.value - 0.5).abs() * 2.0,
          )!;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 2.5,
                width: double.infinity,
                decoration: BoxDecoration(gradient: flowGradient),
              ),
              Container(
                height: 14,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      softTint.withAlpha(38),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

ThemeData buildPrismTheme(PrismPalette p, AppFont font) {
  final isDark = p.brightness == Brightness.dark;
  final useFlex = font == AppFont.googleSansFlex;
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

  final baseText = isDark
      ? Typography.material2021().white
      : Typography.material2021().black;

  // IMPORTANT: Never pin FontVariation('wght', ...) on bodyMedium / bodyLarge!
  // Android's CJK fallback font (e.g. HyperOS MiSans) is also variable and a pinned
  // weight overrides FontWeight.bold in Markdown **bold** spans.
  final textTheme = baseText.apply(
    fontFamily: font.fontFamily,
    bodyColor: p.textPrimary,
    displayColor: p.textPrimary,
  ).copyWith(
    displaySmall: flexStyle(
      useFlex: useFlex,
      fontSize: 28,
      wght: 540,
      rond: 80,
      wdth: 102,
      color: p.textPrimary,
    ),
    headlineSmall: flexStyle(
      useFlex: useFlex,
      fontSize: 20,
      wght: 620,
      rond: 80,
      color: p.textPrimary,
    ),
    titleMedium: flexStyle(
      useFlex: useFlex,
      fontSize: 15,
      wght: 620,
      rond: 70,
      color: p.textPrimary,
    ),
    titleSmall: flexStyle(
      useFlex: useFlex,
      fontSize: 13.5,
      wght: 600,
      rond: 60,
      color: p.textPrimary,
    ),
    bodyLarge: TextStyle(
      fontFamily: font.fontFamily,
      fontSize: 15,
      height: 1.65,
      color: p.textPrimary,
    ),
    bodyMedium: TextStyle(
      fontFamily: font.fontFamily,
      fontSize: 14,
      height: 1.55,
      color: p.textPrimary,
    ),
    bodySmall: TextStyle(
      fontFamily: font.fontFamily,
      fontSize: 12,
      color: p.textSecondary,
    ),
    labelLarge: flexStyle(
      useFlex: useFlex,
      fontSize: 13,
      wght: 580,
      rond: 75,
      color: p.textPrimary,
    ),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    fontFamily: font.fontFamily,
    textTheme: textTheme,
    dividerColor: p.borderEtched,
    extensions: [p],
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 52,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.borderEtched, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.textPrimary,
        side: BorderSide(color: p.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceElevated,
      hintStyle: TextStyle(color: p.placeholder),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.borderEtched),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.borderEtched),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: p.accent, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? p.surfaceElevated : p.textPrimary,
      contentTextStyle: TextStyle(color: isDark ? p.textPrimary : Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
