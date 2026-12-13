// Adapted from ccch1mneyyy/dsh-Go `ui/theme/backdrop.dart`:
// Full-page OKLCH gradient backdrop + two radial glows + synchronized top/bottom
// BackdropVeil & ProgressiveBlur bands so scrolling chat/bars share one canvas.

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../common/progressive_blur.dart';
import 'backdrop_frame.dart';
import 'motion.dart';
import 'surfaces.dart';

/// 全屏页面背景:**竖向雾蓝渐变 + 两团极淡的光**。
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child, this.glow = true});

  final Widget child;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final s = DshSurfaces.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _BackdropPainter(
                  top: s.backdropTop,
                  bottom: s.backdropBottom,
                  glowPrimary: glow ? s.glowPrimary : null,
                  glowSecondary: glow ? s.glowSecondary : null,
                ),
              ),
            ),
          ),
        ),
        Material(type: MaterialType.transparency, child: child),
      ],
    );
  }
}

/// [AppBackdrop] 的一角:同一张背景,只画底部 [solidHeight] + [feather] 这一条,
/// 底部 [solidHeight] 实心,往上 [feather] 缓缓淡出。
class BackdropVeil extends StatelessWidget {
  const BackdropVeil({
    super.key,
    required this.solidHeight,
    this.feather = 14,
    this.glow = true,
    this.progressiveBlur = false,
    this.blurSigma = 8,
  }) : fromTop = false;

  BackdropVeil.top({
    super.key,
    required double height,
    this.feather = 14,
    this.glow = true,
    this.progressiveBlur = false,
    this.blurSigma = 8,
  }) : solidHeight = _FixedHeight(height),
       fromTop = true;

  final ValueListenable<double> solidHeight;
  final double feather;
  final bool glow;
  final bool progressiveBlur;
  final double blurSigma;
  final bool fromTop;

  @override
  Widget build(BuildContext context) {
    final s = DshSurfaces.of(context);
    final frame = BackdropFrame.maybeOf(context);
    final area = frame?.area ?? MediaQuery.sizeOf(context);
    final origin = frame?.origin ?? Offset.zero;
    final band = CustomPaint(
      size: Size.infinite,
      painter: _VeilPainter(
        solidHeight: solidHeight,
        feather: feather,
        fromTop: fromTop,
        backdrop: _BackdropPainter(
          top: s.backdropTop,
          bottom: s.backdropBottom,
          glowPrimary: glow ? s.glowPrimary : null,
          glowSecondary: glow ? s.glowSecondary : null,
          area: area,
          origin: origin,
        ),
      ),
    );
    final useProgressiveBlur = progressiveBlur && AppMotion.progressiveBlur(context);
    final Widget content = !useProgressiveBlur
        ? band
        : Stack(
            fit: StackFit.expand,
            children: [
              _ProgressiveVeilBlur(
                solidHeight: solidHeight,
                feather: feather,
                fromTop: fromTop,
                maxSigma: blurSigma,
              ),
              band,
            ],
          );
    return IgnorePointer(child: RepaintBoundary(child: content));
  }
}

class _ProgressiveVeilBlur extends StatelessWidget {
  const _ProgressiveVeilBlur({
    required this.solidHeight,
    required this.feather,
    required this.fromTop,
    required this.maxSigma,
  });

  final ValueListenable<double> solidHeight;
  final double feather;
  final bool fromTop;
  final double maxSigma;

  @override
  Widget build(BuildContext context) {
    if (feather <= 0) return const SizedBox.shrink();
    final maxBlurHeight = feather + 6.0;
    return CustomSingleChildLayout(
      delegate: _ProgressiveVeilBlurDelegate(
        solidHeight: solidHeight,
        feather: feather,
        fromTop: fromTop,
      ),
      child: ProgressiveBlur(
        direction: fromTop ? AxisDirection.up : AxisDirection.down,
        height: maxBlurHeight,
        maxSigma: maxSigma,
      ),
    );
  }
}

