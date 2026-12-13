// Adapted from DSH Go `ui/chat/render/markdown_body.dart` onto `flutter_markdown`
// + DSH Go `CodeBlock` (`re_highlight`) + `repairStreamingMarkdown`.

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart' as fm;
import 'package:markdown/markdown.dart' as md;

import '../../../state/agy_controller.dart';
import '../../common/streaming_cursor.dart';
import '../../theme/theme.dart';
import 'code_block.dart';
import 'stream_repair.dart';

/// 助手正文 / 思考过程的 Markdown 渲染。
class MarkdownBody extends StatelessWidget {
  const MarkdownBody({
    super.key,
    required this.text,
    this.streaming = false,
    this.reveal = false,
    this.selectable = true,
    this.secondary = false,
    this.repairBareViews = false,
    this.replyTypography = false,
    this.onTapLink,
  });

  final String text;
  final bool streaming;
  final bool reveal;
  final bool selectable;
  final bool secondary;
  final bool repairBareViews;
  final bool replyTypography;
  final void Function(String text, String? href, String title)? onTapLink;

  @override
  Widget build(BuildContext context) {
    final prepared = streaming ? repairStreamingMarkdown(text) : text;
    if (prepared.trim().isEmpty) {
      return streaming
          ? const Align(
              alignment: Alignment.centerLeft,
              child: StreamingCursor(height: 16),
            )
          : const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dsh = DshColors.of(context);

    final bodyStyle = AppType.chatBody(
      context,
      scale: secondary ? 0.90 : 1.0,
      color: secondary ? dsh.textTertiary : scheme.onSurface,
    );

    final codeFontSize = (bodyStyle.fontSize ?? 15.0) * 0.87;
    final sheet = fm.MarkdownStyleSheet(
      p: bodyStyle,
      pPadding: const EdgeInsets.only(bottom: 8),
      a: bodyStyle.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
        decorationColor: scheme.primary.withValues(alpha: 0.45),
      ),
      strong: bodyStyle.copyWith(fontWeight: FontWeight.w600),
      em: bodyStyle.copyWith(fontStyle: FontStyle.italic),
      del: bodyStyle.copyWith(
        color: dsh.textTertiary,
        decoration: TextDecoration.lineThrough,
      ),
      h1: bodyStyle.copyWith(
        fontSize: (bodyStyle.fontSize ?? 15.5) * 1.38,
        fontWeight: FontWeight.w700,
        height: 1.32,
      ),
      h1Padding: const EdgeInsets.only(top: 12, bottom: 6),
      h2: bodyStyle.copyWith(
        fontSize: (bodyStyle.fontSize ?? 15.5) * 1.22,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      h2Padding: const EdgeInsets.only(top: 10, bottom: 5),
      h3: bodyStyle.copyWith(
        fontSize: (bodyStyle.fontSize ?? 15.5) * 1.08,
        fontWeight: FontWeight.w600,
        height: 1.38,
      ),
      h3Padding: const EdgeInsets.only(top: 8, bottom: 4),
      h4: bodyStyle.copyWith(fontWeight: FontWeight.w600),
      h5: bodyStyle.copyWith(fontWeight: FontWeight.w600),
      h6: bodyStyle.copyWith(
        fontWeight: FontWeight.w600,
        color: scheme.onSurfaceVariant,
      ),
      code: AppType.mono(
        size: codeFontSize,
        color: secondary ? dsh.textTertiary : scheme.onSurface,
        height: 1.4,
      ).copyWith(
        backgroundColor: scheme.onSurface.withValues(alpha: 0.065),
      ),
      codeblockDecoration: const BoxDecoration(),
      codeblockPadding: EdgeInsets.zero,
      blockquote: bodyStyle.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      blockquoteDecoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.03),
        border: Border(
          left: BorderSide(
            color: scheme.primary.withValues(alpha: 0.48),
            width: 3,
          ),
        ),
      ),
      listBullet: bodyStyle.copyWith(color: scheme.onSurfaceVariant),
      listIndent: 20,
      blockSpacing: 8,
      tableHead: bodyStyle.copyWith(fontWeight: FontWeight.w600),
      tableBody: bodyStyle,
      tableBorder: TableBorder.all(
        color: scheme.outlineVariant.withValues(alpha: 0.65),
        width: 0.8,
        borderRadius: BorderRadius.circular(8),
      ),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      tableHeadAlign: TextAlign.left,
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
      ),
    );

    Widget content = fm.MarkdownBody(
      data: prepared,
      selectable: false,
      shrinkWrap: true,
      fitContent: false,
      softLineBreak: true,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      styleSheet: sheet,
      onTapLink: (label, href, title) {
        if (onTapLink != null) {
          onTapLink!(label, href, title);
          return;
        }
        if (href != null && href.isNotEmpty) {
          AgyScope.maybeRead(context)?.handleUriLink(href);
        }
      },
      builders: {
        'pre': _DshCodeBlockBuilder(replyActions: !secondary),
      },
    );

    if (streaming) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          content,
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: StreamingCursor(height: 16),
            ),
          ),
        ],
      );
    }

    if (selectable && SelectionContainer.maybeOf(context) == null) {
      content = SelectionArea(child: content);
    }

    return content;
  }
}

class _DshCodeBlockBuilder extends fm.MarkdownElementBuilder {
  _DshCodeBlockBuilder({required this.replyActions});

  final bool replyActions;

  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    String? language;
    if (element.children != null && element.children!.isNotEmpty) {
      final first = element.children!.first;
      if (first is md.Element && first.tag == 'code') {
        final cls = first.attributes['class'] ?? '';
        if (cls.startsWith('language-') && cls.length > 9) {
          language = cls.substring(9);
        }
      }
    }
    final code = element.textContent.replaceFirst(RegExp(r'\n+$'), '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: CodeBlock(
        code: code,
        language: language,
        replyActions: replyActions,
      ),
    );
  }
}
