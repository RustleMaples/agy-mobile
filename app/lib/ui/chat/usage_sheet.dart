// Adapted from DSH Go `usage_sheet.dart` onto Antigravity Subscription Quotas,
// smooth Context Window + /compact, Cache Hit Rate %, and Output Speed (tok/s).
// ZERO DeepSeek API currency/balance widgets.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core_client.dart';
import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../models/chat_models.dart';
import '../../state/agy_controller.dart';
import '../common/app_sheet.dart';
import '../common/fluid_bits.dart';
import '../common/pressable.dart';
import '../common/sheet_title_bar.dart';
import '../common/smooth_progress.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

/// `999` / `1K` / `43K` / `500K` / `1.05M` / `100M`
String formatTokens(int n) {
  String trimZeros(String text) {
    if (!text.contains('.')) return text;
    var end = text.length;
    while (text[end - 1] == '0') {
      end--;
    }
    if (text[end - 1] == '.') end--;
    return text.substring(0, end);
  }

  final sign = n < 0 ? '-' : '';
  final value = n.abs();
  if (value < 1000) {
    final digits = value.toString();
    final buf = StringBuffer(sign);
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return buf.toString();
  }
  if (value < 1000000) {
    final k = value / 1000;
    final text = trimZeros(k >= 100 ? k.toStringAsFixed(0) : k.toStringAsFixed(1));
    if (text != '1000') return '$sign${text}K';
  }
  return '$sign${trimZeros((value / 1000000).toStringAsFixed(2))}M';
}

String formatPercent(double fraction) {
  if (fraction > 0 && fraction < 0.01) return '<1%';
  return '${(fraction * 100).round()}%';
}

Color contextTone(BuildContext context, double fraction) {
  final dsh = DshColors.of(context);
  if (fraction > 0.85) return dsh.danger;
  if (fraction >= 0.6) return dsh.warning;
  return Theme.of(context).colorScheme.primary;
}

/// Composer context ring (accent <60%, warning 60–85%, danger >85%).
class ContextRing extends StatelessWidget {
  const ContextRing({super.key, required this.fraction, this.onTap});

  final double fraction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final tone = contextTone(context, fraction);
    final labelColor = fraction >= 0.6 ? tone : DshColors.of(context).textTertiary;
    final duration = AppMotion.of(context, AppMotion.standard);
    return Semantics(
      button: onTap != null,
      label: l10n.activityUsageContextSemantics(formatPercent(fraction)),
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        enabled: onTap != null,
        behavior: HitTestBehavior.translucent,
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          child: SizedBox(
            height: 36,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: fraction.clamp(0.0, 1.0)),
                duration: duration,
                curve: AppMotion.std,
                builder: (context, value, _) => TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: tone),
                  duration: duration,
                  curve: AppMotion.std,
                  builder: (context, animatedTone, _) {
                    final fill = animatedTone ?? tone;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CustomPaint(
                          size: const Size.square(15),
                          painter: _RingPainter(
                            fraction: value,
                            track: colors.onSurface.withValues(alpha: 0.12),
                            fill: fill,
                          ),
                        ),
                        const SizedBox(width: 5),
                        RollingCount(
                          formatPercent(fraction),
                          style: AppType.monoLabel(
                            color: fraction >= 0.6 ? fill : labelColor,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.fraction, required this.track, required this.fill});

  final double fraction;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 2.2;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    final sweep = math.max(fraction.clamp(0.0, 1.0), 0.02) * math.pi * 2;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, paint..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.track != track || old.fill != fill;
}

Future<void> showUsageSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    isScrollControlled: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader('用量、遥测与订阅配额'),
          const Flexible(child: UsageBody(scrollable: true, insideSheet: true)),
        ],
      ),
    ),
  );
}

/// Reusable Antigravity Usage & Telemetry body (inside bottom sheet or detail panel).
class UsageBody extends StatelessWidget {
  const UsageBody({
    super.key,
    this.scrollable = true,
    this.insideSheet = false,
  });

  final bool scrollable;
  final bool insideSheet;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final surfaces = DshSurfaces.of(context);

    final frac = ctrl.contextFraction ?? 0.0;
    final ctxColor = contextTone(context, frac);
    final used = ctrl.usageUsed ?? 0;
    final size = ctrl.usageSize ?? 0;

    final liveSpeed = ctrl.isStreaming ? ctrl.currentLiveTokPerSec() : null;
    final finalSpeed = ctrl.lastOutputTokPerSec;
    final shownSpeed = (liveSpeed != null && liveSpeed > 0) ? liveSpeed : finalSpeed;
    final hitRate = ctrl.lastCacheHitRate;
    final quotaItems = ctrl.quota;
    final tier = ctrl.meta.tierName.isNotEmpty ? ctrl.meta.tierName : 'Antigravity 订阅计划';

