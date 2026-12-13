import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../theme/prism_theme.dart';
import '../ui/chat/render/code_block.dart';

/// Lightbox viewer for embedded base64/memory images across workspace/artifacts.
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

/// Bridge builder preserved for workspace/plugin preview views (`side_panel.dart`,
/// `customizations_page.dart`), backed by DSH Go's highlighted `CodeBlock`.
class PrismCodeBlockBuilder extends MarkdownElementBuilder {
  final PrismPalette palette;
  final ValueChanged<String> onCopy;

  PrismCodeBlockBuilder({
    required this.palette,
    required this.onCopy,
  });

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
        replyActions: true,
      ),
    );
  }
}
