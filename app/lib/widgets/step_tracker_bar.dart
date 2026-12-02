import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

/// Shared step checklist renderer used by both the inline [StepTrackerBar]
/// and the [AuxiliaryWorkbench] panel.
class StepChecklistList extends StatelessWidget {
  final List<PlanStep> steps;
  final bool dense;

  const StepChecklistList({
    super.key,
    required this.steps,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: steps.map((step) {
        final s = step.status.toLowerCase();
        final isDone = s == 'done' || s == 'completed';
        final isActive = s == 'in_progress' || s == 'running' || s == 'active';
        final isFailed = s == 'failed' || s == 'error';
        final isSkipped = s == 'skipped' || s == 'skip';

        final Color iconColor;
        final IconData icon;
        if (isDone) {
          iconColor = p.success;
          icon = Icons.check_circle_rounded;
        } else if (isActive) {
          iconColor = p.warning;
          icon = Icons.circle;
        } else if (isFailed) {
          iconColor = p.danger;
          icon = Icons.cancel_rounded;
        } else if (isSkipped) {
          iconColor = p.textMuted;
          icon = Icons.remove_circle_outline_rounded;
        } else {
          iconColor = p.textMuted;
          icon = Icons.radio_button_unchecked_rounded;
        }

        final Color textColor = isActive
            ? p.warning
            : (isFailed
                ? p.danger
                : (isDone || isSkipped ? p.textMuted : p.textSecondary));

        return Padding(
          padding: EdgeInsets.only(bottom: dense ? 5 : 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: dense ? 2.5 : 3),
                child: Icon(
                  icon,
                  size: isActive ? 10 : (dense ? 13 : 14),
                  color: iconColor,
                ),
              ),
              SizedBox(width: isActive ? 9 : 7),
              Expanded(
                child: Text(
                  step.content,
                  style: TextStyle(
                    color: textColor,
                    fontSize: dense ? 12 : 12.5,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                    fontStyle: isSkipped ? FontStyle.italic : FontStyle.normal,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                    decorationColor: p.textMuted.withAlpha(140),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

/// Docked live step checklist & elapsed activity bar above the composer,
/// adapted for `agy 1.5.22`'s `update_steps` (`0/4 steps · Running... 12s`).
class StepTrackerBar extends StatefulWidget {
  final List<PlanStep> steps;
  final bool isStreaming;
  final String activePhaseLabel;
  final Duration phaseElapsed;
  final VoidCallback? onMinimizeToOrb;
  final VoidCallback? onDismiss;
  final bool canDismiss;

  const StepTrackerBar({
    super.key,
    required this.steps,
    required this.isStreaming,
    required this.activePhaseLabel,
    required this.phaseElapsed,
    this.onMinimizeToOrb,
    this.onDismiss,
    this.canDismiss = false,
  });

  @override
  State<StepTrackerBar> createState() => _StepTrackerBarState();
}

class _StepTrackerBarState extends State<StepTrackerBar> {
  bool _expanded = true;
  bool _userToggled = false;
  bool _showAllSteps = false;

  @override
  void didUpdateWidget(covariant StepTrackerBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.steps.isNotEmpty) {
      final allDone = widget.steps.every((s) {
        final st = s.status.toLowerCase();
        return st == 'done' ||
            st == 'completed' ||
            st == 'skipped' ||
            st == 'failed';
      });
      if (oldWidget.steps.isEmpty && widget.steps.isNotEmpty) {
        _userToggled = false;
        _expanded = true;
      } else if (!_userToggled) {
        if (allDone && !widget.isStreaming) {
          _expanded = false;
        } else if (widget.isStreaming && !allDone) {
          _expanded = true;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final steps = widget.steps;
    if (steps.isEmpty && !widget.isStreaming) {
      return const SizedBox.shrink();
    }

    // Streaming with no explicit step checklist yet: sleek compact phase bar.
    if (steps.isEmpty && widget.isStreaming) {
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: islandDecoration(p, radius: 18, shadowScale: 0.70),
        child: Row(
          children: [
            PulseDot(color: p.accent, pulse: true),
            const SizedBox(width: 9),
            Expanded(
              child: ShimmerText(
                text: widget.activePhaseLabel.isEmpty
                    ? '正在处理中…'
                    : widget.activePhaseLabel,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
                baseColor: p.textSecondary,
                highlightColor: p.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatElapsedShort(widget.phaseElapsed),
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                color: p.textMuted,
              ),
            ),
          ],
        ),
      );
    }

    int doneCount = 0;
    int skippedCount = 0;
    int failedCount = 0;
    int activeIdx = -1;
    for (var i = 0; i < steps.length; i++) {
      final st = steps[i].status.toLowerCase();
      if (st == 'done' || st == 'completed') {
        doneCount++;
      } else if (st == 'skipped' || st == 'skip') {
        skippedCount++;
      } else if (st == 'failed' || st == 'error') {
        failedCount++;
      } else if (st == 'in_progress' || st == 'running' || st == 'active') {
        if (activeIdx < 0) activeIdx = i;
      }
    }
    final total = steps.length;
    final allFinished =
        doneCount + skippedCount + failedCount == total && total > 0;
    final progress = total > 0 ? (doneCount / total).clamp(0.0, 1.0) : 0.0;

    // Window to 7 steps around active step unless expanded.
    int start = 0;
    int end = total;
    if (!_showAllSteps && total > 7) {
      final anchor = activeIdx >= 0 ? activeIdx : doneCount.clamp(0, total - 1);
      start = (anchor - 2).clamp(0, total - 7);
      end = (start + 7).clamp(start, total);
    }
    final visible = steps.sublist(start, end);
    final hiddenBefore = start;
    final hiddenAfter = total - end;

    final statusSummary = <String>['$doneCount/$total 步骤'];
    if (failedCount > 0) statusSummary.add('$failedCount 失败');
    if (skippedCount > 0) statusSummary.add('$skippedCount 跳过');

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: islandDecoration(p, radius: 18, shadowScale: 0.75),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() {
              _userToggled = true;
              _expanded = !_expanded;
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.drag_indicator_rounded,
                    size: 14,
                    color: p.textMuted,
                  ),
                  const SizedBox(width: 6),
                  if (widget.isStreaming)
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: PulseDot(color: p.warning, pulse: true),
                    )
                  else if (allFinished)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        failedCount > 0
                            ? Icons.warning_amber_rounded
                            : Icons.check_circle_rounded,
                        size: 14,
                        color: failedCount > 0 ? p.danger : p.success,
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: p.borderEtched),
                    ),
                    child: Text(
                      statusSummary.join(' · '),
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: allFinished && failedCount == 0
                            ? p.success
                            : p.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: widget.isStreaming
                        ? Row(
                            children: [
                              Expanded(
                                child: ShimmerText(
                                  text: widget.activePhaseLabel.isNotEmpty
                                      ? widget.activePhaseLabel
                                      : (activeIdx >= 0
                                          ? steps[activeIdx].content
                                          : '正在执行计划…'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  baseColor: p.textSecondary,
                                  highlightColor: p.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                formatElapsedShort(widget.phaseElapsed),
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 10.5,
                                  color: p.textMuted,
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 4,
                                    backgroundColor: p.surfaceElevated,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      failedCount > 0 ? p.danger : p.success,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                allFinished ? '全部完成' : '任务已暂停',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 4),
                  if (widget.onMinimizeToOrb != null)
                    Tooltip(
                      message: '缩成悬浮小球',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onMinimizeToOrb!();
                        },
                        child: SizedBox(
                          width: 26,
                          height: 26,
                          child: Icon(
                            Icons.close_fullscreen_rounded,
                            size: 15,
                            color: p.textMuted,
                          ),
                        ),
                      ),
                    ),
                  if (widget.canDismiss && widget.onDismiss != null)
                    Tooltip(
                      message: '隐藏已完成步骤',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onDismiss!();
                        },
                        child: SizedBox(
                          width: 26,
                          height: 26,
                          child: Icon(
                            Icons.close_rounded,
                            size: 15.5,
                            color: p.textMuted,
                          ),
                        ),
                      ),
                    ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 17,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: p.borderEtched)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),
                        if (hiddenBefore > 0)
                          InkWell(
                            onTap: () => setState(() => _showAllSteps = true),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 5),
                              child: Text(
                                '⋮ 前面还有 $hiddenBefore 项步骤（点击展开）',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11,
                                  fontFamily: 'JetBrainsMono',
                                ),
                              ),
                            ),
                          ),
                        StepChecklistList(steps: visible),
                        if (hiddenAfter > 0)
                          InkWell(
                            onTap: () => setState(() => _showAllSteps = true),
                            child: Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                '⋮ 后续还有 $hiddenAfter 项步骤（点击展开）',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11,
                                  fontFamily: 'JetBrainsMono',
                                ),
                              ),
                            ),
                          ),
                        if (_showAllSteps && total > 7)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _showAllSteps = false),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                              ),
                              child: const Text('收起多余步骤', style: TextStyle(fontSize: 11)),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Compact floating circular progress orb shown when the step checklist is
