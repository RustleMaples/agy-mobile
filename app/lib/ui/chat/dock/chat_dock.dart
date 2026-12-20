// Docked glass bars above the composer in DSH Go `DockStack` deck style:
// - Active scheduled timers (`SmoothTimerProgressBar` + live countdown)
// - Plan steps (`SmoothProgressBar` + expandable checklist)
// - Uncommitted Git changes (+X -Y · Review)
// - Queued follow-up prompt (Steer now / Withdraw)

import 'package:flutter/material.dart';

import '../../../core_client.dart';
import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../../models/chat_models.dart';
import '../../../state/agy_controller.dart';
import '../../common/expand_reveal.dart';
import '../../common/scroll_edge_fade.dart';
import '../../common/smooth_progress.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import 'dock_pill.dart';
import 'dock_stack.dart';

class ChatDock extends StatelessWidget {
  const ChatDock({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final timers = ctrl.activeTimers.where((t) => !t.triggered).toList();
    final plan = ctrl.plan;
    final gitFiles = ctrl.gitReview?.files ?? const [];
    final queued = ctrl.queuedPrompt;

    return DockStack(
      cards: [
        DockSlot(child: timers.isEmpty ? null : _TimersBar(timers: timers)),
        DockSlot(child: plan.isEmpty ? null : _PlanBar(steps: plan, streaming: ctrl.isStreaming)),
        DockSlot(child: gitFiles.isEmpty ? null : _GitChangesBar()),
        DockSlot(child: queued == null ? null : _QueuedBar(text: queued)),
      ],
    );
  }
}

class _PlanBar extends StatefulWidget {
  const _PlanBar({required this.steps, required this.streaming});

  final List<PlanStep> steps;
  final bool streaming;

  @override
  State<_PlanBar> createState() => _PlanBarState();
}

class _PlanBarState extends State<_PlanBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final steps = widget.steps;
    final done = steps.where((s) => _isPlanDone(s.status)).length;
    final total = steps.length;
    final current = steps.where((s) => s.status == 'in_progress').firstOrNull ??
        steps.where((s) => !_isPlanDone(s.status)).firstOrNull;
    final label = done == total
        ? l10n.chatTodoAllDone
        : (widget.streaming && current?.status == 'in_progress')
            ? l10n.chatTodoCurrent(current!.content)
            : l10n.chatTodoNext(current!.content);
    final fraction = total == 0 ? 0.0 : done / total;

    return GlassSurface(
      tier: GlassTier.chrome,
      borderRadius: DockMetrics.shape,
      grouped: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () {
                Feel.tick();
                setState(() => _open = !_open);
              },
              customBorder: const RoundedSuperellipseBorder(borderRadius: DockMetrics.shape),
              child: DockRow(
                leading: DockGlyph.icon(AppIcons.todo, color: colors.onSurfaceVariant),
                content: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '$done/$total', style: AppType.tabular(DockText.title(context))),
                      TextSpan(text: ' · $label', style: DockText.detail(context)),
                    ],
                  ),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                ),
                accessory: DockProgressLine(fraction: fraction),
                trailing: DockGlyph(
                  child: AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: AppMotion.of(context, AppMotion.standard),
                    curve: AppMotion.std,
                    child: Icon(AppIcons.collapse, size: DockGlyph.iconSize, color: dsh.textTertiary),
                  ),
                ),
              ),
            ),
            ExpandReveal(
              open: _open,
              duration: AppMotion.standard,
              curve: AppMotion.std,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 196),
                child: ScrollEdgeFade(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(DockMetrics.edge, 0, DockMetrics.edge, DockMetrics.edge),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final step in steps) _PlanRow(step: step),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool _isPlanDone(String status) => status == 'completed' || status == 'done';

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.step});

  final PlanStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final isDone = _isPlanDone(step.status);
    final (icon, color) = switch (step.status) {
      'completed' || 'done' => (AppIcons.success, dsh.success),
      'in_progress' => (AppIcons.inProgress, colors.primary),
      _ => (AppIcons.pending, dsh.textTertiary),
    };
    final style = theme.textTheme.bodyMedium!.copyWith(
      color: isDone ? dsh.textTertiary : colors.onSurface,
      fontWeight: step.status == 'in_progress' ? FontWeight.w600 : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: DockMetrics.glyph,
            height: 20,
            child: Center(child: Icon(icon, size: 16, color: color)),
          ),
          const SizedBox(width: DockMetrics.glyphGap),
          Expanded(child: Text(step.content, style: style, maxLines: 3, overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }
}

class _TimersBar extends StatefulWidget {
  const _TimersBar({required this.timers});

  final List<ActiveScheduleTimer> timers;

  @override
  State<_TimersBar> createState() => _TimersBarState();
}

