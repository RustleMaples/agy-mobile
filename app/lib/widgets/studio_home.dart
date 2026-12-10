import 'package:flutter/material.dart';

import '../core_client.dart';
import '../theme/prism_theme.dart';

/// Official Google Antigravity centered Hero home (`ag2-hero.jpg`).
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
  final Widget composer;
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
    required this.composer,
    required this.onRefreshQuota,
    required this.onOpenVial,
    required this.onOpenTimers,
    required this.onOpenModelPicker,
    required this.onSelectStarterPrompt,
    required this.onOpenSettings,
    this.onOpenCustomizations,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;

    const starters = [
      (
        icon: Icons.folder_outlined,
        label: 'Explore workspace',
        prompt: '请帮我梳理并审查当前工作区的整体目录结构与核心模块',
      ),
      (
        icon: Icons.checklist_rounded,
        label: 'Plan & implement',
        prompt: '/plan 请先调研代码，再用分步任务规划并执行接下来的改造',
      ),
      (
        icon: Icons.bug_report_outlined,
        label: 'Debug & fix',
        prompt: '请检查工作区内的日志或报错信息，定位根因并修复',
      ),
    ];

    return Container(
      color: isDark ? p.bg : const Color(0xFFF8F9FC),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Subtle minimalist Google Antigravity identity
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const AgyBrandMark(size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Antigravity',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),

                if (!status.sessionActive)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? p.surface : p.bg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 16, color: p.accent),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '需要先在设置中配置 Ubuntu Chroot 并启动 ACP',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: onOpenSettings,
                              style: ElevatedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                              ),
                              child: const Text('打开设置',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Centered Hero Composer Box
                composer,

                const SizedBox(height: 16),

                // Subtle single-line Google suggestion pills
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: starters.map((s) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => onSelectStarterPrompt(s.prompt),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: isDark ? p.surface : p.bg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.borderEtched),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(s.icon, size: 14, color: p.textMuted),
                            const SizedBox(width: 6),
                            Text(
                              s.label,
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