/// minimized or automatically collapsed after completion.
class FloatingStepOrb extends StatelessWidget {
  final List<PlanStep> steps;
  final bool isStreaming;
  final VoidCallback onTap;

  const FloatingStepOrb({
    super.key,
    required this.steps,
    required this.isStreaming,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    int doneCount = 0;
    int skippedCount = 0;
    int failedCount = 0;
    bool hasRunningItem = false;
    for (final s in steps) {
      final st = s.status.toLowerCase();
      if (st == 'done' || st == 'completed') {
        doneCount++;
      } else if (st == 'skipped' || st == 'skip') {
        skippedCount++;
      } else if (st == 'failed' || st == 'error') {
        failedCount++;
      } else if (st == 'in_progress' || st == 'running' || st == 'active') {
        hasRunningItem = true;
      }
    }
    final total = steps.length;
    final allFinished =
        total > 0 && (doneCount + skippedCount + failedCount == total);
    final hasActive = (isStreaming || hasRunningItem) && !allFinished;
    final progress = total > 0 ? (doneCount / total).clamp(0.0, 1.0) : 0.0;
    final ringColor = hasActive
        ? p.accent
        : (failedCount > 0
            ? p.danger
            : (allFinished ? p.success : p.warning));

    return Tooltip(
      message: allFinished
          ? '步骤全部完成 ($doneCount/$total) · 点击查看'
          : '任务步骤 ($doneCount/$total) · 点击展开',
      child: SpringTap(
        haptic: true,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: islandDecoration(
            p,
            radius: 999,
            fill: p.surfaceElevated,
            borderColor: hasActive ? p.accent.withAlpha(110) : null,
            shadowScale: 1.05,
          ),
          child: CustomPaint(
            painter: _StepOrbRingPainter(
              progress: progress,
              trackColor: p.borderEtched,
              ringColor: ringColor,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (hasActive)
                    PulseDot(color: p.warning, pulse: true, size: 5.5)
                  else if (failedCount > 0)
                    Icon(Icons.priority_high_rounded, size: 12, color: p.danger)
                  else if (allFinished)
                    Icon(Icons.check_rounded, size: 12.5, color: p.success)
                  else
                    Icon(Icons.checklist_rounded, size: 11.5, color: p.accent),
                  const SizedBox(height: 1.5),
                  Text(
                    '$doneCount/$total',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                      height: 1.05,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepOrbRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color ringColor;

  const _StepOrbRingPainter({
    required this.progress,
    required this.trackColor,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 3.2;
    const stroke = 2.6;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.03, 1.0),
        false,
        Paint()
          ..color = ringColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StepOrbRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.ringColor != ringColor;
}
