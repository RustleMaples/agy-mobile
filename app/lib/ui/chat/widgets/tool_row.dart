// Adapted from DSH Go `tool_row.dart` onto `ToolCallItem` + Antigravity rules.
// Strict user rule: failed tools MUST remain calm/neutral (`dsh.textTertiary`
// and plain "失败" label — NEVER red text wall and NEVER giant exclamation icon).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/l10n.dart';
import '../../../models/chat_models.dart';
import '../../common/app_sheet.dart';
import '../../common/brief_notice.dart';
import '../../common/expand_reveal.dart';
import '../../common/fluid_bits.dart';
import '../../common/smooth_size.dart';
import '../../common/text_shimmer.dart';
import '../../common/tool_glyph.dart';
import '../../fx/orbs/thinking_orb.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../render/code_block.dart';
import '../render/diff_view.dart';
import 'stream_row.dart';

const _kDetailMaxHeight = 280.0;

String _glyphNameFor(ToolCallItem t) {
  final k = (t.kind ?? '').toLowerCase();
  final cat = t.categoryLabel;
  if (k == 'execute' || cat == '终端' || cat == '命令') return 'bash';
  if (k == 'edit' || cat == '编辑') return 'edit';
  if (k == 'read' || cat == '读取') return 'read';
  if (k == 'search' || cat == '搜索') return 'grep';
  if (k == 'fetch' || cat == '网页') return 'web_fetch';
  if (k == 'think' || cat == '子代理' || k == 'agent') return 'subagent';
  if (cat == '计划') return 'todo_write';
  final lower = t.title.toLowerCase();
  if (lower.startsWith('mcp__') || lower.contains('mcp')) return lower;
  return 'other';
}

OrbState _orbFor(ToolCallItem t) {
  final glyph = _glyphNameFor(t);
  return switch (glyph) {
    'bash' => OrbState.solving,
    'edit' => OrbState.composing,
    'read' || 'grep' || 'web_fetch' => OrbState.searching,
    'subagent' => OrbState.working,
    'todo_write' => OrbState.weaving,
    _ => OrbState.connecting,
  };
}

/// 一次工具调用:**32dp 单行**,点开在下方长出代码井或 Diff 详情。
class ToolRow extends StatefulWidget {
  const ToolRow({
    super.key,
    required this.tool,
  });

  final ToolCallItem tool;

  @override
  State<ToolRow> createState() => _ToolRowState();
}

class _ToolRowState extends State<ToolRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.tool;
    final running = !t.isCompleted && !t.isFailed;
    final glyph = _glyphNameFor(t);
    final verb = t.categoryLabel;
    final summary = extractToolCompactTarget(t);
    final isCode = isToolCodeSummary(t);

    final out = (t.rawOutputPreview ?? '').trim();
    final List<DiffLine>? diffLines =
        (out.isNotEmpty && looksLikeUnifiedDiff(out)) ? parseUnifiedDiff(out) : null;
    final ({int added, int removed})? counts =
        (t.isCompleted && diffLines != null && diffLines.isNotEmpty)
            ? diffStats(diffLines)
            : null;

    final hasDetail = (t.rawInputPreview?.trim().isNotEmpty ?? false) || out.isNotEmpty || t.title.trim().isNotEmpty;

    final header = _ToolHeader(
      glyphName: glyph,
      verb: verb,
      summary: summary.isNotEmpty ? summary : t.title,
      code: isCode,
      running: running,
      failed: t.isFailed,
      orb: running ? _orbFor(t) : null,
      counts: counts,
      hasDetail: hasDetail,
      expanded: _expanded,
      onTap: hasDetail ? () => setState(() => _expanded = !_expanded) : () {},
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        if (hasDetail)
          ExpandReveal(
            open: _expanded,
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: _ToolDetail(
                tool: t,
                diffLines: diffLines,
              ),
            ),
          ),
      ],
    );
  }
}

class _ToolHeader extends StatelessWidget {
  const _ToolHeader({
    required this.glyphName,
    required this.verb,
    required this.summary,
    required this.code,
    required this.running,
    required this.failed,
    required this.orb,
    required this.counts,
    required this.hasDetail,
    required this.expanded,
    required this.onTap,
  });

  final String glyphName;
  final String verb;
  final String summary;
  final bool code;
  final bool running;
  final bool failed;
  final OrbState? orb;
  final ({int added, int removed})? counts;
  final bool hasDetail;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dsh = DshColors.of(context);
    // Strict rule: failed tools stay calm & neutral — NEVER red.
    final summaryColor = dsh.textTertiary;
    final summaryStyle = code
        ? AppType.mono(size: 12.5, color: summaryColor, height: 1.3)
        : StreamRow.detail(context)?.copyWith(color: summaryColor);

