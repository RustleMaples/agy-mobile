import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';
import 'context_vial.dart';
import 'm3e_widgets.dart';

class DesktopComposer extends StatelessWidget {
  final TextEditingController promptCtrl;
  final FocusNode promptFocus;
  final ValueListenable<int> clockTick;
  final bool isStreaming;
  final String activePhaseLabel;
  final DateTime? phaseStartedAt;
  final List<PlanStep> steps;
  final bool hasActiveSteps;
  final List<ActiveScheduleTimer> activeTimers;
  final String? queuedPrompt;
  final bool hasDraftText;
  final String workspace;
  final GitReviewData? gitReview;
  final SessionMeta meta;
  final bool sessionActive;
  final int? usageUsed;
  final int? usageSize;
  final double? Function()? getLiveTokPerSec;
  final List<PendingAttachment> attachments;
  final List<AttachedAppContext> attachedAppContexts;
  final bool showSlashMenu;
  final String slashQuery;
  final List<StandaloneSkillInfo> enabledSkills;
  final bool showMentionMenu;
  final String mentionQuery;
  final List<WorkspaceFileEntry> mentionFiles;
  final List<SessionSummary> recentSessions;
  final List<StandaloneRuleInfo> rules;
  final List<StandaloneMcpInfo> mcpServers;
  final VoidCallback onSend;
  final VoidCallback onCancelTurn;
  final VoidCallback onQueuePrompt;
  final VoidCallback onSendQueuedNow;
  final VoidCallback onRecallQueued;
  final VoidCallback onOpenPlusMenu;
  final ValueChanged<int> onRemoveAttachment;
  final ValueChanged<int> onRemoveAppContext;
  final VoidCallback onOpenModelPicker;
  final VoidCallback onOpenContextVial;
  final ValueChanged<String> onSelectMode;
  final VoidCallback onOpenReview;
  final ValueChanged<String> onInsertSlashCommand;
  final ValueChanged<String> onInsertMention;
  final ValueChanged<String> onCancelTimer;
  final VoidCallback onOpenAutomations;
  final bool isHeroMode;
  final String? quotaPillLabel;
  final VoidCallback? onChangeWorkspace;
  final VoidCallback? onOpenCustomizations;

  const DesktopComposer({
    super.key,
    required this.promptCtrl,
    required this.promptFocus,
    required this.clockTick,
    required this.isStreaming,
    required this.activePhaseLabel,
    required this.phaseStartedAt,
    required this.steps,
    required this.hasActiveSteps,
    required this.activeTimers,
    required this.queuedPrompt,
    required this.hasDraftText,
    required this.workspace,
    required this.gitReview,
    required this.meta,
    required this.sessionActive,
    required this.usageUsed,
    required this.usageSize,
    this.getLiveTokPerSec,
    required this.attachments,
    required this.attachedAppContexts,
    required this.showSlashMenu,
    required this.slashQuery,
    required this.enabledSkills,
    required this.showMentionMenu,
    required this.mentionQuery,
    required this.mentionFiles,
    required this.recentSessions,
    required this.rules,
    required this.mcpServers,
    required this.onSend,
    required this.onCancelTurn,
    required this.onQueuePrompt,
    required this.onSendQueuedNow,
    required this.onRecallQueued,
    required this.onOpenPlusMenu,
    required this.onRemoveAttachment,
    required this.onRemoveAppContext,
    required this.onOpenModelPicker,
    required this.onOpenContextVial,
    required this.onSelectMode,
    required this.onOpenReview,
    required this.onInsertSlashCommand,
    required this.onInsertMention,
    required this.onCancelTimer,
    required this.onOpenAutomations,
    this.isHeroMode = false,
    this.quotaPillLabel,
    this.onChangeWorkspace,
    this.onOpenCustomizations,
  });

  String _shortWorkspace() {
    final t = workspace.trim();
    if (t.isEmpty || t == '/') return '/';
    final parts = t.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? t : parts.last;
  }

  String _compactModelName() {
    final raw = meta.models
            .where((m) => m.id == meta.currentModel)
            .map((m) => m.name)
            .firstOrNull ??
        meta.currentModel;
    if (raw.isEmpty) return 'Select Model';
    return raw;
  }

