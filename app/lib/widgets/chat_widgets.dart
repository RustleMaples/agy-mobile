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
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => onCopy(code),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.selectionWash,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.borderEtched),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.copy_rounded,
                          size: 11.5,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '复制',
                          style: TextStyle(
                            color: palette.textSecondary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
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
              const Spacer(),
              if (m.text.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(5),
                  onTap: () => _copyText(m.text, '已复制完整回复'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    child: Icon(
                      Icons.copy_rounded,
                      size: 13.5,
                      color: p.placeholder,
                    ),
                  ),
                ),
            ],
          ),

          // Minimal inline thinking pill
          if (m.thought.isNotEmpty) ...[
            const SizedBox(height: 5),
            InkWell(
              borderRadius: BorderRadius.circular(5),
              onTap: () =>
                  setState(() => _thoughtExpanded = !_thoughtExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 12.5,
                      color: p.accentSecondary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '已思考 · ${_fmtCharCount(m.thought.length)}',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    const SizedBox(width: 3),
                    AnimatedRotation(
                      turns: _thoughtExpanded ? 0.25 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 14.5,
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
              alignment: Alignment.topLeft,
              child: _thoughtExpanded
                  ? Container(
                      margin: const EdgeInsets.only(top: 4, bottom: 4, left: 4),
                      padding: const EdgeInsets.fromLTRB(11, 5, 8, 5),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(
                            color: p.accent.withAlpha(90),
                            width: 1.5,
                          ),
                        ),
                      ),
                      child: Text(
                        m.thought,
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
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
    final doneLeadColor = hasFailed ? p.danger : p.success;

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
              final preview = extractToolPreviewLine(t);
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SpringTap(
                  haptic: true,
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => widget.onInspectTool(t),
                  child: Container(
                    decoration: BoxDecoration(
                      color: catColor.withAlpha(isDark ? 26 : 16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: catColor.withAlpha(110)),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const PrismTopFilament(
                            leftFraction: 0.08,
                            widthFraction: 0.45,
                            opacity: 0.65,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: catColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(t.icon, size: 14.5, color: catColor),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ShimmerText(
                                        text: '${t.categoryLabel} · ${t.title}',
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 12.2,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        baseColor: catColor,
                                        highlightColor: p.textPrimary,
                                      ),
                                      if (preview != null)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 2),
                                          child: Text(
                                            preview,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'JetBrainsMono',
                                              fontSize: 10.5,
                                              color: p.textMuted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: p.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        if (doneTools.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: p.surface.withAlpha(isDark ? 215 : 235),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: hasFailed ? p.danger.withAlpha(95) : p.borderEtched,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: doneLeadColor.withAlpha(26),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            hasFailed
                                ? Icons.warning_amber_rounded
                                : Icons.check_rounded,
                            size: 13.5,
                            color: doneLeadColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            summaryText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.2,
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
                        Container(
                          margin: const EdgeInsets.only(left: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.borderEtched),
                          ),
                          child: Text(
                            '${doneTools.length}',
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'JetBrainsMono',
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _expanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            Icons.expand_more_rounded,
                            size: 16,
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
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: p.borderEtched),
                            ),
                          ),
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(doneTools.length, (i) {
                              final t = doneTools[i];
                              final catColor =
                                  _toolCategoryColor(t.categoryLabel, p);
                              final preview = extractToolPreviewLine(t);
                              final statusColor =
                                  t.isFailed ? p.danger : p.success;

                              return Padding(
                                padding: EdgeInsets.only(top: i == 0 ? 0 : 5),
                                child: SpringTap(
                                  haptic: true,
                                  borderRadius: BorderRadius.circular(13),
                                  onTap: () => widget.onInspectTool(t),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.surfaceElevated
                                          .withAlpha(isDark ? 210 : 190),
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: t.isFailed
                                            ? p.danger.withAlpha(110)
                                            : p.borderEtched,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: catColor.withAlpha(26),
                                            borderRadius:
                                                BorderRadius.circular(9),
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            t.icon,
                                            size: 15,
                                            color: catColor,
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5,
                                                      vertical: 1,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: catColor
                                                          .withAlpha(24),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        5,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      t.categoryLabel,
                                                      style: TextStyle(
                                                        color: catColor,
                                                        fontSize: 9.8,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      t.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: p.textPrimary,
                                                        fontSize: 12.2,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (preview != null) ...[
                                                const SizedBox(height: 2.5),
                                                Text(
                                                  preview,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: 'JetBrainsMono',
                                                    fontSize: 10.5,
                                                    color: p.textMuted,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Icon(
                                          t.isFailed
                                              ? Icons.error_outline_rounded
                                              : Icons.check_circle_rounded,
                                          size: 15.5,
                                          color: statusColor,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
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
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.copy_rounded,
                                    size: 17,
                                    color: p.textSecondary,
                                  ),
                                  tooltip: '复制全部',
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(text: allDetails),
                                    );
                                    HapticFeedback.selectionClick();
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制工具调用详情'),
                                      ),
                                    );
                                  },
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
                                IconButton(
                                  icon: Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                    color: p.textMuted,
                                  ),
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(
                                        text: tool.rawInputPreview!,
                                      ),
                                    );
                                    HapticFeedback.selectionClick();
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制输入参数'),
                                      ),
                                    );
                                  },
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '复制输入',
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
                                IconButton(
                                  icon: Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                    color: p.textMuted,
                                  ),
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(
                                        text: tool.rawOutputPreview!,
                                      ),
                                    );
                                    HapticFeedback.selectionClick();
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      const SnackBar(
                                        content: Text('已复制输出结果'),
                                      ),
                                    );
                                  },
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '复制输出',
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
