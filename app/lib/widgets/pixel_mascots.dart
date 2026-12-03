import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum PixelMascotStyle {
  bugdroid,
  clawd,
  ferris,
  duo,
}

extension PixelMascotStyleMeta on PixelMascotStyle {
  String get label {
    switch (this) {
      case PixelMascotStyle.bugdroid:
        return 'Android × Gemini';
      case PixelMascotStyle.clawd:
        return 'Clawd';
      case PixelMascotStyle.ferris:
        return 'Ferris';
      case PixelMascotStyle.duo:
        return '双宠搭档';
    }
  }

  String get subtitle {
    switch (this) {
      case PixelMascotStyle.bugdroid:
        return 'Google 小绿人与棱镜星';
      case PixelMascotStyle.clawd:
        return 'Claude Code 赤陶小蟹';
      case PixelMascotStyle.ferris:
        return 'Rust 橘红大钳蟹';
      case PixelMascotStyle.duo:
        return 'Bugdroid × Clawd 同框';
    }
  }
}

enum MascotMood {
  idle,
  thinking,
  working,
  happy,
}

/// Interactive, crisp 8-bit pixel mascot companion with multi-frame motion,
/// background pause support, and tap-to-poke surprise jump.
class PixelMascot extends StatefulWidget {
  final PixelMascotStyle style;
  final MascotMood mood;
  final bool paused;
  final bool interactive;
  final double scale;

  const PixelMascot({
    super.key,
    required this.style,
    this.mood = MascotMood.idle,
    this.paused = false,
    this.interactive = true,
    this.scale = 1.0,
  });

  @override
  State<PixelMascot> createState() => _PixelMascotState();
}

class _PixelMascotState extends State<PixelMascot> {
  Timer? _timer;
  int _tick = 0;
  int _pokeFrames = 0;