    final trailKind = running
        ? 'spinner'
        : failed
            ? 'failed'
            : (counts != null ? 'diff' : 'empty');

    return Semantics(
      button: hasDetail,
      expanded: expanded,
      label: '$verb $summary',
      child: StreamRowFrame(
        onTap: onTap,
        child: Row(
          children: [
            ToolGlyph(name: glyphName, size: StreamRow.lead),
            const SizedBox(width: StreamRow.gap),
            TextShimmer(
              verb,
              style: StreamRow.label(context),
              active: running,
              exclusive: true,
            ),
            if (summary.isNotEmpty) ...[
              const StreamDot(),
              Expanded(
                child: Text(
                  summary,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: summaryStyle,
                ),
              ),
            ] else
              const Spacer(),
            const SizedBox(width: 8),
            SmoothSize(
              duration: AppMotion.of(context, AppMotion.quick),
              alignment: Alignment.centerRight,
              child: AppMotion.fluid(context)
                  ? _FluidTrail(
                      kind: trailKind,
                      orb: orb,
                      failed: failed,
                      counts: counts,
                    )
                  : AnimatedSwitcher(
                      duration: AppMotion.of(context, AppMotion.quick),
                      layoutBuilder: (current, previous) =>
                          Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
                      child: _StatusTrail(
                        key: ValueKey(trailKind),
                        kind: trailKind,
                        orb: orb,
                        failed: failed,
                        counts: counts,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FluidTrail extends StatefulWidget {
  const _FluidTrail({
    required this.kind,
    required this.orb,
    required this.failed,
    required this.counts,
  });

  final String kind;
  final OrbState? orb;
  final bool failed;
  final ({int added, int removed})? counts;

  @override
  State<_FluidTrail> createState() => _FluidTrailState();
}

class _FluidTrailState extends State<_FluidTrail> {
  static const _checkFor = Duration(milliseconds: 900);

  Timer? _hold;
  bool _justDone = false;

  @override
  void didUpdateWidget(_FluidTrail old) {
    super.didUpdateWidget(old);
    final before = old.kind;
    final now = widget.kind;
    if (before == 'spinner' && now == 'empty' && !widget.failed) {
      _justDone = true;
      _hold?.cancel();
      _hold = Timer(_checkFor, () {
        if (mounted) setState(() => _justDone = false);
      });
    } else if (now != 'empty') {
      _hold?.cancel();
      _justDone = false;
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dsh = DshColors.of(context);
    final Widget child = switch (widget.kind) {
      'spinner' => QuietArc(key: const ValueKey('spinner'), color: dsh.textTertiary),
      'empty' when _justDone => DrawnCheck(key: const ValueKey('done'), size: 14, color: dsh.textTertiary),
      _ => _StatusTrail(
          key: ValueKey(widget.kind),
          kind: widget.kind,
          orb: widget.orb,
          failed: widget.failed,
          counts: widget.counts,
        ),
    };
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      switchInCurve: AppMotion.std,
      switchOutCurve: AppMotion.std,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
      child: child,
    );
  }
}

class _StatusTrail extends StatelessWidget {
  const _StatusTrail({
    super.key,
    required this.kind,
    required this.orb,
    required this.failed,
    required this.counts,
  });

  final String kind;
  final OrbState? orb;
  final bool failed;
  final ({int added, int removed})? counts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final label = theme.textTheme.labelSmall?.copyWith(fontSize: 12);

    if (kind == 'spinner' && orb != null) {
      return ThinkingOrb(state: orb!, size: OrbSize.px20, displaySize: 18);
    }
    if (failed) {
      // Calm/neutral failed state — no red color and no giant exclamation icon.
      return Text('失败', style: label?.copyWith(color: dsh.textTertiary));
    }
    if (counts case final c? when c.added > 0 || c.removed > 0) {
      return Text.rich(
        TextSpan(
          children: [
            if (c.added > 0)
              TextSpan(
                text: '+${c.added}',
                style: label?.copyWith(color: dsh.diffAddFg, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            if (c.added > 0 && c.removed > 0) const TextSpan(text: ' '),
            if (c.removed > 0)
              TextSpan(
                text: '−${c.removed}',
                style: label?.copyWith(color: dsh.diffDelFg, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
          ],
        ),
      );
    }
    if (kind == 'spinner') {
      return Text(l10n.commonInProgress, style: label?.copyWith(color: dsh.textTertiary));
    }
    return const SizedBox.shrink();
  }
}

class _ToolDetail extends StatelessWidget {
  const _ToolDetail({
    required this.tool,
    this.diffLines,
  });

  final ToolCallItem tool;
  final List<DiffLine>? diffLines;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dsh = DshColors.of(context);
    final hasWallpaper = DshSurfaces.maybeOf(context)?.hasWallpaper ?? false;
    final wellBg = hasWallpaper ? dsh.codeWellBg.withValues(alpha: 0.72) : dsh.codeWellBg;
    final wellBorder = hasWallpaper ? dsh.codeWellBorder.withValues(alpha: 0.55) : dsh.codeWellBorder;
    final monoStyle = AppType.monoSmall(color: dsh.codeWellFg);

    final input = (tool.rawInputPreview ?? '').trim();
    final output = (tool.rawOutputPreview ?? '').trim();
    final diff = diffLines;

    final sections = <Widget>[];

    void addSection(String title, Widget body, {String? fullCopyText}) {
      if (sections.isNotEmpty) {
        sections.add(Divider(height: 1, thickness: 0.5, color: wellBorder));
      }
      sections.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Row(
            children: [
              Text(
                title,
                style: AppType.eyebrow(color: dsh.textTertiary).copyWith(fontSize: 11, letterSpacing: 0.4),
              ),
              const Spacer(),
              if (fullCopyText != null && fullCopyText.isNotEmpty)
                InkWell(
                  onTap: () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    await Clipboard.setData(ClipboardData(text: fullCopyText));
                    messenger?.showBriefNotice(l10n.commonCopied);
                  },
                  customBorder: Squircle.border(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Icon(AppIcons.copy, size: 13, color: dsh.textTertiary),
                  ),
                ),
            ],
          ),
        ),
      );
      sections.add(body);
    }

    Widget textWell(String rawText) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: _kDetailMaxHeight),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
          child: SelectableText(rawText, style: monoStyle),
        ),
      );
    }

    if (tool.title.trim().isNotEmpty) {
      addSection('调用', textWell(tool.title.trim()), fullCopyText: tool.title.trim());
    }
    if (input.isNotEmpty) {
      addSection(
        l10n.chatParameters,
        input.startsWith('{') || input.startsWith('[')
            ? CodeBlock(
                code: input,
                language: 'json',
                maxHeight: _kDetailMaxHeight,
                embedded: true,
                dense: true,
              )
            : textWell(input),
        fullCopyText: input,
      );
    }
    if (output.isNotEmpty) {
      final resultTitle = _glyphNameFor(tool) == 'bash' ? l10n.chatOutput : l10n.chatResult;
      if (diff != null && diff.isNotEmpty) {
        addSection(
          l10n.chatChanges,
          DiffView(lines: diff, maxHeight: _kDetailMaxHeight, embedded: true),
          fullCopyText: output,
        );
      } else {
        addSection(
          resultTitle,
          textWell(output),
          fullCopyText: output,
        );
      }
    } else if (tool.isFailed) {
      addSection(
        l10n.chatResult,
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
          child: Text('执行未成功', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: dsh.textTertiary)),
        ),
      );
    }

    final box = DecoratedBox(
      decoration: ShapeDecoration(
        color: wellBg,
        shape: Squircle.border(
          AppShape.sm,
          side: BorderSide(color: wellBorder, width: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: sections,
      ),
    );

    if (input.length + output.length < 400) {
      return StreamThread(child: box);
    }

    return StreamThread(
      child: GestureDetector(
        onLongPress: () => _openFullSheet(context, tool, input, output, diff),
        child: box,
      ),
    );
  }

  void _openFullSheet(
    BuildContext context,
    ToolCallItem t,
    String input,
    String output,
    List<DiffLine>? diff,
  ) {
    final l10n = context.l10n;
    showAppSheet<void>(
      context,
      heightFactor: 0.85,
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(t.categoryLabel),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (t.title.trim().isNotEmpty) ...[
                    CodeBlock(code: t.title.trim(), replyActions: true),
                    const SizedBox(height: 12),
                  ],
                  if (input.isNotEmpty) ...[
                    Text(l10n.chatParameters, style: AppType.eyebrow(color: DshColors.of(ctx).textTertiary)),
                    const SizedBox(height: 6),
                    CodeBlock(code: input, language: input.startsWith('{') ? 'json' : null, replyActions: true),
                    const SizedBox(height: 12),
                  ],
                  if (output.isNotEmpty) ...[
                    Text(l10n.chatOutput, style: AppType.eyebrow(color: DshColors.of(ctx).textTertiary)),
                    const SizedBox(height: 6),
                    if (diff != null && diff.isNotEmpty)
                      DiffView(lines: diff)
                    else
                      CodeBlock(code: output, replyActions: true),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
