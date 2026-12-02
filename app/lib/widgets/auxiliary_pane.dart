import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'context_vial.dart';
import 'step_tracker_bar.dart';

class FloatingOverviewCard extends StatelessWidget {
  final List<PlanStep> plan;
  final List<QuotaItem> quotaItems;
  final List<ToolCallItem> recentTools;
  final int? usageUsed;
  final int? usageSize;
  final bool quotaLoading;
  final String? quotaError;
  final bool isFloating;
  final VoidCallback onRefreshQuota;
  final VoidCallback onOpenVial;
  final ValueChanged<ToolCallItem> onInspectTool;
  final VoidCallback? onClose;

  const FloatingOverviewCard({
    super.key,
    required this.plan,
    required this.quotaItems,
    required this.recentTools,
    required this.usageUsed,
    required this.usageSize,
    required this.quotaLoading,
    this.quotaError,
    this.isFloating = true,
    required this.onRefreshQuota,
    required this.onOpenVial,
    required this.onInspectTool,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;
    final ctxRatio = (usageUsed != null && usageSize != null && usageSize! > 0)
        ? (usageUsed! / usageSize!).clamp(0.0, 1.0)
        : 0.0;

    int doneSteps = 0;
    for (final s in plan) {
      final st = s.status.toLowerCase();
      if (st == 'done' || st == 'completed') doneSteps++;
    }

    final BoxDecoration containerDecoration = isFloating
        ? BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 105 : 32),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          )
        : BoxDecoration(color: p.surface);

    return Container(
      width: isFloating ? 300 : double.infinity,
      decoration: containerDecoration,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isFloating ? 14 : 0),
        child: Column(
          children: [
            const PrismTopFilament(
              leftFraction: 0.10,
              widthFraction: 0.45,
              opacity: 0.72,
            ),
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const ObsidianPrismLogo(size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '会话总览',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 17,
                        color: p.textSecondary,
                      ),
                      onPressed: onClose,
                      visualDensity: VisualDensity.compact,
                      tooltip: '收起总览',
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: p.borderEtched),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                children: [
                  _SectionCard(
                    title: '配额监控',
                    icon: Icons.speed_rounded,
                    trailing: IconButton(
                      icon: quotaLoading
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: p.accent,
                              ),
                            )
                          : Icon(
                              Icons.refresh_rounded,
                              size: 16,
                              color: p.textSecondary,
                            ),
                      onPressed: quotaLoading ? null : onRefreshQuota,
                      visualDensity: VisualDensity.compact,
                      tooltip: '刷新配额',
                    ),
                    child: _buildQuotaBody(p),
                  ),
                  const SizedBox(height: 10),
                  _SectionCard(
                    title: '上下文窗口',
                    icon: Icons.science_outlined,
                    trailing: TextButton(
                      onPressed: onOpenVial,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        minimumSize: Size.zero,
                      ),
                      child: const Text(
                        '光学瓶 ›',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        BorosilicateVial(
                          ratio: ctxRatio,
                          width: 22,
                          height: 46,
                          showTicks: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (usageUsed != null &&
                                        usageSize != null &&
                                        usageSize! > 0)
                                    ? '${_fmtTokens(usageUsed!)} / ${_fmtTokens(usageSize!)}'
                                    : '暂无用量统计',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 5),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: ctxRatio,
                                  minHeight: 5,
                                  backgroundColor: p.surface,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    ctxRatio >= 0.85
                                        ? p.danger
                                        : (ctxRatio >= 0.62
                                            ? p.warning
                                            : p.accent),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                (usageUsed != null &&
                                        usageSize != null &&
                                        usageSize! > 0)
                                    ? '已占用 ${(ctxRatio * 100).round()}% · 点击「光学瓶」查看详情'
                                    : '发送消息后自动同步',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SectionCard(
                    title: plan.isEmpty
                        ? '分步任务'
                        : '分步任务 ($doneSteps/${plan.length})',
                    icon: Icons.checklist_rounded,
                    child: plan.isEmpty
                        ? Text(
                            '当前无进行中的分步计划',
                            style: TextStyle(color: p.textMuted, fontSize: 12),
                          )
                        : StepChecklistList(steps: plan, dense: true),
                  ),
                  const SizedBox(height: 10),
                  _SectionCard(
                    title: '最近工具 (${recentTools.length})',
                    icon: Icons.build_circle_outlined,
                    child: recentTools.isEmpty
                        ? Text(
                            '本轮调用的工具记录将显示在此处',
                            style: TextStyle(color: p.textMuted, fontSize: 12),
                          )
                        : Column(
                            children: recentTools.take(8).map((t) {
                              return InkWell(
                                borderRadius: BorderRadius.circular(7),
                                onTap: () => onInspectTool(t),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4.5),
                                  child: Row(
                                    children: [
                                      Icon(
                                        t.icon,
                                        size: 13.5,
                                        color: t.isCompleted
                                            ? p.success
                                            : (t.isFailed
                                                ? p.danger
                                                : p.accent),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          t.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuotaBody(PrismPalette p) {
    if (quotaLoading && quotaItems.isEmpty) {
      return Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
          ),
          const SizedBox(width: 8),
          Text(
            '正在拉取 5 小时 / 每周配额…',
            style: TextStyle(color: p.textSecondary, fontSize: 12),
          ),
        ],
      );
    }

    if (quotaError != null && quotaItems.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            quotaError!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.danger, fontSize: 11.5),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: quotaLoading ? null : onRefreshQuota,
            icon: const Icon(Icons.refresh_rounded, size: 14),
            label: const Text('重试查询', style: TextStyle(fontSize: 11.5)),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              side: BorderSide(color: p.border),
            ),
          ),
        ],
      );
    }

    if (quotaItems.isEmpty) {
      return InkWell(
        onTap: onRefreshQuota,
        borderRadius: BorderRadius.circular(8),
        child: Text(
          '点击右上角刷新按钮查看实时配额',
          style: TextStyle(color: p.textMuted, fontSize: 12),
        ),
      );
    }

    return Column(
      children: quotaItems.map((q) {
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
            ? '5 小时额度'
            : (q.window == 'weekly' ? '每周限额' : q.limitName);
        final resetText = formatQuotaResetTime(q.resetAt);

        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    q.disabled ? '已暂停' : q.remaining,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: barColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (!q.disabled) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 4.5,
                    backgroundColor: p.surface,
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                  ),
                ),
              ],
              if (resetText.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  resetText,
                  style: TextStyle(color: p.textMuted, fontSize: 10.5),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: prismSurfaceDecoration(p, radius: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
  }
}

String _fmtTokens(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
