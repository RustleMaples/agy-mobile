import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';
import 'pixel_mascots.dart';

class StudioHome extends StatelessWidget {
  final EnvStatus status;
  final SessionMeta meta;
  final List<SessionSummary> sessions;
  final List<QuotaItem> quotaItems;
  final bool quotaLoading;
  final String? quotaError;
  final String workspace;
  final String gitBranch;
  final int installedPluginCount;
  final int? usageUsed;
  final int? usageSize;
  final int activeTimerCount;
  final bool useFlex;
  final bool showMascot;
  final PixelMascotStyle mascotStyle;
  final VoidCallback onRefreshQuota;
  final VoidCallback onOpenVial;
  final VoidCallback onOpenTimers;
  final VoidCallback onOpenModelPicker;
  final ValueChanged<String> onSelectStarterPrompt;
  final VoidCallback onOpenSettings;
  final VoidCallback? onOpenCustomizations;

  const StudioHome({
    super.key,
    required this.status,
    required this.meta,
    required this.sessions,
    required this.quotaItems,
    required this.quotaLoading,
    this.quotaError,
    required this.workspace,
    this.gitBranch = '',
    this.installedPluginCount = 0,
    required this.usageUsed,
    required this.usageSize,
    required this.activeTimerCount,
    required this.useFlex,
    this.showMascot = false,
    this.mascotStyle = PixelMascotStyle.bugdroid,
    required this.onRefreshQuota,
    required this.onOpenVial,
    required this.onOpenTimers,
    required this.onOpenModelPicker,
    required this.onSelectStarterPrompt,
    required this.onOpenSettings,
    this.onOpenCustomizations,
  });

  String _shortWorkspace(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? trimmed : parts.last;
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final active5h = quotaItems
            .where((q) => !q.disabled && q.window == '5h')
            .firstOrNull ??
        quotaItems.where((q) => !q.disabled).firstOrNull;
    final quotaPillLabel = (active5h != null && active5h.percent != null)
        ? '5h ${(active5h.percent! * 100).round()}%'
        : (quotaLoading ? 'Quota…' : 'Quota');

    final starters = [
      (
        icon: Icons.folder_outlined,
        title: 'Explore workspace',
        subtitle: 'Summarize architecture and key modules',
        prompt: '请帮我梳理并审查当前工作区的整体目录结构与核心模块',
      ),
      (
        icon: Icons.checklist_rounded,
        title: 'Plan & implement',
        subtitle: 'Draft an implementation plan with tracked steps',
        prompt: '/plan 请先调研代码，再用分步任务规划并执行接下来的改造',
      ),
      (
        icon: Icons.bug_report_outlined,
        title: 'Debug & fix',
        subtitle: 'Inspect build errors, logs, or bottlenecks',
        prompt: '请检查工作区内的日志或报错信息，定位根因并修复',
      ),
      (
        icon: Icons.extension_outlined,
        title: status.sessionActive ? 'Check environment' : 'Setup & ACP',
        subtitle: status.sessionActive
            ? 'Inspect git status, tests, and toolchain'
            : 'Open Settings to mount Ubuntu Chroot and start ACP',
        prompt: '检查当前 git 状态与工具链可用性',
      ),
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (showMascot) ...[
                    PixelMascot(
                      style: mascotStyle,
                      mood: MascotMood.idle,
                      scale: 1.1,
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    const AgyBrandMark(size: 28),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    status.sessionActive
                        ? 'What would you like to work on?'
                        : 'Ready to connect ACP',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    status.sessionActive
                        ? '${_shortWorkspace(workspace)}${gitBranch.isNotEmpty ? ' · $gitBranch' : ''}'
                        : 'Configure Ubuntu Chroot & sign in via Settings',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: p.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Minimal monochrome telemetry pills
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DesktopHomePill(
                    leading: PulseDot(
                      color: status.sessionActive ? p.success : p.warning,
                      pulse: status.sessionActive,
                      size: 6,
                    ),
                    label: status.sessionActive ? 'ACP Connected' : 'Setup ACP',
                    onTap: onOpenSettings,
                  ),
                  _DesktopHomePill(
                    leading:
                        Icon(Icons.speed_rounded, size: 13, color: p.textMuted),
                    label: quotaPillLabel,
                    onTap: onOpenVial,
                  ),
                  if (onOpenCustomizations != null)
                    _DesktopHomePill(
                      leading: Icon(Icons.extension_outlined,
                          size: 13, color: p.textMuted),
                      label: installedPluginCount > 0
                          ? 'Plugins ($installedPluginCount)'
                          : 'Customizations',
                      onTap: onOpenCustomizations!,
                    ),
                  if (activeTimerCount > 0)
                    _DesktopHomePill(
                      leading: Icon(Icons.schedule_rounded,
                          size: 13, color: p.accent),
                      label: 'Automations ($activeTimerCount)',
                      onTap: onOpenTimers,
                    ),
                ],
              ),
              const SizedBox(height: 22),

              // Clean 2x2 Desktop Starter Rows
              LayoutBuilder(
                builder: (ctx, c) {
                  final twoCols = c.maxWidth >= 480;
                  final itemW =
                      twoCols ? (c.maxWidth - 10) / 2 : c.maxWidth;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: starters.map((s) {
                      return SizedBox(
                        width: itemW,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            if (!status.sessionActive &&
                                s.title == 'Setup & ACP') {
                              onOpenSettings();
                              return;
                            }
                            onSelectStarterPrompt(s.prompt);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: p.borderEtched),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(s.icon,
                                        size: 15, color: p.textSecondary),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        s.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  s.subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopHomePill extends StatelessWidget {
  final Widget leading;
  final String label;
  final VoidCallback onTap;

  const _DesktopHomePill({
    required this.leading,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: p.borderEtched),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(color: p.textSecondary, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}
