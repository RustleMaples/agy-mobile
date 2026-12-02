import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';

/// Custom-painted Borosilicate optical test tube inspired by Obsidian Prism's
/// 512K Context Vial (`vial-core.js`). Uses zero idle AnimationControllers.
class BorosilicateVial extends StatelessWidget {
  final double ratio;
  final double width;
  final double height;
  final bool showTicks;

  const BorosilicateVial({
    super.key,
    required this.ratio,
    this.width = 14,
    this.height = 22,
    this.showTicks = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final target = ratio.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: target),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, animatedRatio, __) => CustomPaint(
        size: Size(width, height),
        painter: _BorosilicateVialPainter(
          ratio: animatedRatio,
          palette: p,
          showTicks: showTicks,
        ),
      ),
    );
  }
}

class _BorosilicateVialPainter extends CustomPainter {
  final double ratio;
  final PrismPalette palette;
  final bool showTicks;

  const _BorosilicateVialPainter({
    required this.ratio,
    required this.palette,
    required this.showTicks,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final isDark = palette.brightness == Brightness.dark;

    final bodyLeft = w * 0.14;
    final bodyRight = w * 0.86;
    final bodyWidth = bodyRight - bodyLeft;
    final topY = h * 0.08;
    final bottomRadius = Radius.circular(bodyWidth * 0.48);

    final outerRect = Rect.fromLTRB(bodyLeft, topY, bodyRight, h - 1);
    final glassRRect = RRect.fromRectAndCorners(
      outerRect,
      topLeft: Radius.circular(bodyWidth * 0.12),
      topRight: Radius.circular(bodyWidth * 0.12),
      bottomLeft: bottomRadius,
      bottomRight: bottomRadius,
    );

    // Subtle glass well interior.
    final glassFillPaint = Paint()
      ..color = isDark
          ? Colors.white.withAlpha(10)
          : const Color(0xFF0F172A).withAlpha(12);
    canvas.drawRRect(glassRRect, glassFillPaint);

    // Determine liquid color ramp from healthy sapphire/cobalt -> amber -> red.
    final Color liquidTop;
    final Color liquidBottom;
    if (ratio >= 0.85) {
      liquidTop = palette.danger;
      liquidBottom = Color.lerp(palette.danger, Colors.black, 0.25)!;
    } else if (ratio >= 0.62) {
      liquidTop = palette.warning;
      liquidBottom = palette.accent;
    } else {
      liquidTop = palette.accent;
      liquidBottom = palette.accentSecondary;
    }

    // Clip liquid strictly inside inner chamber.
    final innerRRect = glassRRect.deflate(1.2);
    canvas.save();
    canvas.clipRRect(innerRRect);

    final effectiveRatio = ratio <= 0.01 ? 0.04 : ratio;
    final liquidHeight = (innerRRect.height) * effectiveRatio;
    final liquidTopY = innerRRect.bottom - liquidHeight;
    final liquidRect = Rect.fromLTRB(
      innerRRect.left,
      liquidTopY,
      innerRRect.right,
      innerRRect.bottom + 1,
    );

    final liquidPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          liquidTop.withAlpha(isDark ? 215 : 205),
          liquidBottom.withAlpha(isDark ? 235 : 225),
        ],
      ).createShader(liquidRect);
    canvas.drawRect(liquidRect, liquidPaint);

    // Bright optical meniscus highlight line on top of liquid surface.
    if (effectiveRatio > 0.03) {
      final meniscusPaint = Paint()
        ..color = Colors.white.withAlpha(isDark ? 160 : 200)
        ..strokeWidth = math.max(1.0, h * 0.028);
      canvas.drawLine(
        Offset(innerRRect.left + 1, liquidTopY),
        Offset(innerRRect.right - 1, liquidTopY),
        meniscusPaint,
      );
    }
    canvas.restore();

