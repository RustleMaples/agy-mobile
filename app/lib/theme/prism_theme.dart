import 'dart:ui' show FontVariation;

import 'package:flutter/material.dart';

import '../themes/semantic_colors.dart';
import '../themes/surfaces.dart';

enum PrismThemeId {
  auto,
  desktopDark,
  desktopLight,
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
        return '跟随系统';
      case PrismThemeId.desktopDark:
        return '深色';
      case PrismThemeId.desktopLight:
        return '浅色';
    }
  }

  String get subtitle {
    switch (this) {
      case PrismThemeId.auto:
        return '浅色与深色自动跟随系统外观';
      case PrismThemeId.desktopDark:
        return 'Antigravity 官方深色界面';
      case PrismThemeId.desktopLight:
        return 'Antigravity 官方浅色界面';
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

/// Google 4-color accent palette (Blue, Indigo/Blue, Green, Amber/Red).
const List<Color> kPrismSpectrum = [
  Color(0xFF3279F9),
  Color(0xFF8AB4F8),
  Color(0xFF34A853),
  Color(0xFFFBBC04),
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
    final ext = Theme.of(context).extension<PrismPalette>();
    if (ext != null) return ext;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dsh = theme.extension<DshColors>();
    final surfaces = theme.extension<DshSurfaces>();
    if (dsh != null && surfaces != null) {
      final isDark = theme.brightness == Brightness.dark;
      return PrismPalette(
        brightness: theme.brightness,
        bg: surfaces.backdropTop,
        sidebar: surfaces.sheet.fallbackFill,
        surface: surfaces.card.fallbackFill,
        surfaceElevated: scheme.surfaceContainerHigh,
        surfaceHover: scheme.surfaceContainerHighest,
        codeBg: dsh.codeWellBg,
        codeHeaderBg: dsh.codeWellHeader,
        userBubble: surfaces.userBubble,
        border: scheme.outlineVariant,
        borderEtched: dsh.codeWellBorder,
        specular: surfaces.chrome.rim,
        selectionWash: scheme.primary.withValues(alpha: isDark ? 0.18 : 0.09),
        ambientGlowA: surfaces.glowPrimary,
        ambientGlowB: surfaces.glowSecondary,
        heatLevels: [
          scheme.primary.withValues(alpha: 0.06),
          scheme.primary.withValues(alpha: 0.22),
          scheme.primary.withValues(alpha: 0.42),
          scheme.primary.withValues(alpha: 0.62),
          scheme.primary.withValues(alpha: 0.82),
          scheme.primary,
        ],
        sendButtonBg: scheme.primary,
        sendButtonFg: scheme.onPrimary,
        accent: scheme.primary,
        accentSecondary: scheme.secondary,
        textPrimary: scheme.onSurface,
        textSecondary: scheme.onSurfaceVariant,
        textMuted: dsh.textTertiary,
        placeholder: dsh.textDisabled,
        success: dsh.success,
        warning: dsh.warning,
        danger: dsh.danger,
        poolGemini: scheme.primary,
        poolPro: dsh.info,
        poolClaude: dsh.warning,
      );
    }
    return theme.brightness == Brightness.dark ? desktopDark : desktopLight;
  }

  /// Google Antigravity Official Dark Palette (`antigravity.google` CSS tokens)
  static const desktopDark = PrismPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF121317),
    sidebar: Color(0xFF0D0E12),
    surface: Color(0xFF18191D),
    surfaceElevated: Color(0xFF212226),
    surfaceHover: Color(0xFF2F3034),
    codeBg: Color(0xFF0E0F13),
    codeHeaderBg: Color(0xFF18191D),
    userBubble: Color(0xFF1E2027),
    border: Color(0xFF2C2E35),
    borderEtched: Color(0xFF1F2127),
    specular: Color(0x0DFFFFFF),
    selectionWash: Color(0xFF24262E),
    ambientGlowA: Color(0xFF3279F9),
    ambientGlowB: Color(0xFF8AB4F8),
    heatLevels: [
      Color(0x0AFFFFFF),
      Color(0x363279F9),
      Color(0x663279F9),
      Color(0x998AB4F8),
      Color(0xCC8AB4F8),
      Color(0xFFD2E3FC),
    ],
    sendButtonBg: Color(0xFFF8F9FC),
    sendButtonFg: Color(0xFF121317),
    accent: Color(0xFF3279F9),
    accentSecondary: Color(0xFF8AB4F8),
    textPrimary: Color(0xFFF8F9FC),
    textSecondary: Color(0xFFB2BBC5),
    textMuted: Color(0xFF808694),
    placeholder: Color(0xFF5F6573),
    success: Color(0xFF34A853),
    warning: Color(0xFFFBBC04),
    danger: Color(0xFFEA4335),
    poolGemini: Color(0xFF3279F9),
    poolPro: Color(0xFF8AB4F8),
    poolClaude: Color(0xFF34A853),
  );

  /// Google Antigravity Official Light Palette (`antigravity.google` CSS tokens)
  static const desktopLight = PrismPalette(
    brightness: Brightness.light,
    bg: Color(0xFFFFFFFF),
    sidebar: Color(0xFFF8F9FC),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF0F1F5),
    surfaceHover: Color(0xFFE6EAF0),
    codeBg: Color(0xFFF8F9FC),
    codeHeaderBg: Color(0xFFF0F1F5),
    userBubble: Color(0xFFF0F4F9),
    border: Color(0xFFDADCE0),
    borderEtched: Color(0xFFE8EAED),
    specular: Color(0xFFFFFFFF),
    selectionWash: Color(0xFFE8F0FE),
    ambientGlowA: Color(0xFF1A73E8),
    ambientGlowB: Color(0xFF1557B0),
    heatLevels: [
      Color(0x0D202124),
      Color(0x361A73E8),
      Color(0x661A73E8),
      Color(0x994285F4),
      Color(0xCC1A73E8),
      Color(0xFF1557B0),
    ],
    sendButtonBg: Color(0xFF1F1F1F),
    sendButtonFg: Color(0xFFFFFFFF),
    accent: Color(0xFF1A73E8),
    accentSecondary: Color(0xFF1557B0),
    textPrimary: Color(0xFF202124),
    textSecondary: Color(0xFF444746),
    textMuted: Color(0xFF6A6A71),
    placeholder: Color(0xFF9AA0A6),
    success: Color(0xFF188038),
    warning: Color(0xFFE37400),
    danger: Color(0xFFD93025),
    poolGemini: Color(0xFF1A73E8),
    poolPro: Color(0xFF4285F4),
    poolClaude: Color(0xFF188038),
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

