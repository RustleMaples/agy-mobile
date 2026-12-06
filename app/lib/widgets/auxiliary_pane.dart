import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'context_vial.dart';
import 'm3e_widgets.dart';
import 'step_tracker_bar.dart';
import 'timer_widgets.dart';

/// Unified Antigravity 2.0 Mobile 4-Tab Workbench (`配额` / `定时` / `步骤` / `工具`).
/// Renders as a floating rounded M3E card on wide tablets (>= 840px) or as
/// a rounded bottom sheet on mobile portrait screens.
class AuxiliaryWorkbench extends StatefulWidget {
  final int initialTab;
  final List<PlanStep> plan;
  final List<QuotaItem> quotaItems;
  final List<ActiveScheduleTimer> activeTimers;
  final List<ToolCallItem> recentTools;
  final int? usageUsed;
  final int? usageSize;
  final double? cacheHitRate;
  final int? cacheReadTokens;
  final double? outputTokPerSec;
  final bool quotaLoading;
  final String? quotaError;
  final bool isStreaming;
  final String activePhaseLabel;
  final bool isFloating;
  final VoidCallback onRefreshQuota;
  final VoidCallback onOpenVial;
  final VoidCallback onCompact;
  final ValueChanged<String> onCancelTimer;
  final void Function(Duration duration, String prompt) onCreateLocalTimer;
  final ValueChanged<ToolCallItem> onInspectTool;
  final VoidCallback? onClose;

  const AuxiliaryWorkbench({
    super.key,
    this.initialTab = 0,
    required this.plan,
    required this.quotaItems,
    required this.activeTimers,
    required this.recentTools,
    required this.usageUsed,
    required this.usageSize,
    this.cacheHitRate,
    this.cacheReadTokens,
    this.outputTokPerSec,
    required this.quotaLoading,
    this.quotaError,
    required this.isStreaming,
    required this.activePhaseLabel,
    this.isFloating = true,
    required this.onRefreshQuota,
    required this.onOpenVial,
    required this.onCompact,
    required this.onCancelTimer,
    required this.onCreateLocalTimer,
    required this.onInspectTool,
    this.onClose,
  });

  @override
  State<AuxiliaryWorkbench> createState() => _AuxiliaryWorkbenchState();
}