    final content = Padding(
      padding: EdgeInsets.fromLTRB(16, insideSheet ? 4 : 12, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Context Window Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: ShapeDecoration(
              color: surfaces.card.fill,
              shape: Squircle.border(
                AppShape.md,
                side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.35), width: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('上下文窗口', style: theme.textTheme.labelLarge),
                    const Spacer(),
                    Text(
                      size > 0 ? '${formatTokens(used)} / ${formatTokens(size)}' : '等待会话同步',
                      style: AppType.tabular(theme.textTheme.labelMedium!.copyWith(color: colors.onSurfaceVariant)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SmoothProgressBar(
                  value: frac,
                  height: 5,
                  color: ctxColor,
                  backgroundColor: colors.onSurface.withValues(alpha: 0.10),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      '已占用 ${formatPercent(frac)}',
                      style: AppType.tabular(theme.textTheme.bodySmall!.copyWith(color: dsh.textTertiary)),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: ctrl.isStreaming
                          ? null
                          : () {
                              Feel.tap();
                              if (insideSheet) Navigator.pop(context);
                              ctrl.sendPrompt('/compact');
                            },
                      icon: const Icon(AppIcons.compact, size: 16),
                      label: const Text('/compact 压缩'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Cache Hit Rate % & Output Speed (tok/s) 2-column Telemetry Cards
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: '缓存命中率',
                  value: hitRate != null ? '${(hitRate * 100).clamp(0.0, 100.0).toStringAsFixed(1)}%' : '--',
                  sub: (ctrl.lastCacheReadTokens != null && ctrl.lastInputTokens != null)
                      ? '命中 ${formatTokens(ctrl.lastCacheReadTokens!)} / 输入 ${formatTokens(ctrl.lastInputTokens!)}'
                      : '暂无命中数据',
                  accentColor: (hitRate != null && hitRate >= 0.7) ? dsh.success : colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  label: liveSpeed != null ? '实时输出速度' : '本轮输出速度',
                  value: (shownSpeed != null && shownSpeed > 0) ? '${shownSpeed.toStringAsFixed(1)} tok/s' : '--',
                  sub: ctrl.lastOutputTokens != null
                      ? '累计输出 ${formatTokens(ctrl.lastOutputTokens!)} tok'
                      : '等待流式输出',
                  accentColor: colors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3. Antigravity Subscription Quota Section
          Row(
            children: [
              Expanded(
                child: Text('Antigravity 订阅配额 · $tier', style: AppType.eyebrow(color: dsh.textTertiary)),
              ),
              IconButton(
                icon: Icon(AppIcons.refresh, size: 18, color: dsh.textTertiary),
                tooltip: '刷新订阅配额',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  Feel.tick();
                  ctrl.refreshQuota();
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (ctrl.quotaError != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: ShapeDecoration(
                color: surfaces.card.fill,
                shape: Squircle.border(AppShape.md),
              ),
              child: Text(
                ctrl.quotaError!,
                style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
              ),
            )
          else if (quotaItems.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: ShapeDecoration(
                color: surfaces.card.fill,
                shape: Squircle.border(AppShape.md),
              ),
              child: Text(
                '暂无配额明细（登录后点击右上角刷新按钮同步 Antigravity 订阅配额）',
                style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: ShapeDecoration(
                color: surfaces.card.fill,
                shape: Squircle.border(
                  AppShape.md,
                  side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.35), width: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < quotaItems.length; i++) ...[
                    if (i > 0) Divider(height: 18, thickness: 0.5, color: colors.outlineVariant.withValues(alpha: 0.35)),
                    _QuotaRow(item: quotaItems[i]),
                  ],
                ],
              ),
            ),
        ],
      ),
    );

    if (!scrollable) return content;
    return SingleChildScrollView(child: content);
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.accentColor,
  });

  final String label;
  final String value;
  final String sub;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final surfaces = DshSurfaces.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: ShapeDecoration(
        color: surfaces.card.fill,
        shape: Squircle.border(
          AppShape.md,
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.35), width: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelSmall?.copyWith(color: dsh.textTertiary)),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppType.tabular(
              theme.textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.w700,
                color: accentColor,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5, color: dsh.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _QuotaRow extends StatelessWidget {
  const _QuotaRow({required this.item});

  final QuotaItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final parsedRemaining = RegExp(r'(\d+(?:\.\d+)?)\s*%').firstMatch(item.remaining);
    final rawPct = item.percent;
    final pct = (parsedRemaining != null
            ? (double.tryParse(parsedRemaining.group(1)!) ?? 0.0)
            : rawPct != null
                ? (rawPct <= 1.0 ? rawPct * 100.0 : rawPct)
                : 0.0)
        .clamp(0.0, 100.0);
    final frac = (pct / 100.0).clamp(0.0, 1.0);
    final barColor = item.disabled
        ? dsh.textDisabled
        : pct <= 15
            ? dsh.warning
            : colors.primary;
    final reset = item.resetAt.isNotEmpty ? formatQuotaResetTime(item.resetAt) : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.limitName.isNotEmpty ? item.limitName : item.group,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
            Text(
              item.remaining.isNotEmpty ? item.remaining : '${pct.round()}%',
              style: AppType.tabular(
                theme.textTheme.labelMedium!.copyWith(
                  color: barColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SmoothProgressBar(
          value: frac,
          height: 4,
          color: barColor,
          backgroundColor: colors.onSurface.withValues(alpha: 0.10),
        ),
        if (item.window.isNotEmpty || reset.isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              if (item.window.isNotEmpty)
                Text(
                  item.window,
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5, color: dsh.textTertiary),
                ),
              const Spacer(),
              if (reset.isNotEmpty)
                Text(
                  '重置: $reset',
                  style: AppType.tabular(
                    theme.textTheme.labelSmall!.copyWith(fontSize: 10.5, color: dsh.textTertiary),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
