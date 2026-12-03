import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

void showImageLightbox(BuildContext context, Uint8List bytes) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withAlpha(220),
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              minScale: 0.6,
              maxScale: 5.0,
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
          ),
          Positioned(
            top: 16,
            right: 16,
            child: IconButton.filled(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close_rounded),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
              ),
              tooltip: '关闭预览',
            ),
          ),
        ],
      ),
    ),
  );
}

/// Obsidian Prism fenced code block builder (`companions.webp` / `palettes.webp`)
/// with header bar (`LANG` tag on left + `[❐ 复制]` button on right) and crisp mono scroll.
class PrismCodeBlockBuilder extends MarkdownElementBuilder {
  final PrismPalette palette;
  final ValueChanged<String> onCopy;

  PrismCodeBlockBuilder({
    required this.palette,
    required this.onCopy,
  });

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    String lang = 'CODE';
    if (element.children != null && element.children!.isNotEmpty) {
      final first = element.children!.first;
      if (first is md.Element && first.tag == 'code') {
        final cls = first.attributes['class'] ?? '';
        if (cls.startsWith('language-') && cls.length > 9) {
          lang = cls.substring(9).toUpperCase();
        }
      }
    }
    final code = element.textContent.replaceFirst(RegExp(r'\n+$'), '');

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: palette.codeBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.borderEtched),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: palette.codeHeaderBg,
              border: Border(bottom: BorderSide(color: palette.borderEtched)),
            ),
            child: Row(
              children: [
                Text(
                  lang,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: palette.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const Spacer(),
                Container(
                  decoration: BoxDecoration(
                    color: palette.selectionWash,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.borderEtched),
                  ),
                  child: AnimatedCopyButton(
                    label: '复制',
                    size: 11.5,
                    color: palette.textSecondary,
                    successColor: palette.success,
                    onCopy: () => onCopy(code),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: Text(
              code,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12.5,
                height: 1.52,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final ValueChanged<ToolCallItem> onInspectTool;
  final double maxProseWidth;
  final double verticalPadding;

  const MessageBubble({
    super.key,
    required this.message,
    required this.onInspectTool,
    this.maxProseWidth = 760,
    this.verticalPadding = 7,
  });

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  static const int _foldThreshold = 8000;
  bool _thoughtExpanded = false;
  bool _userExpanded = false;
  bool _proseExpanded = false;

  void _copyText(String content, String toast) {
    Clipboard.setData(ClipboardData(text: content));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(toast),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final m = widget.message;
    final isUser = m.role == 'user';

    return RepaintBoundary(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.maxProseWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: widget.verticalPadding,
            ),
            child: isUser ? _buildUserBubble(p, m) : _buildAgentTurn(p, m),
          ),
        ),
      ),
    );
  }

  Widget _buildUserBubble(PrismPalette p, ChatMessage m) {
    final longUserText = m.text.length > 900 && !_userExpanded;
    final displayText =
        longUserText ? '${m.text.substring(0, 900)}…' : m.text;

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 590),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            color: p.userBubble,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(6),
              bottomLeft: Radius.circular(22),
              bottomRight: Radius.circular(22),
            ),
            border: Border.all(color: p.borderEtched),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m.images.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: m.images
                        .map(
                          (bytes) => GestureDetector(
                            onTap: () => showImageLightbox(context, bytes),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(
                                bytes,
                                width: 88,
                                height: 88,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                )
              else if (m.imageCount > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.image_outlined, size: 14, color: p.accent),
                      const SizedBox(width: 5),
                      Text(
                        '已附加 ${m.imageCount} 张图片',
                        style: TextStyle(color: p.accent, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              Text(
                displayText.isEmpty ? '（发送了附件）' : displayText,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 14,
                  height: 1.6,
                ),
              ),
              if (m.text.length > 900)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: GestureDetector(
                    onTap: () => setState(() => _userExpanded = !_userExpanded),
                    child: Text(
                      _userExpanded ? '收起全文' : '展开全文 (${m.text.length} 字)',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAgentTurn(PrismPalette p, ChatMessage m) {
    final isDark = p.brightness == Brightness.dark;
    final proseStyle = TextStyle(
      color: p.textPrimary,
      fontSize: 14.8,
      height: 1.68,
    );
    final mdStyle = MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
      p: proseStyle,
      strong: proseStyle.copyWith(fontWeight: FontWeight.w700),
      em: proseStyle.copyWith(fontStyle: FontStyle.italic),
      h1: TextStyle(
        color: p.textPrimary,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.38,
      ),
      h2: TextStyle(
        color: p.textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        height: 1.38,
      ),
      h3: TextStyle(
        color: p.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.38,
      ),
      h4: TextStyle(
        color: p.textPrimary,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        height: 1.38,
      ),
      a: TextStyle(
        color: p.accent,
        decoration: TextDecoration.underline,
        decorationColor: p.accent.withAlpha(140),
      ),
      listBullet: proseStyle,
      code: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 12.5,
        color: isDark ? const Color(0xFFE2E8F0) : p.textPrimary,
        backgroundColor: p.codeBg,
      ),
      codeblockPadding: const EdgeInsets.all(12),
      codeblockDecoration: BoxDecoration(
        color: p.codeBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.borderEtched),
      ),
      blockquote: TextStyle(
        color: p.textSecondary,
        fontSize: 14,
        height: 1.58,
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: p.accent, width: 2.5)),
        color: p.surface.withAlpha(isDark ? 140 : 185),
      ),
      tableHead: TextStyle(
        color: p.textPrimary,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
      tableBody: TextStyle(color: p.textPrimary, fontSize: 13),
      tableBorder: TableBorder.all(color: p.borderEtched, width: 1),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    );

    final foldProse =
        !m.isStreaming && m.text.length > _foldThreshold && !_proseExpanded;
    final visibleText =
        foldProse ? '${m.text.substring(0, _foldThreshold)}\n\n…' : m.text;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Ultra-quiet Obsidian Prism header line (palettes.webp)
          Row(
            children: [
              const ObsidianPrismLogo(size: 17),
              const SizedBox(width: 7),
              Text(
                'Antigravity',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (m.isStreaming) ...[
                const SizedBox(width: 8),
                PulseDot(color: p.accent, pulse: true, size: 5.5),
                const SizedBox(width: 5),
                Text(
                  '生成中',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),

          // Aligned 24dp-column Thinking row & collapsible thread rail
          if (m.thought.isNotEmpty) ...[
            const SizedBox(height: 6),
            Builder(
              builder: (_) {
                final snippet = _extractThoughtSnippet(m.thought);
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () =>
                      setState(() => _thoughtExpanded = !_thoughtExpanded),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: p.accentSecondary
                                .withAlpha(isDark ? 30 : 20),
                            borderRadius: BorderRadius.circular(7.5),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.auto_awesome_outlined,
                            size: 13.5,
                            color: p.accentSecondary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '思考',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (snippet.isNotEmpty) ...[
                          Container(
                            width: 3,
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: p.textMuted,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              snippet,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ] else
                          const Spacer(),
                        const SizedBox(width: 8),
                        Text(
                          _fmtCharCount(m.thought.length),
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.placeholder,
                            fontSize: 10.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _thoughtExpanded ? 0.5 : 0.0,
                          duration: PrismMotion.of(
                            context,
                            PrismMotion.collapse,
                          ),
                          curve: PrismMotion.collapseCurve,
                          child: Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            SmoothReveal(
              open: _thoughtExpanded,
              child: _ThreadRail(
                color: p.accentSecondary.withAlpha(85),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 6),
                  child: Text(
                    m.thought,
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 12.2,
                      height: 1.55,
                    ),
                  ),
                ),
              ),
            ),
          ],

          // Subtle Obsidian Tool Timeline
          if (m.toolCalls.isNotEmpty) ...[
            const SizedBox(height: 5),
            _ToolCallTimeline(
              toolCalls: m.toolCalls,
              isStreaming: m.isStreaming,
              onInspectTool: widget.onInspectTool,
            ),
          ],

          // Editorial borderless Markdown prose + Obsidian Prism fenced Code Cards
          if (visibleText.isNotEmpty) ...[
            const SizedBox(height: 8),
            MarkdownBody(
              data: visibleText,
              selectable: false,
              styleSheet: mdStyle,
              builders: {
                'pre': PrismCodeBlockBuilder(
                  palette: p,
                  onCopy: (code) => _copyText(code, '已复制代码块'),
                ),
              },
            ),
            if (m.text.length > _foldThreshold && !m.isStreaming)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: () =>
                      setState(() => _proseExpanded = !_proseExpanded),
                  icon: Icon(
                    _proseExpanded
                        ? Icons.unfold_less_rounded
                        : Icons.unfold_more_rounded,
                    size: 15,
                  ),
                  label: Text(
                    _proseExpanded
                        ? '收起超长回复'
                        : '展开剩余内容（共 ${m.text.length} 字）',
                    style: const TextStyle(fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: p.borderEtched),
                  ),
                ),
              ),
            if (!m.isStreaming)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Builder(
                  builder: (_) {
                    final metaParts = <String>[
                      if (m.turnDuration != null &&
                          m.turnDuration!.inSeconds > 0)
                        _fmtTurnDuration(m.turnDuration!),
                      if (m.toolCalls.isNotEmpty)
                        '${m.toolCalls.length} 次工具',
                      _fmtCharCount(m.text.length),
                    ];
                    return Row(
                      children: [
                        AnimatedCopyButton(
                          size: 15,
                          color: p.textMuted,
                          successColor: p.success,
                          tooltip: '复制回复',
                          onCopy: () => _copyText(m.text, '已复制完整回复'),
                        ),
                        const Spacer(),
                        Text(
                          metaParts.join(' · '),
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11,
                            color: p.placeholder,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ] else if (m.isStreaming &&
              m.toolCalls.isEmpty &&
              m.thought.isEmpty) ...[
            const SizedBox(height: 8),
            ShimmerText(
              text: '正在思考与组织回复…',
              style: TextStyle(color: p.textMuted, fontSize: 12.5),
              baseColor: p.textMuted,
              highlightColor: p.textPrimary,
            ),
          ],
        ],
      ),
    );
  }
}

Color _toolCategoryColor(String cat, PrismPalette p) {
  switch (cat) {
    case '终端':
      return p.warning;
    case '编辑':
      return const Color(0xFFD97757);
    case '读取':
      return p.accent;
    case '定时':
      return p.accent;
    case '搜索':
      return p.accentSecondary;
    default:
      return p.success;
  }
}

class _ThreadRail extends StatelessWidget {
  final Color color;
  final Widget child;

  const _ThreadRail({
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ThreadRailPainter(color),
      child: Padding(
        padding: const EdgeInsets.only(left: 30),
        child: child,
      ),
    );
  }
}

class _ThreadRailPainter extends CustomPainter {
  final Color color;

  const _ThreadRailPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.height <= 8) return;
    const x = 12.0;
    canvas.drawLine(
      const Offset(x, 4),
      Offset(x, size.height - 4),
      Paint()
        ..color = color
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ThreadRailPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ToolCallTimeline extends StatefulWidget {
  final List<ToolCallItem> toolCalls;
  final bool isStreaming;
  final ValueChanged<ToolCallItem> onInspectTool;

  const _ToolCallTimeline({
    required this.toolCalls,
    required this.isStreaming,
    required this.onInspectTool,
  });

  @override
  State<_ToolCallTimeline> createState() => _ToolCallTimelineState();
}

class _ToolCallTimelineState extends State<_ToolCallTimeline> {
  bool _expanded = false;
  final Set<String> _openDetailIds = {};

  void _toggleOrInspect(ToolCallItem t) {
    final hasDetails =
        (t.rawInputPreview?.isNotEmpty ?? false) ||
        (t.rawOutputPreview?.isNotEmpty ?? false);
    if (!hasDetails) {
      widget.onInspectTool(t);
      return;
    }
    setState(() {
      if (_openDetailIds.contains(t.id)) {
        _openDetailIds.remove(t.id);
      } else {
        _openDetailIds.add(t.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;
    final tools = widget.toolCalls;
    final activeTools =
        tools.where((t) => !t.isCompleted && !t.isFailed).toList();
    final doneTools =
        tools.where((t) => t.isCompleted || t.isFailed).toList();

    final failedCount = doneTools.where((t) => t.isFailed).length;
    final hasFailed = failedCount > 0;

    final Map<String, int> catCounts = {};
    for (final t in doneTools) {
      catCounts[t.categoryLabel] = (catCounts[t.categoryLabel] ?? 0) + 1;
    }
    final summaryText = hasFailed
        ? '${summarizeTools(doneTools)} · $failedCount 项失败'
        : summarizeTools(doneTools);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in activeTools)
          Builder(
            builder: (_) {
              final catColor = _toolCategoryColor(t.categoryLabel, p);
              final target = extractToolCompactTarget(t);
              final isCode = isToolCodeSummary(t);
              final inlineOpen = _openDetailIds.contains(t.id);
              final hasDetails =
                  (t.rawInputPreview?.isNotEmpty ?? false) ||
                  (t.rawOutputPreview?.isNotEmpty ?? false);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: catColor.withAlpha(isDark ? 22 : 14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: catColor.withAlpha(90)),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _toggleOrInspect(t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: catColor.withAlpha(isDark ? 38 : 24),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              alignment: Alignment.center,
                              child: Icon(t.icon, size: 13.5, color: catColor),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              t.categoryLabel,
                              style: TextStyle(
                                color: catColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Container(
                              width: 3,
                              height: 3,
                              margin:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                color: catColor.withAlpha(180),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Expanded(
                              child: ShimmerText(
                                text: target,
                                style: TextStyle(
                                  fontFamily: isCode ? 'JetBrainsMono' : null,
                                  color: p.textPrimary,
                                  fontSize: isCode ? 12 : 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                                baseColor: catColor,
                                highlightColor: p.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.7,
                                color: catColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasDetails)
                    SmoothReveal(
                      open: inlineOpen,
                      child: _ToolCodeWellDrawer(
                        tool: t,
                        onInspect: () => widget.onInspectTool(t),
                      ),
                    ),
                ],
              );
            },
          ),
        if (doneTools.isNotEmpty) ...[
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: Center(
                      child: Icon(
                        hasFailed
                            ? Icons.warning_amber_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 17,
                        color: hasFailed ? p.danger : p.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      summaryText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasFailed ? p.danger : p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (!_expanded)
                    ...catCounts.entries.take(2).map((e) => Container(
                          margin: const EdgeInsets.only(left: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: p.borderEtched),
                          ),
                          child: Text(
                            '${e.key} ${e.value}',
                            style: TextStyle(
                              color: p.textMuted,
                              fontSize: 9.5,
                              fontFamily: 'JetBrainsMono',
                            ),
                          ),
                        )),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: PrismMotion.of(context, PrismMotion.collapse),
                    curve: PrismMotion.collapseCurve,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 16.5,
                      color: p.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SmoothReveal(
            open: _expanded,
            child: _ThreadRail(
              color: p.border.withAlpha(isDark ? 120 : 140),
              child: Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final t in doneTools)
                      _ToolStreamRow(
                        tool: t,
                        inlineOpen: _openDetailIds.contains(t.id),
                        onTap: () => _toggleOrInspect(t),
                        onInspect: () => widget.onInspectTool(t),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ToolStreamRow extends StatelessWidget {
  final ToolCallItem tool;
  final bool inlineOpen;
  final VoidCallback onTap;
  final VoidCallback onInspect;

  const _ToolStreamRow({
    required this.tool,
    required this.inlineOpen,
    required this.onTap,
    required this.onInspect,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;
    final catColor = _toolCategoryColor(tool.categoryLabel, p);
    final target = extractToolCompactTarget(tool);
    final isCode = isToolCodeSummary(tool);
    final hasDetails =
        (tool.rawInputPreview?.isNotEmpty ?? false) ||
        (tool.rawOutputPreview?.isNotEmpty ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: catColor.withAlpha(isDark ? 32 : 22),
                      borderRadius: BorderRadius.circular(6.5),
                    ),
                    alignment: Alignment.center,
                    child: Icon(tool.icon, size: 13, color: catColor),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    tool.categoryLabel,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Container(
                    width: 3,
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: p.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      target,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: isCode
                          ? TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 12,
                              color: tool.isFailed ? p.danger : p.textMuted,
                            )
                          : TextStyle(
                              fontSize: 12.2,
                              color: tool.isFailed ? p.danger : p.textMuted,
                            ),
                    ),
                  ),
                  if (tool.isFailed) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.error_outline_rounded,
                      size: 15,
                      color: p.danger,
                    ),
                  ],
                  if (hasDetails) ...[
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: inlineOpen ? 0.5 : 0.0,
                      duration: PrismMotion.of(context, PrismMotion.collapse),
                      curve: PrismMotion.collapseCurve,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 15,
                        color: p.placeholder,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (hasDetails)
          SmoothReveal(
            open: inlineOpen,
            child: _ToolCodeWellDrawer(
              tool: tool,
              onInspect: onInspect,
            ),
          ),
      ],
    );
  }
}

class _ToolCodeWellDrawer extends StatelessWidget {
  final ToolCallItem tool;
  final VoidCallback onInspect;

  const _ToolCodeWellDrawer({
    required this.tool,
    required this.onInspect,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final hasInput =
        tool.rawInputPreview != null && tool.rawInputPreview!.isNotEmpty;
    final hasOutput =
        tool.rawOutputPreview != null && tool.rawOutputPreview!.isNotEmpty;
    final statusColor =
        tool.isCompleted ? p.success : (tool.isFailed ? p.danger : p.warning);
    final sampleText = tool.rawOutputPreview ?? tool.rawInputPreview ?? '';
    final lineCount =
        sampleText.isEmpty ? 0 : sampleText.trimRight().split('\n').length;
    final hasTerminalCmd =
        tool.categoryLabel == '终端' && extractToolPreviewLine(tool) != null;

    return Container(
      margin: const EdgeInsets.only(left: 30, top: 3, bottom: 7),
      decoration: BoxDecoration(
        color: p.codeBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: tool.isFailed ? p.danger.withAlpha(100) : p.borderEtched,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasInput)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        '输入参数',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const Spacer(),
                      AnimatedCopyButton(
                        size: 13,
                        color: p.textMuted,
                        successColor: p.success,
                        tooltip: '复制输入',
                        onCopy: () => Clipboard.setData(
                          ClipboardData(text: tool.rawInputPreview!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 110),
                    child: SingleChildScrollView(
                      child: hasTerminalCmd
                          ? Text.rich(
                              TextSpan(
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11,
                                  color: p.textSecondary,
                                  height: 1.45,
                                ),
                                children: [
                                  TextSpan(
                                    text: r'$ ',
                                    style: TextStyle(
                                      color: p.warning,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  TextSpan(text: tool.rawInputPreview!),
                                ],
                              ),
                            )
                          : Text(
                              tool.rawInputPreview!,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11,
                                color: p.textSecondary,
                                height: 1.45,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          if (hasInput && hasOutput)
            Divider(height: 1, thickness: 0.5, color: p.borderEtched),
          if (hasOutput)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        '输出结果',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const Spacer(),
                      AnimatedCopyButton(
                        size: 13,
                        color: p.textMuted,
                        successColor: p.success,
                        tooltip: '复制输出',
                        onCopy: () => Clipboard.setData(
                          ClipboardData(text: tool.rawOutputPreview!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 130),
                    child: SingleChildScrollView(
                      child: Text(
                        tool.rawOutputPreview!,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 11,
                          color: p.textPrimary,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: p.codeHeaderBg,
              border: Border(top: BorderSide(color: p.borderEtched)),
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  lineCount > 0
                      ? '${tool.statusLabel} · $lineCount 行'
                      : tool.statusLabel,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    color: p.textMuted,
                  ),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: onInspect,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '全屏查看',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.open_in_full_rounded,
                          size: 12,
                          color: p.accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

void showToolInspectSheet(BuildContext context, ToolCallItem tool) {
  final p = PrismPalette.of(context);
  final catColor = _toolCategoryColor(tool.categoryLabel, p);
  final statusColor =
      tool.isCompleted ? p.success : (tool.isFailed ? p.danger : p.warning);
  final hasInput =
      tool.rawInputPreview != null && tool.rawInputPreview!.isNotEmpty;
  final hasOutput =
      tool.rawOutputPreview != null && tool.rawOutputPreview!.isNotEmpty;

  final buffer = StringBuffer();
  if (hasInput) {
    buffer.writeln('=== 输入参数 ===');
    buffer.writeln(tool.rawInputPreview!);
  }
  if (hasOutput) {
    if (buffer.isNotEmpty) buffer.writeln();
    buffer.writeln('=== 输出结果 ===');
    buffer.writeln(tool.rawOutputPreview!);
  }
  final allDetails = buffer.toString().trim();

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: PrismMotion.sheetStyle(context),
    builder: (ctx) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 740,
          maxHeight: MediaQuery.of(ctx).size.height * 0.80,
        ),
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          decoration: islandDecoration(
            p,
            radius: 24,
            fill: p.surface,
            shadowScale: 1.25,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const PrismTopFilament(
                  leftFraction: 0.12,
                  widthFraction: 0.48,
                  opacity: 0.78,
                ),
                Flexible(
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: p.border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: catColor.withAlpha(26),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  tool.icon,
                                  size: 16,
                                  color: catColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: catColor.withAlpha(24),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  tool.categoryLabel,
                                  style: TextStyle(
                                    color: catColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withAlpha(24),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  tool.statusLabel,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (allDetails.isNotEmpty)
                                AnimatedCopyButton(
                                  size: 16,
                                  color: p.textSecondary,
                                  successColor: p.success,
                                  tooltip: '复制全部',
                                  label: '复制全部',
                                  onCopy: () => Clipboard.setData(
                                    ClipboardData(text: allDetails),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            tool.title,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (!hasInput && !hasOutput) ...[
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Text(
                                '(暂无输入/输出详情)',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11.5,
                                  color: p.textMuted,
                                ),
                              ),
                            ),
                          ],
                          if (hasInput) ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Text(
                                  '输入参数',
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                AnimatedCopyButton(
                                  size: 14,
                                  color: p.textMuted,
                                  successColor: p.success,
                                  tooltip: '复制输入',
                                  onCopy: () => Clipboard.setData(
                                    ClipboardData(text: tool.rawInputPreview!),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: p.codeBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: SelectableText(
                                tool.rawInputPreview!,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11.5,
                                  color: p.textPrimary,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                          if (hasOutput) ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Text(
                                  '输出结果',
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                AnimatedCopyButton(
                                  size: 14,
                                  color: p.textMuted,
                                  successColor: p.success,
                                  tooltip: '复制输出',
                                  onCopy: () => Clipboard.setData(
                                    ClipboardData(text: tool.rawOutputPreview!),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: p.codeBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: SelectableText(
                                tool.rawOutputPreview!,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11.5,
                                  color: p.textPrimary,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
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

String _fmtCharCount(int len) {
  if (len >= 1000) return '${(len / 1000).toStringAsFixed(1)}k 字';
  return '$len 字';
}

String _extractThoughtSnippet(String raw) {
  for (final line in raw.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    final clean = trimmed.replaceAll(RegExp(r'^#+\s*'), '');
    return clean.length > 52 ? '${clean.substring(0, 52)}…' : clean;
  }
  return '';
}

String _fmtTurnDuration(Duration d) {
  final secs = d.inSeconds;
  if (secs < 60) return '$secs 秒';
  final mins = secs ~/ 60;
  final rem = secs % 60;
  return '$mins 分 ${rem.toString().padLeft(2, '0')} 秒';
}