/// Clean geometric Antigravity delta-arch emblem matching Antigravity Desktop.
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
        primary: p.textPrimary,
      ),
    );
  }
}

class ObsidianPrismLogo extends StatelessWidget {
  final double size;

  const ObsidianPrismLogo({super.key, this.size = 18});

  @override
  Widget build(BuildContext context) => AgyBrandMark(size: size);
}

class _AgyBrandMarkPainter extends CustomPainter {
  final Color accent;
  final Color primary;

  const _AgyBrandMarkPainter({
    required this.accent,
    required this.primary,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final arch = Path()
      ..moveTo(w * 0.16, h * 0.84)
      ..cubicTo(
        w * 0.34,
        h * 0.24,
        w * 0.42,
        h * 0.14,
        w * 0.50,
        h * 0.14,
      )
      ..cubicTo(
        w * 0.58,
        h * 0.14,
        w * 0.66,
        h * 0.24,
        w * 0.84,
        h * 0.84,
      );

    canvas.drawPath(
      arch,
      Paint()
        ..color = primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.14).clamp(1.8, 4.5)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final crossbar = Path()
      ..moveTo(w * 0.29, h * 0.61)
      ..quadraticBezierTo(w * 0.50, h * 0.49, w * 0.71, h * 0.61);

    canvas.drawPath(
      crossbar,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.13).clamp(1.6, 4.0)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AgyBrandMarkPainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.primary != primary;
}

/// Removed rainbow Prism accent filament in favor of clean Google Antigravity chrome.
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
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Clean Google surface decoration with subtle hairline border and soft shadow.
BoxDecoration prismSurfaceDecoration(
  PrismPalette p, {
  double radius = 12,
  Color? fill,
  bool elevated = false,
  Color? borderColor,
}) {
  final isDark = p.brightness == Brightness.dark;
  return BoxDecoration(
    color: fill ?? (elevated ? p.surfaceElevated : p.surface),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: borderColor ?? p.border, width: 1),
    boxShadow: [
      if (!isDark)
        BoxShadow(
          color: const Color(0xFF202124).withAlpha(elevated ? 16 : 8),
          blurRadius: elevated ? 16 : 8,
          offset: Offset(0, elevated ? 4 : 2),
        ),
    ],
  );
}

/// Clean Google Material elevation surface decoration.
BoxDecoration islandDecoration(
  PrismPalette p, {
  double radius = 16,
  Color? fill,
  Color? borderColor,
  double shadowScale = 1.0,
}) {
  final isDark = p.brightness == Brightness.dark;
  return BoxDecoration(
    color: fill ?? p.surface,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: borderColor ?? p.border,
      width: 1,
    ),
    boxShadow: [
      BoxShadow(
        color: (isDark ? Colors.black : const Color(0xFF202124)).withAlpha(
          ((isDark ? 64 : 18) * shadowScale).round().clamp(0, 255),
        ),
        blurRadius: 16 * shadowScale,
        offset: Offset(0, 4 * shadowScale),
      ),
    ],
  );
}

/// Subtle monochromatic Google streaming indicator bar.
class NeuralAuraBar extends StatelessWidget {
  final bool active;

  const NeuralAuraBar({super.key, required this.active});

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    final p = PrismPalette.of(context);
    return IgnorePointer(
      child: SizedBox(
        height: 2,
        width: double.infinity,
        child: LinearProgressIndicator(
          backgroundColor: Colors.transparent,
          valueColor: AlwaysStoppedAnimation<Color>(p.accent.withAlpha(180)),
        ),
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
  final textTheme = baseText
      .apply(
        fontFamily: font.fontFamily,
        bodyColor: p.textPrimary,
        displayColor: p.textPrimary,
      )
      .copyWith(
        displaySmall: flexStyle(
          useFlex: useFlex,
          fontSize: 28,
          wght: 540,
          rond: 40,
          color: p.textPrimary,
        ),
        headlineSmall: flexStyle(
          useFlex: useFlex,
          fontSize: 20,
          wght: 600,
          rond: 40,
          color: p.textPrimary,
        ),
        titleMedium: flexStyle(
          useFlex: useFlex,
          fontSize: 15,
          wght: 600,
          rond: 40,
          color: p.textPrimary,
        ),
        titleSmall: flexStyle(
          useFlex: useFlex,
          fontSize: 13.5,
          wght: 600,
          rond: 40,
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
          rond: 40,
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
      toolbarHeight: 48,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.borderEtched, width: 1),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: isDark ? p.surface : p.bg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: isDark ? p.surfaceElevated : p.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: p.border),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return p.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return p.accent;
        return p.surfaceElevated;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        return p.border;
      }),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: p.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.textPrimary,
        side: BorderSide(color: p.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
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
      contentTextStyle:
          TextStyle(color: isDark ? p.textPrimary : Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