class _AuxiliaryWorkbenchState extends State<AuxiliaryWorkbench> {
  late int _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3);
  }

  @override
  void didUpdateWidget(covariant AuxiliaryWorkbench oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tab = widget.initialTab.clamp(0, 3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;

    int doneSteps = 0;
    for (final s in widget.plan) {
      final st = s.status.toLowerCase();
      if (st == 'done' || st == 'completed') doneSteps++;
    }

    final BoxDecoration containerDecoration = widget.isFloating
        ? islandDecoration(
            p,
            radius: 22,
            fill: p.surfaceElevated,
            shadowScale: 1.25,
          )
        : BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          );

    return Container(
      width: widget.isFloating ? 344 : double.infinity,
      decoration: containerDecoration,
      child: ClipRRect(
        borderRadius: widget.isFloating
            ? BorderRadius.circular(22)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        child: Column(
          children: [
            const PrismTopFilament(
              leftFraction: 0.10,
              widthFraction: 0.45,
              opacity: 0.72,
            ),
            if (!widget.isFloating)
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 8, bottom: 2),
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.space_dashboard_outlined,
                    size: 18,
                    color: p.accent,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '工作台',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.onClose != null)
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: p.textSecondary,
                      ),
                      onPressed: widget.onClose,
                      visualDensity: VisualDensity.compact,
                      tooltip: '收起工作台',
                    ),
                ],
              ),
            ),

            // 4-Tab M3E Pill Switcher
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: widget.isFloating ? p.surface : p.surfaceElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Row(
                  children: [
                    _WorkbenchTabPill(
                      label: '配额',
                      active: _tab == 0,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    _WorkbenchTabPill(
                      label: widget.activeTimers.isEmpty
                          ? '定时'
                          : '定时 ${widget.activeTimers.length}',
                      active: _tab == 1,
                      highlightDot: widget.activeTimers.isNotEmpty,
                      onTap: () => setState(() => _tab = 1),
                    ),
                    _WorkbenchTabPill(
                      label: widget.plan.isEmpty
                          ? '步骤'
                          : '步骤 $doneSteps/${widget.plan.length}',
                      active: _tab == 2,
                      onTap: () => setState(() => _tab = 2),
                    ),
                    _WorkbenchTabPill(
                      label: widget.recentTools.isEmpty
                          ? '工具'
                          : '工具 ${widget.recentTools.length}',
                      active: _tab == 3,
                      onTap: () => setState(() => _tab = 3),
                    ),
                  ],
                ),
              ),
            ),

            Divider(height: 1, color: p.borderEtched),

            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: KeyedSubtree(
                  key: ValueKey(_tab),
                  child: switch (_tab) {
                    0 => _buildQuotaTab(p),
                    1 => ScheduledTasksPanel(
                        timers: widget.activeTimers,
                        onCancelTimer: widget.onCancelTimer,
                        onCreateLocalTimer: widget.onCreateLocalTimer,
                      ),
                    2 => _buildStepsTab(p),
                    _ => _buildToolsTab(p),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuotaTab(PrismPalette p) {
    final ctxRatio = (widget.usageUsed != null &&
            widget.usageSize != null &&
            widget.usageSize! > 0)
        ? (widget.usageUsed! / widget.usageSize!).clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
      children: [
        _SectionCard(
          title: '5h 与每周模型配额',
          icon: Icons.speed_rounded,
          trailing: IconButton(
            icon: widget.quotaLoading
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.accent,
                    ),
                  )
                : Icon(Icons.refresh_rounded, size: 17, color: p.accent),
            onPressed: widget.quotaLoading ? null : widget.onRefreshQuota,
            visualDensity: VisualDensity.compact,
            tooltip: '刷新配额',
          ),
          child: _buildQuotaBody(p),
        ),
        const SizedBox(height: 10),
        _SectionCard(
          title: '上下文窗口与电离光学瓶',
          icon: Icons.science_outlined,
          trailing: TextButton(
            onPressed: widget.onOpenVial,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: Size.zero,
            ),
            child: const Text('展开 512K ›', style: TextStyle(fontSize: 11.5)),
          ),
          child: Row(
            children: [
              BorosilicateVial(
                ratio: ctxRatio,
                width: 24,
                height: 50,
                showTicks: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (widget.usageUsed != null &&
                              widget.usageSize != null &&
                              widget.usageSize! > 0)
                          ? '${_fmtTokens(widget.usageUsed!)} / ${_fmtTokens(widget.usageSize!)}'
                          : '暂无用量统计',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: p.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SmoothProgressBar(
                      value: ctxRatio,
                      height: 5,
                      color: ctxRatio >= 0.85
                          ? p.danger
                          : (ctxRatio >= 0.62 ? p.warning : p.accent),
                      backgroundColor: p.surfaceElevated,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      (widget.usageUsed != null &&
                              widget.usageSize != null &&
                              widget.usageSize! > 0)
                          ? '已占用 ${(ctxRatio * 100).round()}% · 点击上方查看详情'
                          : '发送消息后自动同步实时占用',
                      style: TextStyle(color: p.textMuted, fontSize: 11),
                    ),
                    if (widget.cacheHitRate != null ||
                        (widget.outputTokPerSec != null &&
                            widget.outputTokPerSec! > 0)) ...[
                      const SizedBox(height: 4),
                      Builder(
                        builder: (_) {
                          final hit = widget.cacheHitRate;
                          final cachedTok = widget.cacheReadTokens;
                          final spd = widget.outputTokPerSec;
                          final hitColor = hit == null
                              ? p.textMuted
                              : (hit >= 0.75
                                  ? p.success
                                  : (hit >= 0.40 ? p.warning : p.danger));
                          return Text.rich(
                            TextSpan(
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10.5,
                                color: p.textSecondary,
                              ),
                              children: [
                                if (hit != null) ...[
                                  const TextSpan(text: '缓存命中 '),
                                  TextSpan(
                                    text: '${(hit * 100).toStringAsFixed(1)}%',
                                    style: TextStyle(
                                      color: hitColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (cachedTok != null && cachedTok > 0)
                                    TextSpan(
                                      text: ' (${_fmtTokens(cachedTok)})',
                                      style: TextStyle(color: p.textMuted),
                                    ),
                                ],
                                if (hit != null && spd != null && spd > 0)
                                  TextSpan(
                                    text: ' · ',
                                    style: TextStyle(color: p.textMuted),
                                  ),
                                if (spd != null && spd > 0)
                                  TextSpan(
                                    text:
                                        '${spd >= 100 ? spd.round() : spd.toStringAsFixed(1)} tok/s',
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: p.borderEtched),
        const SizedBox(height: 12),
        // Separated anti-misclick maintenance footer (opens confirmation dialog)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.borderEtched),
          ),
          child: Row(
            children: [
              Icon(Icons.compress_rounded, size: 17, color: p.textMuted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '压缩当前会话上下文',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '将早期对话归档为摘要 (/compact)',
                      style: TextStyle(color: p.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: widget.onCompact,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: p.border),
                ),
                child: const Text('压缩…', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepsTab(PrismPalette p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
      children: [
        if (widget.isStreaming && widget.activePhaseLabel.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: p.accent.withAlpha(22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.accent.withAlpha(80)),
            ),
            child: Row(
              children: [
                PulseDot(color: p.accent, pulse: true, size: 7),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.activePhaseLabel,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.borderEtched),
          ),
          child: widget.plan.isEmpty
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '暂无分步计划',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '当 Agent 触发 update_steps / plan 任务列表时，所有步骤进度将实时同步在此处。',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                )
              : StepChecklistList(steps: widget.plan, dense: false),
        ),
      ],
    );
  }

  Widget _buildToolsTab(PrismPalette p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
      children: [
        if (widget.recentTools.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.borderEtched),
            ),
            child: Row(
              children: [
                Icon(Icons.build_circle_outlined, size: 15, color: p.accent),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    summarizeTools(widget.recentTools),
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.borderEtched),
          ),
          child: widget.recentTools.isEmpty
              ? Text(
                  '本轮会话调用的文件读取、命令运行与搜索记录会汇总在此处。',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                )
              : Column(
                  children: widget.recentTools.take(24).map((t) {
                    final preview = extractToolCompactTarget(t);
                    final isCode = isToolCodeSummary(t);
                    final showSub =
                        preview.isNotEmpty && preview != t.title;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => widget.onInspectTool(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 7,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              t.icon,
                              size: 15,
                              color: t.isCompleted
                                  ? p.success
                                  : (t.isFailed ? p.textMuted : p.accent),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  if (showSub) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      preview,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily:
                                            isCode ? 'JetBrainsMono' : null,
                                        color: p.textMuted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                t.categoryLabel,
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 10,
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
    );
  }

  Widget _buildQuotaBody(PrismPalette p) {
    if (widget.quotaLoading && widget.quotaItems.isEmpty) {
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

    if (widget.quotaError != null && widget.quotaItems.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.quotaError!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.danger, fontSize: 11.5),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: widget.quotaLoading ? null : widget.onRefreshQuota,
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

    if (widget.quotaItems.isEmpty) {
      return InkWell(
        onTap: widget.onRefreshQuota,
        borderRadius: BorderRadius.circular(8),
        child: Text(
          '点击右上角刷新按钮查看实时配额',
          style: TextStyle(color: p.textMuted, fontSize: 12),
        ),
      );
    }

    return Column(
      children: widget.quotaItems.map((q) {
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
                SmoothProgressBar(
                  value: pct,
                  height: 4.5,
                  color: barColor,
                  backgroundColor: p.surfaceElevated,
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

class _WorkbenchTabPill extends StatelessWidget {
  final String label;
  final bool active;
  final bool highlightDot;
  final VoidCallback onTap;

  const _WorkbenchTabPill({
    required this.label,
    required this.active,
    this.highlightDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Expanded(
      child: SpringTap(
        haptic: true,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: active ? p.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (highlightDot && !active) ...[
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: active ? Colors.white : p.textSecondary,
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.borderEtched),
      ),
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
