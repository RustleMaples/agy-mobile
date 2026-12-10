import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

/// Composer bottom-right circular progress ring + percentage (`◯ 47%`).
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
        : (r >= 0.65 ? p.warning : p.accent);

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

/// Minimalist vertical progress indicator kept for auxiliary compatibility.
class BorosilicateVial extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final r = ratio.clamp(0.0, 1.0);
    final fillColor = r >= 0.85
        ? p.danger
        : (r >= 0.65 ? p.warning : p.accent);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.bottomCenter,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: r),
        duration: const Duration(milliseconds: 400),
        curve: PrismMotion.glide,
        builder: (_, v, __) => FractionallySizedBox(
          heightFactor: v,
          widthFactor: 1.0,
          child: ColoredBox(color: fillColor),
        ),
      ),
    );
  }
}

/// Clean Google Material 3 Usage & Telemetry bottom sheet (context window,
/// real cache hit rate, real/live output speed tok/s, and 5h/weekly quota pools).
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
          maxWidth: 540,
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
        ),
        child: ListenableBuilder(
          listenable: revision,
          builder: (ctx, _) {
            final p = PrismPalette.of(ctx);
            final isDark = p.brightness == Brightness.dark;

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

            final hasUsage =
                usedTokens != null && maxTokens != null && maxTokens > 0;
            final ratio = hasUsage
                ? (usedTokens / maxTokens).clamp(0.0, 1.0)
                : 0.0;
            final ctxColor = ratio >= 0.85
                ? p.danger
                : (ratio >= 0.65 ? p.warning : p.accent);

            return Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              decoration: BoxDecoration(
                color: isDark ? p.surface : p.bg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: p.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(isDark ? 96 : 24),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 10, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Usage & Telemetry',
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (tierName.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: p.surfaceElevated,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                              color: p.borderEtched),
                                        ),
                                        child: Text(
                                          tierName,
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            color: p.accent,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  modelId.isNotEmpty
                                      ? '$modelName · $workspace'
                                      : workspace,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: quotaLoading ? null : onRefreshQuota,
                            tooltip: '刷新配额',
                            icon: quotaLoading
                                ? SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: p.accent,
                                    ),
                                  )
                                : Icon(Icons.refresh_rounded,
                                    size: 19, color: p.accent),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: Icon(Icons.close_rounded,
                                size: 19, color: p.textMuted),
                          ),
                        ],
                      ),
                    ),

                    Divider(height: 1, color: p.borderEtched),

                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Context Window Card
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Context Window',
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        hasUsage
                                            ? '${_fmtTokens(usedTokens)} / ${_fmtTokens(maxTokens)} (${(ratio * 100).toStringAsFixed(1)}%)'
                                            : '等待本轮回报',
                                        style: TextStyle(
                                          fontFamily: 'JetBrainsMono',
                                          color: hasUsage
                                              ? p.textPrimary
                                              : p.textMuted,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  SmoothProgressBar(
                                    value: ratio,
                                    height: 5,
                                    color: hasUsage ? ctxColor : p.textMuted,
                                    backgroundColor: isDark
                                        ? p.bg
                                        : const Color(0xFFE1E6EC),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 10),

                            // 2. 2-Column Telemetry Cards (Cache Hit Rate & Output Speed tok/s)
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(11),
                                    decoration: BoxDecoration(
                                      color: p.surfaceElevated,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: p.borderEtched),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '缓存命中率',
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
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
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          (cacheReadTokens != null ||
                                                  inputTokens != null)
                                              ? '命中 ${_fmtTokens(cacheReadTokens ?? 0)} · 新增 ${_fmtTokens(inputTokens ?? 0)}'
                                              : '等待本轮回报',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            color: p.textMuted,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(11),
                                    decoration: BoxDecoration(
                                      color: p.surfaceElevated,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: p.borderEtched),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '输出速度',
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          (streaming &&
                                                  liveSpeed != null &&
                                                  liveSpeed > 0)
                                              ? '~${_fmtSpeed(liveSpeed)} tok/s'
                                              : (outputSpeed != null &&
                                                      outputSpeed > 0)
                                                  ? '${_fmtSpeed(outputSpeed)} tok/s'
                                                  : '--',
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            color: (streaming &&
                                                    liveSpeed != null)
                                                ? p.accent
                                                : (outputSpeed != null
                                                    ? p.textPrimary
                                                    : p.textMuted),
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          (outputTokens != null &&
                                                  outputTokens > 0)
                                              ? '本轮输出 ${_fmtTokens(outputTokens)} tok'
                                              : (streaming
                                                  ? '流式实时估算'
                                                  : '等待本轮回报'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'JetBrainsMono',
                                            color: p.textMuted,
                                            fontSize: 10,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            // 3. Quota Pools (5h & Weekly)
                            Text(
                              '5h 与每周模型配额',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),

                            if (quotaLoading && quotaItems.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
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
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else if (quotaError != null && quotaItems.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: p.borderEtched),
                                ),
                                child: Text(
                                  '配额获取失败: $quotaError',
                                  style: TextStyle(
                                      color: p.textSecondary, fontSize: 12),
                                ),
                              )
                            else if (quotaItems.isEmpty)
                              Text(
                                '点击右上角刷新按钮以拉取实时配额数据。',
                                style:
                                    TextStyle(color: p.textMuted, fontSize: 12),
                              )
                            else
                              ...quotaItems.map((q) {
                                final pct =
                                    (q.percent ?? 0.0).clamp(0.0, 1.0);
                                final barColor = q.disabled
                                    ? p.textMuted
                                    : (pct <= 0.15
                                        ? p.danger
                                        : (pct <= 0.35
                                            ? p.warning
                                            : p.accent));
                                final windowLabel = q.window == '5h'
                                    ? '5h'
                                    : (q.window == 'weekly'
                                        ? '每周'
                                        : q.limitName);
                                final resetText =
                                    formatQuotaResetTime(q.resetAt);

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${q.group} · $windowLabel',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            q.disabled ? '已暂停' : q.remaining,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              color: p.textPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      SmoothProgressBar(
                                        value: q.disabled ? 0.0 : pct,
                                        height: 4,
                                        color: barColor,
                                        backgroundColor: p.surfaceElevated,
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
                      ),
                    ),

                    Divider(height: 1, color: p.borderEtched),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                      child: Row(
                        children: [
                          Icon(Icons.compress_rounded,
                              size: 16, color: p.textMuted),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Compact Context (/compact)',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  '将早期对话归档为摘要以释放上下文空间',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11,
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
                            ),
                            child: const Text('压缩…',
                                style: TextStyle(fontSize: 12)),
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

String _fmtSpeed(double v) =>
    v >= 100 ? v.round().toString() : v.toStringAsFixed(1);
