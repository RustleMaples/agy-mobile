import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';
import 'pixel_mascots.dart';
import 'step_tracker_bar.dart';

enum _DockKind { queued, activity, steps, timers }

/// Unified DSH Go-inspired composer dock constraining ALL live floating items
/// (activity status, active steps, active timers, queued message) + the animated
/// [PixelMascot] into ONE compact horizontal row above the composer.
class ComposerDockBar extends StatefulWidget {
  final ValueListenable<int> clockTick;
  final bool isStreaming;
  final String activePhaseLabel;
  final DateTime? phaseStartedAt;
  final List<PlanStep> steps;
  final bool hasActiveSteps;
  final bool stepsMinimizedByUser;
  final VoidCallback onMinimizeSteps;
  final VoidCallback onDismissSteps;
  final List<ActiveScheduleTimer> activeTimers;
  final ValueChanged<String> onCancelTimer;
  final VoidCallback onOpenTimersPanel;
  final String? queuedPrompt;
  final VoidCallback onSendQueuedNow;
  final VoidCallback onRecallQueued;
  final bool showMascot;
  final PixelMascotStyle mascotStyle;
  final MascotMood mascotMood;
  final bool mascotPaused;
  final double? Function()? getLiveTokPerSec;

  const ComposerDockBar({
    super.key,
    required this.clockTick,
    required this.isStreaming,
    required this.activePhaseLabel,
    required this.phaseStartedAt,
    required this.steps,
    required this.hasActiveSteps,
    required this.stepsMinimizedByUser,
    required this.onMinimizeSteps,
    required this.onDismissSteps,
    required this.activeTimers,
    required this.onCancelTimer,
    required this.onOpenTimersPanel,
    required this.queuedPrompt,
    required this.onSendQueuedNow,
    required this.onRecallQueued,
    required this.showMascot,
    required this.mascotStyle,
    required this.mascotMood,
    required this.mascotPaused,
    this.getLiveTokPerSec,
  });

  @override
  State<ComposerDockBar> createState() => _ComposerDockBarState();
}

class _ComposerDockBarState extends State<ComposerDockBar> {
  int _selectedIdx = 0;
  bool _drawerOpen = false;
  double _dragAccum = 0;

  List<_DockKind> _buildActiveCards() {
    final cards = <_DockKind>[];
    if (widget.queuedPrompt != null && widget.queuedPrompt!.trim().isNotEmpty) {
      cards.add(_DockKind.queued);
    }
    if (widget.isStreaming) {
      cards.add(_DockKind.activity);
    }
    if (widget.hasActiveSteps && !widget.stepsMinimizedByUser) {
      cards.add(_DockKind.steps);
    }
    if (widget.activeTimers.isNotEmpty) {
      cards.add(_DockKind.timers);
    }
    return cards;
  }

  @override
  void didUpdateWidget(covariant ComposerDockBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cards = _buildActiveCards();
    if (cards.isEmpty) {
      _drawerOpen = false;
      _selectedIdx = 0;
    } else if (_selectedIdx >= cards.length) {
      _selectedIdx = 0;
    }
  }