    // Left glass vertical specular streak.
    final specPaint = Paint()
      ..color = Colors.white.withAlpha(isDark ? 48 : 185)
      ..strokeWidth = math.max(1.0, w * 0.06)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(innerRRect.left + bodyWidth * 0.16, topY + h * 0.08),
      Offset(innerRRect.left + bodyWidth * 0.16, h * 0.78),
      specPaint,
    );

    // Borosilicate graduation ticks (for large vial showcase).
    if (showTicks) {
      final tickPaint = Paint()
        ..color = palette.textMuted.withAlpha(110)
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

    // Etched borosilicate outer wall border & flared lip.
    final borderPaint = Paint()
      ..color = isDark
          ? Colors.white.withAlpha(62)
          : const Color(0xFF0F172A).withAlpha(64)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawRRect(glassRRect, borderPaint);

    final lipPaint = Paint()
      ..color = isDark
          ? Colors.white.withAlpha(90)
          : const Color(0xFF0F172A).withAlpha(88)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(bodyLeft - w * 0.08, topY),
      Offset(bodyRight + w * 0.08, topY),
      lipPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BorosilicateVialPainter oldDelegate) =>
      oldDelegate.ratio != ratio ||
      oldDelegate.palette != palette ||
      oldDelegate.showTicks != showTicks;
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
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.borderEtched),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BorosilicateVial(ratio: r, width: 12, height: 18),
            const SizedBox(width: 6),
            Text(
              pctText,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: hasUsage ? p.textPrimary : p.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showContextQuotaPopover({
  required BuildContext context,
  required ValueListenable<int> revision,
  required int? Function() getUsedTokens,
  required int? Function() getMaxTokens,
  required String Function() getTierName,
  required List<QuotaItem> Function() getQuotaItems,
  required bool Function() isQuotaLoading,
  required String? Function() getQuotaError,
  required VoidCallback onRefreshQuota,
  required VoidCallback onCompact,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ListenableBuilder(
      listenable: revision,
      builder: (ctx, _) {
        final p = PrismPalette.of(ctx);
        final usedTokens = getUsedTokens();
        final maxTokens = getMaxTokens();
        final tierName = getTierName();
        final quotaItems = getQuotaItems();
        final quotaLoading = isQuotaLoading();
        final quotaError = getQuotaError();

        final ratio = (usedTokens != null && maxTokens != null && maxTokens > 0)
            ? (usedTokens / maxTokens).clamp(0.0, 1.0)
            : 0.0;
        final fillColor = ratio >= 0.85
            ? p.danger
            : (ratio >= 0.62 ? p.warning : p.accent);

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.80,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            border: Border(top: BorderSide(color: p.border)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(Icons.science_outlined, size: 18, color: p.accent),
                      const SizedBox(width: 8),
                      Text(
                        '上下文与配额光学瓶',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (tierName.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: p.accent.withAlpha(24),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.accent.withAlpha(70)),
                          ),
                          child: Text(
                            tierName,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.borderEtched),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        BorosilicateVial(
                          ratio: ratio,
                          width: 32,
                          height: 66,
                          showTicks: true,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '上下文窗口',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    (usedTokens != null && maxTokens != null)
                                        ? '${_fmtTokens(usedTokens)} / ${_fmtTokens(maxTokens)} (${(ratio * 100).round()}%)'
                                        : '暂无用量',
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      color: p.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 7,
                                  backgroundColor: p.bg,
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(fillColor),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerRight,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    onCompact();
                                  },
                                  icon: const Icon(
                                    Icons.compress_rounded,
                                    size: 15,
                                  ),
                                  label: const Text('压缩上下文 (/compact)'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: p.accent,
                                    side: BorderSide(color: p.border),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        '模型配额监控 (QUOTA)',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: p.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: quotaLoading ? null : onRefreshQuota,
                        icon: quotaLoading
                            ? SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: p.accent,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 15),
                        label: Text(quotaLoading ? '查询中…' : '刷新配额'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (quotaLoading && quotaItems.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '正在查询账户 5 小时 / 每周配额…',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (quotaError != null && quotaItems.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.danger.withAlpha(18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.danger.withAlpha(80)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '配额获取失败',
                            style: TextStyle(
                              color: p.danger,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            quotaError,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (quotaItems.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Text(
                        '点击上方「刷新配额」获取 5 小时和每周模型配额剩余情况。',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  else
                    ...quotaItems.map((q) {
                      final pct = (q.percent ?? 0.0).clamp(0.0, 1.0);
                      final Color barColor;
                      if (q.disabled) {
                        barColor = p.textMuted;
                      } else if (pct <= 0.15) {
                        barColor = p.danger;
                      } else if (pct <= 0.35) {
                        barColor = p.warning;
                      } else {
                        barColor = q.group.toLowerCase().contains('claude')
                            ? p.poolClaude
                            : p.poolGemini;
                      }
                      final windowLabel = q.window == '5h'
                          ? '5 小时窗口'
                          : (q.window == 'weekly' ? '每周限额' : q.limitName);
                      final resetText = formatQuotaResetTime(q.resetAt);

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.borderEtched),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${q.group} · $windowLabel',
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: barColor.withAlpha(24),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    q.disabled ? '已暂停' : q.remaining,
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      color: barColor,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (!q.disabled) ...[
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 5,
                                  backgroundColor: p.bg,
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(barColor),
                                ),
                              ),
                            ],
                            if (resetText.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                resetText,
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

String _fmtTokens(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