  String _activeModeName() {
    return meta.modes
            .where((m) => m.id == meta.currentMode)
            .map((m) => m.name)
            .firstOrNull ??
        (meta.currentMode.isNotEmpty ? meta.currentMode : 'Default');
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final git = gitReview;
    final hasGitFiles = git != null && git.isGitRepo && git.files.isNotEmpty;
    final branch = (git != null && git.branch.isNotEmpty) ? git.branch : '';

    return SafeArea(
      top: false,
      bottom: !isHeroMode,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Padding(
            padding: isHeroMode
                ? EdgeInsets.zero
                : const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Slash Command Menu (dynamic built-ins + enabled plugin/user skills)
                if (showSlashMenu) _buildSlashPopup(p),

                // 2. @ Mention Autocomplete Popup
                if (showMentionMenu) _buildMentionPopup(p),

                // 3. Attached MCP App Context Chips
                if (attachedAppContexts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: attachedAppContexts.asMap().entries.map((e) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: p.accent.withAlpha(26),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: p.accent.withAlpha(90)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.widgets_outlined,
                                  size: 13, color: p.accent),
                              const SizedBox(width: 5),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 220),
                                child: Text(
                                  e.value.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              GestureDetector(
                                onTap: () => onRemoveAppContext(e.key),
                                child: Icon(Icons.close_rounded,
                                    size: 13, color: p.accent),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                // 4. Compact Live Status / Steps / Timers / Queued Strip
                if (isStreaming ||
                    hasActiveSteps ||
                    activeTimers.isNotEmpty ||
                    (queuedPrompt != null && queuedPrompt!.trim().isNotEmpty))
                  _buildLiveStatusBar(p),

                // 5. Git Files Changed Bar (Desktop parity)
                if (hasGitFiles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Row(
                        children: [
                          Text(
                            '${git.files.length} files changed',
                            style:
                                TextStyle(color: p.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '+${git.totalAdded}',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              color: p.success,
                              fontSize: 11.5,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '-${git.totalDeleted}',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              color: p.danger,
                              fontSize: 11.5,
                            ),
                          ),
                          const Spacer(),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: onOpenReview,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.difference_outlined,
                                      size: 13, color: p.textSecondary),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Review',
                                    style: TextStyle(
                                        color: p.textPrimary, fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 5.5. Hero-mode Project Picker directly above card (matching Google ag2-hero)
                if (isHeroMode)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onChangeWorkspace,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.folder_outlined,
                                  size: 15, color: p.textSecondary),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _shortWorkspace(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (branch.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  branch,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                              const SizedBox(width: 3),
                              Icon(Icons.keyboard_arrow_down_rounded,
                                  size: 16, color: p.textMuted),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // 6. Google Antigravity Composer Card
                ListenableBuilder(
                  listenable: promptFocus,
                  builder: (_, child) {
                    final focused = promptFocus.hasFocus || isStreaming;
                    final isDark = p.brightness == Brightness.dark;
                    final radius = isHeroMode ? 20.0 : 18.0;
                    return Container(
                      decoration: BoxDecoration(
                        color: isDark ? p.surface : p.bg,
                        borderRadius: BorderRadius.circular(radius),
                        border: Border.all(
                          color: isStreaming
                              ? p.accent.withAlpha(140)
                              : (focused
                                  ? p.accent.withAlpha(isHeroMode ? 120 : 110)
                                  : p.border),
                        ),
                        boxShadow: [
                          if (!isDark)
                            BoxShadow(
                              color: const Color(0xFF202124)
                                  .withAlpha(isHeroMode ? 14 : 10),
                              blurRadius: isHeroMode ? 22 : 12,
                              offset: Offset(0, isHeroMode ? 6 : 2),
                            ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: child,
                    );
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Attachments Strip
                      if (attachments.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: attachments.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final att = entry.value;
                                return Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: p.surfaceElevated,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: p.borderEtched),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (att.isImage &&
                                          att.previewBytes != null)
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          child: Image.memory(
                                            att.previewBytes!,
                                            width: 18,
                                            height: 18,
                                            fit: BoxFit.cover,
                                          ),
                                        )
                                      else
                                        Icon(Icons.description_outlined,
                                            size: 14, color: p.accent),
                                      const SizedBox(width: 5),
                                      ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 130),
                                        child: Text(
                                          att.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      GestureDetector(
                                        onTap: () => onRemoveAttachment(idx),
                                        child: Icon(Icons.close_rounded,
                                            size: 13, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),

                      // Multiline Input Field
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                            16, isHeroMode ? 14 : 10, 16, 4),
                        child: TextField(
                          controller: promptCtrl,
                          focusNode: promptFocus,
                          minLines: isHeroMode ? 2 : 1,
                          maxLines: 6,
                          textInputAction: TextInputAction.newline,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 15,
                            height: 1.45,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 4),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: isStreaming
                                ? '生成中 · 输入内容可排队发送…'
                                : (sessionActive
                                    ? 'Ask anything, @ to mention, / for actions'
                                    : '请先在 Settings 启动 ACP 会话…'),
                            hintStyle: TextStyle(
                              color: p.placeholder,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),

                      // Bottom Toolbar Row: Left [+, Model v] | Right ALWAYS flush right [Ring, Mode v, Queue?, Send]
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Tooltip(
                                    message: '添加附件、@ 引用或 / 指令',
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: onOpenPlusMenu,
                                      child: SizedBox(
                                        width: 32,
                                        height: 32,
                                        child: Icon(Icons.add_rounded,
                                            size: 19, color: p.textSecondary),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Flexible(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: onOpenModelPicker,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 6),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                _compactModelName(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            Icon(
                                                Icons
                                                    .keyboard_arrow_down_rounded,
                                                size: 16,
                                                color: p.textMuted),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            ContextRingButton(
                              usedTokens: usageUsed,
                              maxTokens: usageSize,
                              onTap: onOpenContextVial,
                            ),
                            if (meta.modes.isNotEmpty) ...[
                              const SizedBox(width: 2),
                              PopupMenuButton<String>(
                                initialValue: meta.currentMode,
                                color: p.brightness == Brightness.dark
                                    ? p.surfaceElevated
                                    : p.bg,
                                onSelected: onSelectMode,
                                itemBuilder: (_) => meta.modes
                                    .map((m) => PopupMenuItem<String>(
                                          value: m.id,
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(m.name,
                                                  style: TextStyle(
                                                      color: p.textPrimary,
                                                      fontSize: 13)),
                                              if (m.description.isNotEmpty)
                                                Text(m.description,
                                                    style: TextStyle(
                                                        color: p.textMuted,
                                                        fontSize: 11)),
                                            ],
                                          ),
                                        ))
                                    .toList(),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 5),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.lock_outline_rounded,
                                          size: 13.5, color: p.textMuted),
                                      const SizedBox(width: 3),
                                      ConstrainedBox(
                                        constraints:
                                            const BoxConstraints(maxWidth: 56),
                                        child: Text(
                                          _activeModeName(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      Icon(Icons.keyboard_arrow_down_rounded,
                                          size: 14, color: p.textMuted),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (isStreaming && hasDraftText) ...[
                              const SizedBox(width: 6),
                              Tooltip(
                                message: '排队发送',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    onQueuePrompt();
                                  },
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: p.accent,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.schedule_send_rounded,
                                      size: 15,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 6),
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                if (isStreaming) {
                                  onCancelTurn();
                                } else {
                                  onSend();
                                }
                              },
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: isStreaming
                                      ? p.danger
                                      : ((hasDraftText || attachments.isNotEmpty)
                                          ? p.sendButtonBg
                                          : p.surfaceElevated),
                                  shape: BoxShape.circle,
                                  border: isStreaming ||
                                          hasDraftText ||
                                          attachments.isNotEmpty
                                      ? null
                                      : Border.all(color: p.borderEtched),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  isStreaming
                                      ? Icons.stop_rounded
                                      : Icons.arrow_upward_rounded,
                                  size: 17,
                                  color: isStreaming
                                      ? Colors.white
                                      : ((hasDraftText || attachments.isNotEmpty)
                                          ? p.sendButtonFg
                                          : p.textMuted),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Hero-mode integrated soft bottom tray (matching Google ag2-hero)
                      if (isHeroMode)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(
                            color: p.brightness == Brightness.dark
                                ? const Color(0xFF141519)
                                : const Color(0xFFF0F1F5),
                            border: Border(
                              top: BorderSide(color: p.borderEtched),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.laptop_mac_rounded,
                                  size: 13.5, color: p.textMuted),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  branch.isNotEmpty
                                      ? 'Local · $branch'
                                      : 'Local',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              if (quotaPillLabel != null &&
                                  quotaPillLabel!.isNotEmpty)
                                InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: onOpenContextVial,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    child: Text(
                                      quotaPillLabel!,
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        color: p.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                              if (onOpenCustomizations != null) ...[
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: onOpenCustomizations,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 2),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.extension_outlined,
                                            size: 13, color: p.textMuted),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Plugins',
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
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
  }

  Widget _buildLiveStatusBar(PrismPalette p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.borderEtched),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (queuedPrompt != null && queuedPrompt!.trim().isNotEmpty)
              Row(
                children: [
                  Icon(Icons.schedule_send_rounded, size: 13, color: p.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Queued: ${queuedPrompt!.trim()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                    ),
                  ),
                  TextButton(
                    onPressed: onSendQueuedNow,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Text('Send now', style: TextStyle(fontSize: 11)),
                  ),
                  TextButton(
                    onPressed: onRecallQueued,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Text('Recall', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            if (isStreaming || hasActiveSteps || activeTimers.isNotEmpty)
              Row(
                children: [
                  if (isStreaming) ...[
                    PulseDot(color: p.accent, pulse: true, size: 6),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        activePhaseLabel.isNotEmpty
                            ? activePhaseLabel
                            : 'Working…',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(color: p.textSecondary, fontSize: 11.5),
                      ),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: clockTick,
                      builder: (_, __, ___) {
                        final elapsed = phaseStartedAt != null
                            ? DateTime.now().difference(phaseStartedAt!)
                            : Duration.zero;
                        final spd = getLiveTokPerSec?.call();
                        final elapsedStr = formatElapsedShort(elapsed);
                        final text = (spd != null && spd > 0)
                            ? '~${spd >= 100 ? spd.round() : spd.toStringAsFixed(1)} tok/s · $elapsedStr'
                            : elapsedStr;
                        return Text(
                          text,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.textMuted,
                            fontSize: 11,
                          ),
                        );
                      },
                    ),
                  ] else if (hasActiveSteps) ...[
                    Icon(Icons.checklist_rounded, size: 14, color: p.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${steps.where((s) => s.status == 'done').length}/${steps.length} steps',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: p.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (activeTimers.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: onOpenAutomations,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '⏱ ${activeTimers.length}',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.accent,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlashPopup(PrismPalette p) {
    final q = slashQuery.toLowerCase();
    final items = <({String cmd, String desc, IconData icon})>[];
    for (final c in kSlashCommands) {
      if (c.command.toLowerCase().contains(q)) {
        items.add((cmd: c.command, desc: c.description, icon: c.icon));
      }
    }
    for (final sk in enabledSkills) {
      if (sk.disableSlashCommand) continue;
      final cmd = '/${sk.name}';
      if (cmd.toLowerCase().contains(q) &&
          !items.any((it) => it.cmd == cmd)) {
        items.add((
          cmd: cmd,
          desc: sk.description.isNotEmpty
              ? sk.description
              : (sk.pluginName.isNotEmpty ? sk.pluginName : sk.scope),
          icon: Icons.extension_outlined,
        ));
      }
    }
    if (items.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: items.length,
        itemBuilder: (_, i) {
          final it = items[i];
          return ListTile(
            dense: true,
            leading: Icon(it.icon, size: 16, color: p.accent),
            title: Text(
              it.cmd,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              it.desc,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textMuted, fontSize: 11.5),
            ),
            onTap: () => onInsertSlashCommand(it.cmd),
          );
        },
      ),
    );
  }

  Widget _buildMentionPopup(PrismPalette p) {
    final q = mentionQuery.toLowerCase();
    final rows = <({String label, String sub, String insert, IconData icon})>[];
    for (final f in mentionFiles.take(8)) {
      rows.add((
        label: f.name,
        sub: f.path,
        insert: '@${f.path} ',
        icon: f.isDir ? Icons.folder_outlined : Icons.description_outlined,
      ));
    }
    for (final s in recentSessions.where((s) =>
        q.isEmpty || s.title.toLowerCase().contains(q)).take(4)) {
      rows.add((
        label: s.title,
        sub: 'Conversation ${s.sessionId.substring(0, s.sessionId.length >= 8 ? 8 : s.sessionId.length)}',
        insert: '@conversation:${s.sessionId} ',
        icon: Icons.chat_bubble_outline_rounded,
      ));
    }
    for (final r in rules.where((r) =>
        q.isEmpty || r.name.toLowerCase().contains(q)).take(4)) {
      rows.add((
        label: r.name,
        sub: r.path,
        insert: '@${r.path} ',
        icon: Icons.gavel_rounded,
      ));
    }
    for (final m in mcpServers.where((m) =>
        q.isEmpty || m.name.toLowerCase().contains(q)).take(4)) {
      rows.add((
        label: m.name,
        sub: 'MCP Server',
        insert: '@mcp:${m.name} ',
        icon: Icons.dns_outlined,
      ));
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: rows.length,
        itemBuilder: (_, i) {
          final r = rows[i];
          return ListTile(
            dense: true,
            leading: Icon(r.icon, size: 16, color: p.accent),
            title: Text(
              r.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: p.textPrimary, fontSize: 12.5),
            ),
            subtitle: Text(
              r.sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.textMuted,
                fontSize: 11,
              ),
            ),
            onTap: () => onInsertMention(r.insert),
          );
        },
      ),
    );
  }
}