  void _cycleCard(int delta, int count) {
    if (count < 2) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedIdx = (_selectedIdx + delta + count) % count;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final cards = _buildActiveCards();

    if (cards.isEmpty) {
      if (!widget.showMascot) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: PixelMascot(
            style: widget.mascotStyle,
            mood: widget.mascotMood,
            paused: widget.mascotPaused,
          ),
        ),
      );
    }

    final idx = _selectedIdx.clamp(0, cards.length - 1);
    final currentKind = cards[idx];
    final hasDeck = cards.length >= 2;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Optional in-place expanded detail card directly above the single row
        SmoothReveal(
          open: _drawerOpen,
          duration: PrismMotion.collapse,
          child: _buildExpandedDetail(p, currentKind, cards),
        ),

        // Strict single horizontal row: [Unified Pill Capsule] + [Animated Mascot]
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Subtle DSH Go stacked-deck top peek lip when 2+ items active
                    if (hasDeck)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: p.surfaceElevated.withAlpha(170),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8),
                            ),
                            border: Border(
                              top: BorderSide(color: p.borderEtched),
                              left: BorderSide(color: p.borderEtched),
                              right: BorderSide(color: p.borderEtched),
                            ),
                          ),
                        ),
                      ),
                    GestureDetector(
                      onVerticalDragStart: hasDeck ? (_) => _dragAccum = 0 : null,
                      onVerticalDragUpdate: hasDeck
                          ? (d) {
                              _dragAccum += d.primaryDelta ?? 0;
                            }
                          : null,
                      onVerticalDragEnd: hasDeck
                          ? (d) {
                              final v = d.primaryVelocity ?? 0;
                              if (v > 240 || _dragAccum > 18) {
                                _cycleCard(1, cards.length);
                              } else if (v < -240 || _dragAccum < -18) {
                                _cycleCard(-1, cards.length);
                              }
                            }
                          : null,
                      onHorizontalDragStart: hasDeck ? (_) => _dragAccum = 0 : null,
                      onHorizontalDragUpdate: hasDeck
                          ? (d) {
                              _dragAccum += d.primaryDelta ?? 0;
                            }
                          : null,
                      onHorizontalDragEnd: hasDeck
                          ? (d) {
                              final v = d.primaryVelocity ?? 0;
                              if (v < -240 || _dragAccum < -24) {
                                _cycleCard(1, cards.length);
                              } else if (v > 240 || _dragAccum > 24) {
                                _cycleCard(-1, cards.length);
                              }
                            }
                          : null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _drawerOpen = !_drawerOpen);
                      },
                      child: AnimatedContainer(
                        duration: PrismMotion.of(context, PrismMotion.quick),
                        height: 36,
                        decoration: islandDecoration(
                          p,
                          radius: 18,
                          fill: p.surfaceElevated,
                          borderColor: currentKind == _DockKind.queued
                              ? p.accent.withAlpha(110)
                              : p.borderEtched,
                          shadowScale: 0.55,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Column(
                            children: [
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 11),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: AnimatedSwitcher(
                                          duration: PrismMotion.of(
                                            context,
                                            PrismMotion.quick,
                                          ),
                                          child: KeyedSubtree(
                                            key: ValueKey(currentKind),
                                            child: _buildSingleRowContent(
                                              p,
                                              currentKind,
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (hasDeck) ...[
                                        const SizedBox(width: 6),
                                        GestureDetector(
                                          onTap: () => _cycleCard(1, cards.length),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: p.surface,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              border: Border.all(
                                                color: p.borderEtched,
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '${idx + 1}/${cards.length}',
                                                  style: TextStyle(
                                                    fontFamily: 'JetBrainsMono',
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: p.textMuted,
                                                  ),
                                                ),
                                                const SizedBox(width: 1),
                                                Icon(
                                                  Icons.swap_vert_rounded,
                                                  size: 11,
                                                  color: p.textMuted,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ] else ...[
                                        const SizedBox(width: 4),
                                        Icon(
                                          _drawerOpen
                                              ? Icons.keyboard_arrow_down_rounded
                                              : Icons.keyboard_arrow_up_rounded,
                                          size: 15,
                                          color: p.textMuted,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              _buildPillHairlineProgress(p, currentKind),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.showMascot) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 1),
                  child: PixelMascot(
                    style: widget.mascotStyle,
                    mood: widget.mascotMood,
                    paused: widget.mascotPaused,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSingleRowContent(PrismPalette p, _DockKind kind) {
    switch (kind) {
      case _DockKind.queued:
        final preview =
            (widget.queuedPrompt ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
        return Row(
          children: [
            Icon(Icons.schedule_send_rounded, size: 13.5, color: p.accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '排队 · $preview',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: widget.onSendQueuedNow,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: p.accent.withAlpha(24),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '立即发',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: widget.onRecallQueued,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  '撤回',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 10,
                  ),
                ),
              ),
            ),
          ],
        );

      case _DockKind.activity:
        final label = widget.activePhaseLabel.isNotEmpty
            ? widget.activePhaseLabel
            : '正在思考与处理…';
        return Row(
          children: [
            PulseDot(color: p.accent, pulse: true, size: 6),
            const SizedBox(width: 7),
            Expanded(
              child: ShimmerText(
                text: label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: p.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
                baseColor: p.textSecondary,
                highlightColor: p.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            ValueListenableBuilder<int>(
              valueListenable: widget.clockTick,
              builder: (_, __, ___) {
                final elapsed = widget.phaseStartedAt != null
                    ? DateTime.now().difference(widget.phaseStartedAt!)
                    : Duration.zero;
                final liveSpeed = widget.getLiveTokPerSec?.call();
                final elapsedText = formatElapsedShort(elapsed);
                final speedText = (liveSpeed != null && liveSpeed > 0)
                    ? '~${liveSpeed >= 100 ? liveSpeed.round() : liveSpeed.toStringAsFixed(1)} tok/s · $elapsedText'
                    : elapsedText;
                return Text(
                  speedText,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10.5,
                    color: p.textMuted,
                  ),
                );
              },
            ),
          ],
        );

      case _DockKind.steps:
        final total = widget.steps.length;
        int done = 0;
        String activeTitle = '执行步骤中…';
        for (final s in widget.steps) {
          final st = s.status.toLowerCase();
          if (st == 'done' || st == 'completed') {
            done++;
          } else if (st == 'in_progress' || st == 'running' || st == 'active') {
            activeTitle = s.content;
          }
        }
        return Row(
          children: [
            PulseDot(color: p.warning, pulse: true, size: 6),
            const SizedBox(width: 7),
            Text(
              '$done/$total',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                activeTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ),
            GestureDetector(
              onTap: widget.onMinimizeSteps,
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.compress_rounded,
                  size: 13.5,
                  color: p.textMuted,
                ),
              ),
            ),
          ],
        );

      case _DockKind.timers:
        final t = widget.activeTimers.first;
        return Row(
          children: [
            PulseDot(color: p.accent, pulse: !t.triggered, size: 6),
            const SizedBox(width: 7),
            ValueListenableBuilder<int>(
              valueListenable: widget.clockTick,
              builder: (_, __, ___) {
                final timeLabel = t.isCron
                    ? 'CRON'
                    : (t.triggered ? '触发中…' : formatCountdown(t.remaining));
                return Text(
                  timeLabel,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                t.prompt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ),
            if (widget.activeTimers.length > 1)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  '+${widget.activeTimers.length - 1}',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    color: p.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _buildPillHairlineProgress(PrismPalette p, _DockKind kind) {
    if (kind == _DockKind.timers && widget.activeTimers.isNotEmpty) {
      final t = widget.activeTimers.first;
      if (t.fireAt != null && (t.durationSeconds ?? 0) > 0) {
        return SmoothTimerProgressBar(
          createdAt: t.createdAt,
          fireAt: t.fireAt!,
          height: 2.2,
          radius: 0,
          color: p.accent,
          backgroundColor: Colors.transparent,
        );
      }
    }
    if (kind == _DockKind.steps && widget.steps.isNotEmpty) {
      final total = widget.steps.length;
      final done = widget.steps
          .where((s) =>
              s.status.toLowerCase() == 'done' ||
              s.status.toLowerCase() == 'completed')
          .length;
      return SmoothProgressBar(
        value: done / math.max(1, total),
        height: 2.2,
        radius: 0,
        color: p.accent,
        backgroundColor: Colors.transparent,
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildExpandedDetail(
    PrismPalette p,
    _DockKind kind,
    List<_DockKind> cards,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(13, 10, 11, 10),
      decoration: islandDecoration(
        p,
        radius: 18,
        fill: p.surfaceElevated,
        shadowScale: 0.7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (cards.length >= 2) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < cards.length; i++)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedIdx = i);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: cards[i] == kind
                            ? p.accent.withAlpha(26)
                            : p.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: cards[i] == kind ? p.accent : p.borderEtched,
                        ),
                      ),
                      child: Text(
                        _kindLabel(cards[i]),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: cards[i] == kind
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: cards[i] == kind ? p.accent : p.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (kind == _DockKind.steps && widget.steps.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 190),
              child: SingleChildScrollView(
                child: StepChecklistList(steps: widget.steps, dense: true),
              ),
            ),
          ] else if (kind == _DockKind.timers) ...[
            for (final t in widget.activeTimers.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ValueListenableBuilder<int>(
                          valueListenable: widget.clockTick,
                          builder: (_, __, ___) => Text(
                            t.isCron
                                ? 'CRON ${t.cronExpression}'
                                : (t.triggered
                                    ? '即将触发…'
                                    : formatCountdown(t.remaining)),
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: p.accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t.prompt,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => widget.onCancelTimer(t.id),
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    if (t.fireAt != null && (t.durationSeconds ?? 0) > 0) ...[
                      const SizedBox(height: 4),
                      SmoothTimerProgressBar(
                        createdAt: t.createdAt,
                        fireAt: t.fireAt!,
                        height: 3,
                        color: p.accent,
                        backgroundColor: p.surface,
                      ),
                    ],
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  setState(() => _drawerOpen = false);
                  widget.onOpenTimersPanel();
                },
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                ),
                child: const Text('管理全部定时任务 ›', style: TextStyle(fontSize: 11)),
              ),
            ),
          ] else if (kind == _DockKind.queued) ...[
            Text(
              widget.queuedPrompt ?? '',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textPrimary, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: widget.onRecallQueued,
                  child: const Text('撤回并编辑', style: TextStyle(fontSize: 11.5)),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: widget.onSendQueuedNow,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                  ),
                  child: const Text('中断当前并立即发送', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                PulseDot(color: p.accent, pulse: true, size: 7),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.activePhaseLabel.isNotEmpty
                        ? widget.activePhaseLabel
                        : '模型正在持续处理请求…',
                    style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _kindLabel(_DockKind k) {
    switch (k) {
      case _DockKind.queued:
        return '排队消息';
      case _DockKind.activity:
        return '实时状态';
      case _DockKind.steps:
        return '执行步骤';
      case _DockKind.timers:
        return '定时器';
    }
  }
}