  @override
  void initState() {
    super.initState();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant PixelMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    if (widget.paused) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(milliseconds: 165), (_) {
      if (!mounted) return;
      setState(() {
        _tick = (_tick + 1) % 48;
        if (_pokeFrames > 0) _pokeFrames--;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _handleTap() {
    if (!widget.interactive) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pokeFrames = 7;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseW = widget.style == PixelMascotStyle.duo ? 64.0 : 34.0;
    const baseH = 28.0;
    final paint = RepaintBoundary(
      child: CustomPaint(
        size: Size(baseW * widget.scale, baseH * widget.scale),
        painter: _PixelMascotPainter(
          style: widget.style,
          mood: widget.mood,
          tick: _tick,
          poked: _pokeFrames > 0,
          pokeStep: _pokeFrames,
          isDark: isDark,
          scale: widget.scale,
        ),
      ),
    );

    if (!widget.interactive) {
      return IgnorePointer(child: paint);
    }
    return Semantics(
      button: true,
      label: '${widget.style.label} 像素桌宠',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: paint,
      ),
    );
  }
}

class _PixelMascotPainter extends CustomPainter {
  final PixelMascotStyle style;
  final MascotMood mood;
  final int tick;
  final bool poked;
  final int pokeStep;
  final bool isDark;
  final double scale;

  const _PixelMascotPainter({
    required this.style,
    required this.mood,
    required this.tick,
    required this.poked,
    required this.pokeStep,
    required this.isDark,
    required this.scale,
  });

  void _px(Canvas c, double ox, double oy, double px, int x, int y, Color col,
      [int w = 1, int h = 1]) {
    c.drawRect(
      Rect.fromLTWH(ox + x * px, oy + y * px, w * px, h * px),
      Paint()
        ..color = col
        ..isAntiAlias = false,
    );
  }

  bool get _isBlink => !poked && mood != MascotMood.happy && (tick % 24 == 18);

  int get _lookOffset =>
      (mood == MascotMood.idle && tick % 16 >= 10 && tick % 16 <= 13) ? 1 : 0;

  double _hopY(double px, {int phase = 0}) {
    if (poked) {
      return (pokeStep % 2 == 1) ? -px * 2.0 : -px * 1.0;
    }
    switch (mood) {
      case MascotMood.idle:
        return ((tick + phase) % 8 < 4) ? 0.0 : -px * 0.5;
      case MascotMood.thinking:
        return [0.0, -px * 0.5, -px, -px * 0.5][(tick + phase) % 4];
      case MascotMood.working:
        return ((tick + phase) % 2 == 0) ? 0.0 : -px * 1.0;
      case MascotMood.happy:
        return [0.0, -px * 1.5, -px * 2.0, -px * 0.5][(tick + phase) % 4];
    }
  }

  void _drawHeart(Canvas c, double ox, double oy, double px) {
    final heartCol = const Color(0xFFFF5C8A);
    _px(c, ox, oy, px, 1, 0, heartCol);
    _px(c, ox, oy, px, 3, 0, heartCol);
    _px(c, ox, oy, px, 0, 1, heartCol, 5, 1);
    _px(c, ox, oy, px, 1, 2, heartCol, 3, 1);
    _px(c, ox, oy, px, 2, 3, heartCol);
  }

  void _drawSpark(Canvas c, double ox, double oy, double px, int x, int y, Color col) {
    _px(c, ox, oy, px, x, y - 1, col);
    _px(c, ox, oy, px, x - 1, y, col, 3, 1);
    _px(c, ox, oy, px, x, y + 1, col);
  }

  /// Authentic Google Android Bugdroid + twinkling Gemini 4-point prism star.
  void _drawBugdroid(Canvas c, double baseOx, double baseOy, double px) {
    final oy = baseOy + _hopY(px);
    final ox = baseOx;
    final body = const Color(0xFF3DDC84);
    final hi = const Color(0xFF7BF2AE);
    final shade = const Color(0xFF22A85E);
    final eye = isDark ? const Color(0xFF0E1612) : const Color(0xFFFFFFFF);
    final wiggle = (mood == MascotMood.working || poked) ? (tick % 2 == 0 ? 0 : 1) : 0;

    // Antennae
    _px(c, ox, oy, px, 3 + wiggle, 2, body);
    _px(c, ox, oy, px, 4, 3, body);
    _px(c, ox, oy, px, 9 - wiggle, 2, body);
    _px(c, ox, oy, px, 8, 3, body);

    // Rounded head dome
    _px(c, ox, oy, px, 4, 4, hi, 5, 1);
    _px(c, ox, oy, px, 3, 5, body, 7, 1);
    _px(c, ox, oy, px, 2, 6, body, 9, 3);

    // Eyes
    if (mood == MascotMood.happy || poked) {
      // ^ ^ happy pixel arcs
      _px(c, ox, oy, px, 4, 6, eye);
      _px(c, ox, oy, px, 8, 6, eye);
    } else if (_isBlink) {
      _px(c, ox, oy, px, 4, 7, shade);
      _px(c, ox, oy, px, 8, 7, shade);
    } else {
      final lx = _lookOffset;
      _px(c, ox, oy, px, 4 + lx.clamp(0, 1), 6, eye, 1, 2);
      _px(c, ox, oy, px, 8 + lx.clamp(-1, 0), 6, eye, 1, 2);
    }

    // Neck hairline
    _px(c, ox, oy, px, 2, 9, shade, 9, 1);

    // Torso
    _px(c, ox, oy, px, 2, 10, body, 9, 4);
    _px(c, ox, oy, px, 3, 14, shade, 7, 1);
    _px(c, ox, oy, px, 3, 10, hi, 2, 1); // subtle shoulder shine

    // Arms (wave on work/happy/poke)
    final waveL = (mood == MascotMood.working || mood == MascotMood.happy || poked) &&
        tick % 2 == 0;
    final waveR = (mood == MascotMood.working || mood == MascotMood.happy || poked) &&
        tick % 2 == 1;
    _px(c, ox, oy, px, 0, waveL ? 8 : 10, shade, 2, 3);
    _px(c, ox, oy, px, 11, waveR ? 8 : 10, shade, 2, 3);

    // Legs (subtle alternate march when working)
    final stepA = (mood == MascotMood.working && tick % 2 == 0) ? 1 : 0;
    final stepB = (mood == MascotMood.working && tick % 2 == 1) ? 1 : 0;
    _px(c, ox, oy, px, 4, 15, shade, 2, 2 - stepA);
    _px(c, ox, oy, px, 7, 15, shade, 2, 2 - stepB);

    // Gemini prism star hovering top-right
    final starColors = [
      const Color(0xFF4C8DF6),
      const Color(0xFF9B72CB),
      const Color(0xFFEA5A60),
      const Color(0xFFF2B84B),
    ];
    final sc = starColors[(tick ~/ 3) % starColors.length];
    final showStar = mood != MascotMood.idle || tick % 6 < 4 || poked;
    if (showStar) {
      final sy = (tick % 4 < 2) ? 2 : 3;
      _drawSpark(c, ox, baseOy, px, 14, sy, sc);
    }
    if (poked) {
      _drawHeart(c, ox + 11 * px, baseOy - 1 * px, px * 0.8);
    }
  }

  /// Authentic Claude Code terracotta Clawd sprite with animated scuttle legs & sparks.
  void _drawClawd(Canvas c, double baseOx, double baseOy, double px) {
    final oy = baseOy + _hopY(px, phase: 2);
    final ox = baseOx;
    final terra = const Color(0xFFDA7756);
    final hi = const Color(0xFFF2997A);
    final dark = const Color(0xFFB55637);
    final eye = isDark ? const Color(0xFF1A1412) : const Color(0xFF281812);

    // Rectangular pixel crab body
    _px(c, ox, oy, px, 2, 5, hi, 9, 1);
    _px(c, ox, oy, px, 2, 6, terra, 9, 5);
    _px(c, ox, oy, px, 2, 11, dark, 9, 1);

    // Side pincer arms (raise when excited/working)
    final armY = (mood == MascotMood.working || mood == MascotMood.happy || poked) &&
            tick % 2 == 0
        ? 6
        : 8;
    _px(c, ox, oy, px, 0, armY, terra, 2, 2);
    _px(c, ox, oy, px, 11, armY, terra, 2, 2);

    // Eyes
    if (mood == MascotMood.happy || poked) {
      _px(c, ox, oy, px, 4, 7, eye, 1, 1);
      _px(c, ox, oy, px, 8, 7, eye, 1, 1);
    } else if (_isBlink) {
      _px(c, ox, oy, px, 4, 8, dark, 1, 1);
      _px(c, ox, oy, px, 8, 8, dark, 1, 1);
    } else {
      final lx = _lookOffset;
      _px(c, ox, oy, px, 4 + lx.clamp(0, 1), 7, eye, 1, 2);
      _px(c, ox, oy, px, 8 + lx.clamp(-1, 0), 7, eye, 1, 2);
    }

    // 4 alternating scuttling legs
    final alt = (mood == MascotMood.working || poked) ? (tick % 2) : ((tick ~/ 4) % 2);
    _px(c, ox, oy, px, 2, 12, dark, 1, alt == 0 ? 3 : 2);
    _px(c, ox, oy, px, 4, 12, dark, 1, alt == 1 ? 3 : 2);
    _px(c, ox, oy, px, 8, 12, dark, 1, alt == 0 ? 3 : 2);
    _px(c, ox, oy, px, 10, 12, dark, 1, alt == 1 ? 3 : 2);

    if (mood == MascotMood.thinking || mood == MascotMood.working) {
      final spCol = tick % 2 == 0 ? hi : const Color(0xFFF2B84B);
      _drawSpark(c, ox, baseOy, px, 6 + (tick % 3), 2, spCol);
    }
    if (poked) {
      _drawHeart(c, ox + 10 * px, baseOy - 1 * px, px * 0.8);
    }
  }

  /// Authentic Rust Ferris pixel crab with stalk eyes, ridged shell, and snapping claws.
  void _drawFerris(Canvas c, double baseOx, double baseOy, double px) {
    final oy = baseOy + _hopY(px);
    final ox = baseOx;
    final rust = const Color(0xFFF74C00);
    final hi = const Color(0xFFFF8347);
    final dark = const Color(0xFFB33200);
    final sclera = Colors.white;
    final pupil = const Color(0xFF1A1412);

    // Raised stalk eyes
    _px(c, ox, oy, px, 4, 5, rust);
    _px(c, ox, oy, px, 9, 5, rust);
    if (_isBlink) {
      _px(c, ox, oy, px, 4, 4, dark);
      _px(c, ox, oy, px, 9, 4, dark);
    } else {
      _px(c, ox, oy, px, 3, 3, sclera, 2, 2);
      _px(c, ox, oy, px, 8, 3, sclera, 2, 2);
      final lx = _lookOffset;
      _px(c, ox, oy, px, 4 + lx.clamp(-1, 0), 4, pupil);
      _px(c, ox, oy, px, 9 + lx.clamp(-1, 0), 4, pupil);
    }

    // Ridged dome shell
    _px(c, ox, oy, px, 4, 6, hi, 6, 1);
    _px(c, ox, oy, px, 3, 7, rust, 8, 1);
    _px(c, ox, oy, px, 2, 8, rust, 10, 4);
    _px(c, ox, oy, px, 3, 12, dark, 8, 1);
    // Cute crab smile
    _px(c, ox, oy, px, 6, 10, dark, 2, 1);

    // Snapping pincers on left and right
    final snap = (mood == MascotMood.working || poked) && (tick % 2 == 0);
    _px(c, ox, oy, px, 0, snap ? 5 : 6, rust, 2, 1);
    _px(c, ox, oy, px, 0, 7, rust, 2, 2);
    _px(c, ox, oy, px, 12, snap ? 5 : 6, rust, 2, 1);
    _px(c, ox, oy, px, 12, 7, rust, 2, 2);

    // Scuttling side legs
    final alt = (mood == MascotMood.working || poked) ? (tick % 2) : ((tick ~/ 4) % 2);
    _px(c, ox, oy, px, 2, 13, dark, 2, alt == 0 ? 2 : 1);
    _px(c, ox, oy, px, 5, 13, dark, 1, alt == 1 ? 2 : 1);
    _px(c, ox, oy, px, 8, 13, dark, 1, alt == 0 ? 2 : 1);
    _px(c, ox, oy, px, 10, 13, dark, 2, alt == 1 ? 2 : 1);

    if (mood == MascotMood.thinking) {
      _drawSpark(c, ox, baseOy, px, 7, 1, const Color(0xFFF2B84B));
    }
    if (poked) {
      _drawHeart(c, ox + 11 * px, baseOy - 1 * px, px * 0.8);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final px = 1.65 * scale;
    const baseOy = -1.5;
    switch (style) {
      case PixelMascotStyle.bugdroid:
        _drawBugdroid(canvas, 3 * scale, baseOy, px);
        break;
      case PixelMascotStyle.clawd:
        _drawClawd(canvas, 4 * scale, baseOy, px);
        break;
      case PixelMascotStyle.ferris:
        _drawFerris(canvas, 3 * scale, baseOy, px);
        break;
      case PixelMascotStyle.duo:
        _drawBugdroid(canvas, 1 * scale, baseOy, px);
        _drawClawd(canvas, 33 * scale, baseOy + 1, px * 0.96);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _PixelMascotPainter old) =>
      old.style != style ||
      old.mood != mood ||
      old.tick != tick ||
      old.poked != poked ||
      old.pokeStep != pokeStep ||
      old.isDark != isDark ||
      old.scale != scale;
}
