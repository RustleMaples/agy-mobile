import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';

class MessageBubble extends StatefulWidget {
  final ChatMessage message;
  final ValueChanged<ToolCallItem> onInspectTool;

  const MessageBubble({
    super.key,
    required this.message,
    required this.onInspectTool,
  });

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  bool _thoughtExpanded = false;

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final m = widget.message;
    final isUser = m.role == 'user';

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: isUser ? _buildUserCard(p, m) : _buildAgentCard(p, m),
      ),
    );
  }

  Widget _buildUserCard(PrismPalette p, ChatMessage m) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: p.accent.withAlpha(28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.accent.withAlpha(80)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m.imageCount > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.image_outlined, size: 14, color: p.accent),
                      const SizedBox(width: 5),
                      Text(
                        '${m.imageCount} image${m.imageCount > 1 ? 's' : ''} attached',
                        style: TextStyle(color: p.accent, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              SelectableText(
                m.text.isEmpty ? '(empty prompt)' : m.text,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAgentCard(PrismPalette p, ChatMessage m) {
    final mdStyle = MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
      p: TextStyle(color: p.textPrimary, fontSize: 14.2, height: 1.5),
      code: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 12.5,
        color: p.accent,
        backgroundColor: p.surfaceElevated,
      ),
      codeblockDecoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.border),
      ),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: p.accent, width: 3)),
        color: p.surfaceElevated.withAlpha(120),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [p.accent, p.accentSecondary]),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(Icons.auto_awesome, color: Colors.white, size: 12),
              ),
              const SizedBox(width: 8),
              Text(
                'Antigravity',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (m.isStreaming) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.accent.withAlpha(28),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'streaming',
                    style: TextStyle(color: p.accent, fontSize: 10.5),
                  ),
                ),
              ],
              const Spacer(),
              if (m.text.isNotEmpty)
                IconButton(
                  icon: Icon(Icons.copy_rounded, size: 15, color: p.textSecondary),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Copy response',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: m.text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied to clipboard'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                ),
            ],
          ),
          if (m.thought.isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _thoughtExpanded = !_thoughtExpanded),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.psychology_outlined, size: 14, color: p.accentSecondary),
                        const SizedBox(width: 6),
                        Text(
                          'Thinking (${m.thought.length} chars)',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          _thoughtExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: p.textSecondary,
                        ),
                      ],
                    ),
                    if (_thoughtExpanded) ...[
                      const SizedBox(height: 6),
                      SelectableText(
                        m.thought,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (m.toolCalls.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: m.toolCalls.map((t) {
                final color = t.isCompleted
                    ? p.success
                    : (t.isFailed ? p.danger : p.accent);
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onInspectTool(t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: color.withAlpha(90)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(t.icon, size: 13, color: color),
                        const SizedBox(width: 5),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: Text(
                            t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.textPrimary, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          if (m.text.isNotEmpty) ...[
            const SizedBox(height: 10),
            MarkdownBody(
              data: m.text,
              selectable: true,
              styleSheet: mdStyle,
            ),
          ] else if (m.isStreaming && m.toolCalls.isEmpty && m.thought.isEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Working...',
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
          ],
        ],
      ),
    );
  }
}

void showToolInspectSheet(BuildContext context, ToolCallItem tool) {
  final p = PrismPalette.of(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(tool.icon, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tool.title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    tool.status,
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ],
              ),
              if (tool.rawInputPreview != null && tool.rawInputPreview!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Input', style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: SelectableText(
                    tool.rawInputPreview!,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11.5,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
              if (tool.rawOutputPreview != null && tool.rawOutputPreview!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Output', style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: SelectableText(
                    tool.rawOutputPreview!,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11.5,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
