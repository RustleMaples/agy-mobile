import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

/// Composer bottom-right circular progress ring + percentage (`◯ 47%`)
/// matching `social-preview.png` & `companions.webp`.
class ContextRingButton extends StatelessWidget {
  final int? usedTokens;
  final int? maxTokens;
  final VoidCallback onTap;

  const ContextRingButton({
    super.key,
    required this.usedTokens,
    required this.maxTokens,
    required this.onTap,
  });

  double get _ratio {
    if (usedTokens == null || maxTokens == null || maxTokens! <= 0) return 0.0;
    return (usedTokens! / maxTokens!).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final r = _ratio;
    final hasUsage = usedTokens != null && maxTokens != null && maxTokens! > 0;
    final ringColor = r >= 0.85
        ? p.danger
        : (r >= 0.62 ? p.warning : const Color(0xFF38BDF8));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: hasUsage ? r : 0.0),
              duration: const Duration(milliseconds: 420),
              curve: PrismMotion.glide,
              builder: (_, val, __) => CustomPaint(
                size: const Size.square(15),
                painter: _ContextRingPainter(
                  ratio: val,
                  trackColor: p.border,
                  activeColor: hasUsage ? ringColor : p.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              hasUsage ? '${(r * 100).round()}%' : '--',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: hasUsage ? p.textSecondary : p.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContextRingPainter extends CustomPainter {
  final double ratio;
  final Color trackColor;
  final Color activeColor;

  const _ContextRingPainter({
    required this.ratio,
    required this.trackColor,
    required this.activeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 1.5;
    const stroke = 2.0;

    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    if (ratio > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: radius),
        -math.pi / 2,
        2 * math.pi * ratio.clamp(0.02, 1.0),
        false,
        Paint()
          ..color = activeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ContextRingPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.activeColor != activeColor;
}

/// Custom-painted Deep-Space Ionization Borosilicate Test Tube (`optics.webp` & `vial-core.js`).
class BorosilicateVial extends StatefulWidget {
  final double ratio;
  final double width;
  final double height;
  final bool showTicks;
  final bool animate;

  const BorosilicateVial({
    super.key,
    required this.ratio,
    this.width = 14,
    this.height = 22,
    this.showTicks = false,
    this.animate = false,
  });

  @override
  State<BorosilicateVial> createState() => _BorosilicateVialState();
}

class _BorosilicateVialState extends State<BorosilicateVial>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..repeat();
    }
  }

  @override
  void didUpdateWidget(covariant BorosilicateVial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && _ctrl == null) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3600),
      )..repeat();
    } else if (!widget.animate && _ctrl != null) {
      _ctrl!.dispose();
      _ctrl = null;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final target = widget.ratio.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: target),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, animatedRatio, __) {
        if (_ctrl != null && widget.animate) {
          return AnimatedBuilder(
            animation: _ctrl!,
            builder: (_, __) => CustomPaint(
              size: Size(widget.width, widget.height),
              painter: _BorosilicateVialPainter(
                ratio: animatedRatio,
                palette: p,
                showTicks: widget.showTicks,
                animate: true,
                phase: _ctrl!.value,
              ),
            ),
          );
        }
        return CustomPaint(
          size: Size(widget.width, widget.height),
          painter: _BorosilicateVialPainter(
            ratio: animatedRatio,
            palette: p,
            showTicks: widget.showTicks,
          ),
        );
      },
    );
  }
}

class _BorosilicateVialPainter extends CustomPainter {
  final double ratio;
  final PrismPalette palette;
  final bool showTicks;
  final bool animate;
  final double phase;

