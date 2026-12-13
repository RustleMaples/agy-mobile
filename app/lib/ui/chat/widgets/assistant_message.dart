// Adapted from DSH Go `assistant_message.dart` onto `ChatMessage` + `AgyController` + MCP Apps.
// Enforces user rules: ThinkingPill and ToolRow NEVER merged; failed tools calm;
// per-message MessageSelection; TurnFootnote shows Cache Hit Rate % and Output tok/s.

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../models/chat_models.dart';
import '../../../models/plugin_models.dart';
import '../../../state/agy_controller.dart';
import '../../../widgets/mcp_app_webview.dart';
import '../../common/typing_indicator.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../render/markdown_body.dart';
import 'message_actions.dart';
import 'message_selection.dart';
import 'thinking_pill.dart';
import 'tool_row.dart';
import 'turn_footnote.dart';

class AssistantMessage extends StatelessWidget {
  const AssistantMessage({
    super.key,
    required this.message,
    this.showActions = true,
    this.onQuote,
    this.onOpenUsage,
  });

  final ChatMessage message;
  final bool showActions;
  final ValueChanged<String>? onQuote;
  final VoidCallback? onOpenUsage;

  Future<void> _openMenu(BuildContext context) async {
    final text = message.text;
    if (text.trim().isEmpty) return;
    final action = await showMessageMenu(
      context,
      text: text,
      markdown: true,
      actions: [
        MessageAction.copy,
        MessageAction.selectText,
        if (onQuote != null) MessageAction.quote,
      ],
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case MessageAction.copy:
        await copyMessage(context, text);
      case MessageAction.selectText:
        await showSelectTextSheet(context, text, markdown: true, onQuote: onQuote);
      case MessageAction.quote:
        onQuote?.call(text);
      case MessageAction.edit || MessageAction.regenerate || MessageAction.branch:
        break;
    }
  }

  List<({ToolCallItem tool, McpAppTool app})> _matchMcpApps(
    List<McpAppTool> mcpApps,
    List<ToolCallItem> toolCalls,
  ) {
    if (mcpApps.isEmpty || toolCalls.isEmpty) return const [];
    final matched = <({ToolCallItem tool, McpAppTool app})>[];
    final seen = <String>{};
    for (final t in toolCalls) {
      final hay = '${t.title} ${t.id} ${t.kind ?? ''}'.toLowerCase();
      for (final app in mcpApps) {
        final tn = app.toolName.toLowerCase();
        if (tn.isNotEmpty && hay.contains(tn)) {
          final key = '${app.serverKey}:$tn:${t.id}';
          if (seen.add(key)) {
            matched.add((tool: t, app: app));
          }
        }
      }
    }
    return matched;
  }

  Map<String, dynamic>? _tryDecodeMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final d = jsonDecode(raw);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return null;
  }

  Map<String, dynamic>? _tryDecodeResult(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final d = jsonDecode(raw);
      if (d is Map) return Map<String, dynamic>.from(d);
    } catch (_) {}
    return {
      'content': [
        {'type': 'text', 'text': raw},
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final m = message;
    final hasThought = m.thought.trim().isNotEmpty;
    final hasTools = m.toolCalls.isNotEmpty;
    final hasText = m.text.trim().isNotEmpty;
    final thinkingActive = m.isStreaming && !hasText && !hasTools;
    final matchedApps = _matchMcpApps(ctrl.mcpApps, m.toolCalls);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasThought)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: ThinkingPill(
              reasoning: m.thought,
              active: thinkingActive,
              streaming: m.isStreaming,
            ),
          ),
        if (hasTools)
          for (final t in m.toolCalls)
            ToolRow(
              key: ValueKey(t.id),
              tool: t,
            ),
        for (final match in matchedApps)
          if (match.app.hasAuxPane)
            _AuxPanePill(
              app: match.app,
              onTap: () => ctrl.openMcpAppInSidePanel(match.app),
            )
          else if (match.app.isInlineEligible)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: McpAppWebView(
                client: ctrl.client,
                tool: match.app,
                mode: McpAppSurfaceMode.inline,
                initialArgs: _tryDecodeMap(match.tool.rawInputPreview),
                initialResult: _tryDecodeResult(match.tool.rawOutputPreview),
                onSendMessage: (txt, {bool startNew = false}) async {
                  if (startNew) {
                    await ctrl.newConversation();
                  }
                  await ctrl.sendPrompt(txt);
                },
                onUpdateModelContext: (label, txt) => ctrl.updateModelContext(label, txt),
                onOpenUrl: ctrl.handleUriLink,
                onOpenFileUri: ctrl.handleUriLink,
                onOpenInSidePanel: () => ctrl.openMcpAppInSidePanel(match.app),
              ),
            ),
        if (m.isStreaming && !hasText && !hasThought && !hasTools)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TypingIndicator(),
            ),
          ),
        if (hasText) ...[
          if (hasThought || hasTools) const SizedBox(height: 4),
          GestureDetector(
            onLongPress: m.isStreaming ? null : () => _openMenu(context),
            child: MessageSelection(
              text: m.text,
              onQuote: m.isStreaming ? null : onQuote,
              onMore: m.isStreaming ? null : () => _openMenu(context),
              child: MarkdownBody(
                text: m.text,
                streaming: m.isStreaming,
                selectable: false,
              ),
            ),
          ),
        ],
        if (showActions && !m.isStreaming && (hasText || hasTools))
          ReplyActionRow(
            text: () => m.text,
            onQuote: onQuote != null && hasText ? () => onQuote!(m.text) : null,
            onMore: hasText ? () => _openMenu(context) : null,
            trailing: TurnFootnote(
              message: m,
              onTap: onOpenUsage,
            ),
          ),
      ],
    );
  }
}

class _AuxPanePill extends StatelessWidget {
  const _AuxPanePill({required this.app, required this.onTap});

  final McpAppTool app;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ActionChip(
          avatar: Icon(AppIcons.plugin, size: 16, color: theme.colorScheme.primary),
          label: Text(app.labelFor('aux_pane')),
          side: BorderSide(color: dsh.codeWellBorder, width: 0.5),
          onPressed: onTap,
        ),
      ),
    );
  }
}