class _TimersBarState extends State<_TimersBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final primary = widget.timers.first;

    return GlassSurface(
      tier: GlassTier.chrome,
      borderRadius: DockMetrics.shape,
      grouped: true,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () {
                Feel.tick();
                setState(() => _open = !_open);
              },
              customBorder: const RoundedSuperellipseBorder(borderRadius: DockMetrics.shape),
              child: AnimatedBuilder(
                animation: ctrl.liveClockTick,
                builder: (context, _) {
                  final rem = primary.remaining;
                  final countdown = primary.isCron
                      ? (primary.cronExpression ?? 'Cron')
                      : (rem != null ? formatCountdown(rem) : '运行中');
                  return DockRow(
                    leading: DockGlyph.icon(AppIcons.scheduled, color: colors.primary),
                    content: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: countdown, style: AppType.tabular(DockText.title(context))),
                          if (primary.prompt.isNotEmpty)
                            TextSpan(text: ' · ${primary.prompt}', style: DockText.detail(context)),
                        ],
                      ),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                    ),
                    accessory: (primary.fireAt != null && !primary.isCron)
                        ? SizedBox(
                            width: 36,
                            child: SmoothTimerProgressBar(
                              createdAt: primary.createdAt,
                              fireAt: primary.fireAt!,
                              height: 3,
                              color: colors.primary,
                              backgroundColor: colors.onSurface.withValues(alpha: 0.12),
                            ),
                          )
                        : null,
                    trailing: widget.timers.length > 1
                        ? DockGlyph(
                            child: AnimatedRotation(
                              turns: _open ? 0.5 : 0,
                              duration: AppMotion.of(context, AppMotion.standard),
                              curve: AppMotion.std,
                              child: Icon(AppIcons.collapse, size: DockGlyph.iconSize, color: dsh.textTertiary),
                            ),
                          )
                        : GestureDetector(
                            onTap: () {
                              Feel.tick();
                              ctrl.cancelTimer(primary.id);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: DockGlyph.icon(AppIcons.close, color: dsh.textTertiary),
                          ),
                  );
                },
              ),
            ),
            if (widget.timers.length > 1)
              ExpandReveal(
                open: _open,
                duration: AppMotion.standard,
                curve: AppMotion.std,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(DockMetrics.edge, 0, DockMetrics.edge, 8),
                  child: AnimatedBuilder(
                    animation: ctrl.liveClockTick,
                    builder: (context, _) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final t in widget.timers)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: DockMetrics.glyph,
                                  child: Center(
                                    child: Icon(AppIcons.scheduled, size: 14, color: colors.primary),
                                  ),
                                ),
                                const SizedBox(width: DockMetrics.glyphGap),
                                Expanded(
                                  child: Text(
                                    t.prompt.isNotEmpty ? t.prompt : '定时任务',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (t.fireAt != null && !t.isCron) ...[
                                  SizedBox(
                                    width: 34,
                                    child: SmoothTimerProgressBar(
                                      createdAt: t.createdAt,
                                      fireAt: t.fireAt!,
                                      height: 3,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Text(
                                  t.isCron
                                      ? (t.cronExpression ?? 'Cron')
                                      : (t.remaining != null ? formatCountdown(t.remaining!) : ''),
                                  style: AppType.tabular(
                                    theme.textTheme.labelSmall!.copyWith(color: dsh.textTertiary),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: () {
                                    Feel.tick();
                                    ctrl.cancelTimer(t.id);
                                  },
                                  child: Icon(AppIcons.close, size: 15, color: dsh.textTertiary),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GitChangesBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final dsh = DshColors.of(context);
    final files = ctrl.gitReview?.files ?? const [];
    final added = files.fold<int>(0, (s, f) => s + f.added);
    final removed = files.fold<int>(0, (s, f) => s + f.deleted);
    final countText = '${files.length} 个未提交改动';

    return GlassSurface(
      tier: GlassTier.chrome,
      borderRadius: DockMetrics.shape,
      grouped: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () {
            Feel.tick();
            ctrl.openReviewInSidePanel();
          },
          customBorder: const RoundedSuperellipseBorder(borderRadius: DockMetrics.shape),
          child: DockRow(
            leading: DockGlyph.icon(AppIcons.diff, color: Theme.of(context).colorScheme.onSurfaceVariant),
            content: Text(countText, maxLines: 1, overflow: TextOverflow.ellipsis, style: DockText.detail(context)),
            accessory: Text.rich(
              TextSpan(
                children: [
                  if (added > 0)
                    TextSpan(
                      text: '+$added',
                      style: AppType.tabular(
                        Theme.of(context).textTheme.labelSmall!.copyWith(color: dsh.diffAddFg),
                      ),
                    ),
                  if (added > 0 && removed > 0) const TextSpan(text: ' '),
                  if (removed > 0)
                    TextSpan(
                      text: '−$removed',
                      style: AppType.tabular(
                        Theme.of(context).textTheme.labelSmall!.copyWith(color: dsh.diffDelFg),
                      ),
                    ),
                ],
              ),
            ),
            trailing: DockGlyph.icon(AppIcons.disclosure, color: dsh.textTertiary),
          ),
        ),
      ),
    );
  }
}

class _QueuedBar extends StatelessWidget {
  const _QueuedBar({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    return GlassSurface(
      tier: GlassTier.chrome,
      borderRadius: DockMetrics.shape,
      grouped: true,
      child: DockRow(
        leading: DockGlyph.icon(AppIcons.queued, color: theme.colorScheme.primary),
        content: Text(
          '排队 · $text',
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: DockText.detail(context, color: theme.colorScheme.onSurface),
        ),
        accessory: TextButton(
          onPressed: () {
            Feel.tick();
            ctrl.sendQueuedNow();
          },
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 28),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: theme.textTheme.labelSmall,
          ),
          child: const Text('插话'),
        ),
        trailing: GestureDetector(
          onTap: () {
            Feel.tick();
            ctrl.recallQueued();
          },
          behavior: HitTestBehavior.opaque,
          child: DockGlyph.icon(AppIcons.close, color: dsh.textTertiary),
        ),
      ),
    );
  }
}