  const _BorosilicateVialPainter({
    required this.ratio,
    required this.palette,
    required this.showTicks,
    this.animate = false,
    this.phase = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final isDark = palette.brightness == Brightness.dark;

    final bodyLeft = w * 0.14;
    final bodyRight = w * 0.86;
    final bodyWidth = bodyRight - bodyLeft;
    final topY = h * 0.07;
    final bottomRadius = Radius.circular(bodyWidth * 0.48);

    final outerRect = Rect.fromLTRB(bodyLeft, topY, bodyRight, h - 1);
    final glassRRect = RRect.fromRectAndCorners(
      outerRect,
      topLeft: Radius.circular(bodyWidth * 0.14),
      topRight: Radius.circular(bodyWidth * 0.14),
      bottomLeft: bottomRadius,
      bottomRight: bottomRadius,
    );

    // Sunken glass well interior
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..color = isDark
            ? const Color(0xFF0A0D18)
            : const Color(0xFF0F172A).withAlpha(14),
    );

    // Ionized liquid spectrum colors (deep-space sapphire -> amber -> coral)
    final Color liquidTop;
    final Color liquidMid;
    final Color liquidBottom;
    if (ratio >= 0.85) {
      liquidTop = palette.danger;
      liquidMid = Color.lerp(palette.danger, const Color(0xFFEA5A60), 0.5)!;
      liquidBottom = const Color(0xFF7F1D1D);
    } else if (ratio >= 0.62) {
      liquidTop = palette.warning;
      liquidMid = const Color(0xFF4C8DF6);
      liquidBottom = const Color(0xFF1D4ED8);
    } else {
      liquidTop = isDark ? const Color(0xFF56CCF2) : const Color(0xFF38BDF8);
      liquidMid = isDark ? const Color(0xFF2F80ED) : const Color(0xFF2563EB);
      liquidBottom = isDark ? const Color(0xFF102A6B) : const Color(0xFF1E40AF);
    }

    final innerRRect = glassRRect.deflate(1.3);
    canvas.save();
    canvas.clipRRect(innerRRect);

    final effectiveRatio = ratio <= 0.01 ? 0.05 : ratio;
    final liquidHeight = innerRRect.height * effectiveRatio;
    final liquidTopY = innerRRect.bottom - liquidHeight;
    final liquidRect = Rect.fromLTRB(
      innerRRect.left,
      liquidTopY - 2,
      innerRRect.right,
      innerRRect.bottom + 1,
    );

    final liquidPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          liquidTop.withAlpha(isDark ? 235 : 210),
          liquidMid.withAlpha(isDark ? 235 : 220),
          liquidBottom.withAlpha(245),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(liquidRect);

    if (animate && effectiveRatio > 0.04) {
      final theta = phase * 2 * math.pi;
      const steps = 12;
      final wavePath = Path();
      final crestPath = Path();
      for (var s = 0; s <= steps; s++) {
        final t = s / steps;
        final wx = innerRRect.left + innerRRect.width * t;
        final wy = liquidTopY + math.sin(t * 2.2 * math.pi + theta) * 1.6;
        if (s == 0) {
          wavePath.moveTo(wx, wy);
          crestPath.moveTo(wx, wy);
        } else {
          wavePath.lineTo(wx, wy);
          crestPath.lineTo(wx, wy);
        }
      }
      wavePath
        ..lineTo(innerRRect.right, innerRRect.bottom + 1)
        ..lineTo(innerRRect.left, innerRRect.bottom + 1)
        ..close();
      canvas.drawPath(wavePath, liquidPaint);

      canvas.drawPath(
        crestPath,
        Paint()
          ..color = (isDark ? const Color(0xFFB6EEFF) : Colors.white)
              .withAlpha(225)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, h * 0.024)
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawRect(
        Rect.fromLTRB(
          innerRRect.left,
          liquidTopY,
          innerRRect.right,
          innerRRect.bottom + 1,
        ),
        liquidPaint,
      );
      if (effectiveRatio > 0.03) {
        canvas.drawLine(
          Offset(innerRRect.left + 1, liquidTopY),
          Offset(innerRRect.right - 1, liquidTopY),
          Paint()
            ..color = (isDark ? const Color(0xFFB6EEFF) : Colors.white)
                .withAlpha(220)
            ..strokeWidth = math.max(1.2, h * 0.024),
        );
      }
    }

    // Ionized micro-bubbles suspended in the liquid chamber (rising smoothly when animate == true)
    if (showTicks && liquidHeight > 16) {
      const pts = [
        (0.28, 0.22, 1.1, 1.0),
        (0.68, 0.35, 0.9, 1.3),
        (0.45, 0.54, 1.3, 0.8),
        (0.25, 0.72, 1.0, 1.1),
        (0.72, 0.80, 1.1, 1.5),
        (0.55, 0.16, 0.8, 1.2),
      ];
      final sparklePaint = Paint();
      for (final pt in pts) {
        final rawY = animate ? ((pt.$2 - phase * pt.$4) % 1.0) : pt.$2;
        final normY = rawY < 0 ? rawY + 1.0 : rawY;
        final driftX = animate
            ? math.sin((normY * 2 + phase) * 2 * math.pi) * 0.04
            : 0.0;
        final px = innerRRect.left +
            innerRRect.width * (pt.$1 + driftX).clamp(0.14, 0.86);
        final py = liquidTopY + liquidHeight * normY;
        final fadeTop = normY < 0.12 ? (normY / 0.12) : 1.0;
        if (py > liquidTopY + 3 && py < innerRRect.bottom - 3) {
          sparklePaint.color =
              Colors.white.withAlpha((145 * fadeTop).round().clamp(0, 255));
          canvas.drawCircle(Offset(px, py), pt.$3, sparklePaint);
        }
      }
    }
    canvas.restore();

    // Left glass vertical specular streak
    canvas.drawLine(
      Offset(innerRRect.left + bodyWidth * 0.17, topY + h * 0.08),
      Offset(innerRRect.left + bodyWidth * 0.17, h * 0.82),
      Paint()
        ..color = Colors.white.withAlpha(isDark ? 55 : 190)
        ..strokeWidth = math.max(1.0, w * 0.055)
        ..strokeCap = StrokeCap.round,
    );

    // Borosilicate graduation ticks
    if (showTicks) {
      final tickPaint = Paint()
        ..color = palette.textMuted.withAlpha(130)
        ..strokeWidth = 1.0;
      for (final frac in const [0.25, 0.50, 0.75]) {
        final ty = innerRRect.bottom - innerRRect.height * frac;
        final tickLen = frac == 0.50 ? bodyWidth * 0.34 : bodyWidth * 0.22;
        canvas.drawLine(
          Offset(innerRRect.right - tickLen, ty),
          Offset(innerRRect.right - 1, ty),
          tickPaint,
        );
      }
    }

    // Etched borosilicate wall & top flared lip
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(65)
            : const Color(0xFF0F172A).withAlpha(68)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    canvas.drawLine(
      Offset(bodyLeft - w * 0.08, topY),
      Offset(bodyRight + w * 0.08, topY),
      Paint()
        ..color = isDark
            ? Colors.white.withAlpha(105)
            : const Color(0xFF0F172A).withAlpha(95)
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _BorosilicateVialPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.palette != palette ||
      oldDelegate.showTicks != showTicks ||
      oldDelegate.animate != animate ||
      oldDelegate.phase != phase;
}

class ContextVialButton extends StatelessWidget {
  final int? usedTokens;
  final int? maxTokens;
  final VoidCallback onTap;

  const ContextVialButton({
    super.key,
    required this.usedTokens,
    required this.maxTokens,
    required this.onTap,
  });

  double get _ratio {
    if (usedTokens == null || maxTokens == null || maxTokens! <= 0) return 0.0;
    return (usedTokens! / maxTokens!).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final r = _ratio;
    final hasUsage = usedTokens != null && maxTokens != null && maxTokens! > 0;
    final pctText = hasUsage ? '${(r * 100).round()}%' : '--';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.borderEtched),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BorosilicateVial(ratio: r, width: 11, height: 17),
            const SizedBox(width: 5),
            Text(
              pctText,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: hasUsage ? p.textPrimary : p.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two-Column 512K Deep-Space Ionization Borosilicate Vial Popover (`optics.webp`).
Future<void> showContextQuotaPopover({
  required BuildContext context,
  required ValueListenable<int> revision,
  required int? Function() getUsedTokens,
  required int? Function() getMaxTokens,
  required String Function() getTierName,
  required String Function() getModelName,
  required String Function() getModelId,
  required String Function() getWorkspace,
  required bool Function() isStreaming,
  required List<QuotaItem> Function() getQuotaItems,
  required bool Function() isQuotaLoading,
  required String? Function() getQuotaError,
  required VoidCallback onRefreshQuota,
  required VoidCallback onCompact,
  double? Function()? getCacheHitRate,
  int? Function()? getCacheReadTokens,
  int? Function()? getInputTokens,
  int? Function()? getOutputTokens,
  double? Function()? getOutputTokPerSec,
  double? Function()? getLiveTokPerSec,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: PrismMotion.sheetStyle(context),
    builder: (ctx) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 700,
          maxHeight: MediaQuery.of(ctx).size.height * 0.84,
        ),
        child: ListenableBuilder(
          listenable: revision,
          builder: (ctx, _) {
            final p = PrismPalette.of(ctx);
            final width = MediaQuery.of(ctx).size.width;
            final twoCol = width >= 480;

            final usedTokens = getUsedTokens();
            final maxTokens = getMaxTokens();
            final tierName = getTierName();
            final modelName = getModelName();
            final modelId = getModelId();
            final workspace = getWorkspace();
            final streaming = isStreaming();
            final quotaItems = getQuotaItems();
            final quotaLoading = isQuotaLoading();
            final quotaError = getQuotaError();
            final cacheHitRate = getCacheHitRate?.call();
            final cacheReadTokens = getCacheReadTokens?.call();
            final inputTokens = getInputTokens?.call();
            final outputTokens = getOutputTokens?.call();
            final outputSpeed = getOutputTokPerSec?.call();
            final liveSpeed = getLiveTokPerSec?.call();

            final ratio =
                (usedTokens != null && maxTokens != null && maxTokens > 0)
                    ? (usedTokens / maxTokens).clamp(0.0, 1.0)
                    : 0.0;
            final hasUsage =
                usedTokens != null && maxTokens != null && maxTokens > 0;
            final effectiveCap = (maxTokens != null && maxTokens > 0)
                ? maxTokens
                : 524288;

            final leftVialPane = Container(
              width: twoCol ? 118 : double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              decoration: BoxDecoration(
                border: twoCol
                    ? Border(right: BorderSide(color: p.borderEtched))
                    : Border(bottom: BorderSide(color: p.borderEtched)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _fmtCap(effectiveCap),
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: p.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                      Text(
                        hasUsage
                            ? '${(ratio * 100).toStringAsFixed(1)}%'
                            : '0.0%',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: p.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BorosilicateVial(
                        ratio: ratio,
                        width: 40,
                        height: 136,
                        showTicks: true,
                        animate: true,
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        height: 120,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '- ${_fmtTokens((effectiveCap * 0.75).round())}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                color: p.placeholder,
                                fontSize: 9.5,
                              ),
                            ),
                            Text(
                              '- ${_fmtTokens((effectiveCap * 0.50).round())}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                color: p.placeholder,
                                fontSize: 9.5,
                              ),
                            ),
                            Text(
                              '- ${_fmtTokens((effectiveCap * 0.25).round())}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                color: p.placeholder,
                                fontSize: 9.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    streaming ? 'STREAMING' : 'IDLE',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: streaming ? p.accent : p.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            );

            final rightTelemetryPane = Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Model Telemetry card (matches optics.webp right top)
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: p.borderEtched),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '当前模型与工作区',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.success.withAlpha(24),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: p.success.withAlpha(90),
                                ),
                              ),
                              child: Text(
                                tierName.isNotEmpty ? tierName : 'VERIFIED',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.success,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          modelId.isNotEmpty
                              ? '$modelName · $modelId'
                              : modelName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '工作区 $workspace',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.textMuted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Deep-Space Ionization Spectrum Row + /compact
                  Row(
                    children: [
                      Text(
                        '深海电离光谱',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hasUsage
                              ? '${_fmtTokens(usedTokens)} / ${_fmtTokens(maxTokens)}'
                              : '等待会话首轮回报',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: p.borderEtched),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '缓存命中率',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                cacheHitRate != null
                                    ? '${(cacheHitRate * 100).toStringAsFixed(1)}%'
                                    : '--',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: cacheHitRate == null
                                      ? p.textMuted
                                      : (cacheHitRate >= 0.75
                                          ? p.success
                                          : (cacheHitRate >= 0.40
                                              ? p.warning
                                              : p.danger)),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (cacheReadTokens != null || inputTokens != null)
                                    ? '命中 ${_fmtTokens(cacheReadTokens ?? 0)} · 新增 ${_fmtTokens(inputTokens ?? 0)}'
                                    : '等待本轮回报',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.textMuted,
                                  fontSize: 9.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: p.borderEtched),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '输出速度',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                (streaming &&
                                        liveSpeed != null &&
                                        liveSpeed > 0)
                                    ? '~${_fmtSpeed(liveSpeed)} tok/s'
                                    : (outputSpeed != null && outputSpeed > 0)
                                        ? '${_fmtSpeed(outputSpeed)} tok/s'
                                        : '--',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: (streaming && liveSpeed != null)
                                      ? p.accent
                                      : (outputSpeed != null
                                          ? p.textPrimary
                                          : p.textMuted),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (outputTokens != null && outputTokens > 0)
                                    ? '本轮输出 ${_fmtTokens(outputTokens)} tok'
                                    : (streaming ? '流式实时估算' : '等待本轮回报'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.textMuted,
                                  fontSize: 9.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Dual-Window Quota Pools Header
                  Row(
                    children: [
                      Text(
                        '5h 与每周模型配额池',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: quotaLoading ? null : onRefreshQuota,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (quotaLoading)
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: p.accent,
                                  ),
                                )
                              else
                                Icon(
                                  Icons.refresh_rounded,
                                  size: 14,
                                  color: p.accent,
                                ),
                              const SizedBox(width: 4),
                              Text(
                                quotaLoading ? '查询中…' : '刷新',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (quotaLoading && quotaItems.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Text(
                            '正在获取账户配额…',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (quotaError != null && quotaItems.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.danger.withAlpha(18),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.danger.withAlpha(80)),
                      ),
                      child: Text(
                        '配额获取失败: $quotaError',
                        style: TextStyle(color: p.danger, fontSize: 11.5),
                      ),
                    )
                  else if (quotaItems.isEmpty)
                    Text(
                      '点击右上角「刷新」以拉取实时配额数据。',
                      style: TextStyle(color: p.textMuted, fontSize: 12),
                    )
                  else
                    ...quotaItems.map((q) {
                      final pct = (q.percent ?? 0.0).clamp(0.0, 1.0);
                      final isClaude =
                          q.group.toLowerCase().contains('claude');
                      final barColor = q.disabled
                          ? p.textMuted
                          : (pct <= 0.15
                              ? p.danger
                              : (pct <= 0.35
                                  ? p.warning
                                  : (isClaude
                                      ? p.poolClaude
                                      : p.poolGemini)));
                      final windowLabel = q.window == '5h'
                          ? '5h'
                          : (q.window == 'weekly' ? '每周' : q.limitName);
                      final resetText = formatQuotaResetTime(q.resetAt);

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  isClaude ? '✳ ' : '✦ ',
                                  style:
                                      TextStyle(color: barColor, fontSize: 11),
                                ),
                                Expanded(
                                  child: Text(
                                    '${q.group} · $windowLabel',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                Text(
                                  q.disabled ? '已暂停' : q.remaining,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    color: p.textPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            SmoothProgressBar(
                              value: q.disabled ? 0.0 : pct,
                              height: 3.5,
                              color: barColor,
                              backgroundColor: p.selectionWash,
                            ),
                            if (resetText.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Text(
                                resetText,
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                ],
              ),
            );

            return Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(18)),
                border: Border(top: BorderSide(color: p.border)),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const PrismTopFilament(
                      leftFraction: 0.08,
                      widthFraction: 0.40,
                      opacity: 0.72,
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        child: twoCol
                            ? IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    leftVialPane,
                                    Expanded(child: rightTelemetryPane),
                                  ],
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  leftVialPane,
                                  rightTelemetryPane,
                                ],
                              ),
                      ),
                    ),
                    Divider(height: 1, color: p.borderEtched),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                      child: Row(
                        children: [
                          Icon(
                            Icons.compress_rounded,
                            size: 16,
                            color: p.textMuted,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '压缩当前会话上下文',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  '归档早期对话为摘要以释放 Token 空间 (/compact)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              onCompact();
                            },
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              side: BorderSide(color: p.border),
                            ),
                            child: const Text(
                              '压缩…',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

String _fmtTokens(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}

String _fmtCap(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(0)}M';
  return '${(n / 1024).round()}K';
}

String _fmtSpeed(double v) =>
    v >= 100 ? v.round().toString() : v.toStringAsFixed(1);