class _ProgressiveVeilBlurDelegate extends SingleChildLayoutDelegate {
  _ProgressiveVeilBlurDelegate({
    required this.solidHeight,
    required this.feather,
    required this.fromTop,
  }) : super(relayout: solidHeight);

  final ValueListenable<double> solidHeight;
  final double feather;
  final bool fromTop;

  double get _overlap => math.min(math.max(0.0, solidHeight.value), 6.0);

  double get _blurHeight => solidHeight.value + feather <= 0 ? 0.0 : feather + _overlap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth, height: _blurHeight);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final offset = math.max(0.0, solidHeight.value - _overlap);
    return Offset(0, fromTop ? offset : math.max(0.0, size.height - offset - childSize.height));
  }

  @override
  bool shouldRelayout(_ProgressiveVeilBlurDelegate oldDelegate) =>
      oldDelegate.solidHeight != solidHeight ||
      oldDelegate.feather != feather ||
      oldDelegate.fromTop != fromTop;
}

class _FixedHeight implements ValueListenable<double> {
  const _FixedHeight(this.value);

  @override
  final double value;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

class _VeilPainter extends CustomPainter {
  _VeilPainter({
    required this.solidHeight,
    required this.feather,
    required this.backdrop,
    this.fromTop = false,
  }) : super(repaint: solidHeight);

  final ValueListenable<double> solidHeight;
  final double feather;
  final _BackdropPainter backdrop;
  final bool fromTop;

  @override
  void paint(Canvas canvas, Size size) {
    final band = (solidHeight.value + feather).clamp(0.0, size.height);
    if (band <= 0) return;
    final rect = fromTop
        ? Rect.fromLTWH(0, 0, size.width, band)
        : Rect.fromLTWH(0, size.height - band, size.width, band);
    final fade = (feather / band).clamp(0.0, 1.0);
    final samples = feather > 16 ? 16 : 8;
    final stops = <double>[];
    final colors = <Color>[];
    if (fromTop) {
      stops.add(0);
      colors.add(Colors.black);
    }
    for (var i = 0; i <= samples; i++) {
      final t = i / samples;
      stops.add(fromTop ? 1 - fade + fade * t : fade * t);
      final alpha = Curves.easeInOutCubic.transform(t);
      colors.add(Colors.black.withValues(alpha: fromTop ? 1 - alpha : alpha));
    }
    if (!fromTop) {
      stops.add(1);
      colors.add(Colors.black);
    }

    canvas.saveLayer(rect, Paint());
    if (feather <= 0) canvas.clipRect(rect);
    backdrop.paint(canvas, size);
    canvas.drawPaint(
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: stops,
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_VeilPainter old) =>
      old.solidHeight != solidHeight ||
      old.feather != feather ||
      old.fromTop != fromTop ||
      backdrop.shouldRepaint(old.backdrop);
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.top,
    required this.bottom,
    this.glowPrimary,
    this.glowSecondary,
    this.area,
    this.origin = Offset.zero,
  });

  final Color top;
  final Color bottom;
  final Color? glowPrimary;
  final Color? glowSecondary;
  final Size? area;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size canvasSize) {
    final size = area ?? canvasSize;
    if (area != null) {
      canvas.save();
      canvas.clipRect(Offset.zero & canvasSize);
      canvas.translate(-origin.dx, -origin.dy);
    }
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );
    final longest = size.longestSide;
    if (glowPrimary case final color?) {
      _glow(canvas, Offset(size.width * 0.92, 0), longest * 0.62, color);
    }
    if (glowSecondary case final color?) {
      _glow(canvas, Offset(0, size.height), longest * 0.55, color);
    }
    if (area != null) canvas.restore();
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
          stops: const [0, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.top != top ||
      old.bottom != bottom ||
      old.glowPrimary != glowPrimary ||
      old.glowSecondary != glowSecondary ||
      old.area != area ||
      old.origin != origin;
}
