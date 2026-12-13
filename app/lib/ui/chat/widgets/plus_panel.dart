// Adapted from DSH Go `plus_panel.dart` onto `AgyController` + Antigravity workspace actions.

import 'package:flutter/material.dart';

import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../../state/agy_controller.dart';
import '../../common/app_sheet.dart';
import '../../common/list_page_row.dart';
import '../../common/sheet_navigator.dart';
import '../../common/sheet_title_bar.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';

abstract final class PlusPanelMetrics {
  static const side = 16.0;
  static const gap = 8.0;
  static const square = 60.0;
}

/// The composer's ＋ panel: top action squares (附件 · 审查 · 文件 · 终端)
/// and `本对话` grouped card (模式 · 自动允许 · 插件 · 定时自动化 · 命令面板).
Future<void> showPlusPanel(
  BuildContext context, {
  VoidCallback? onOpenCommandPalette,
  VoidCallback? onOpenSettings,
}) {
  return showAppSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: SheetNavigator(
          root: (_) => _PlusRoot(
            onOpenCommandPalette: onOpenCommandPalette,
            onOpenSettings: onOpenSettings,
          ),
        ),
      ),
    ),
  );
}

class _PlusRoot extends StatelessWidget {
  const _PlusRoot({
    this.onOpenCommandPalette,
    this.onOpenSettings,
  });

  final VoidCallback? onOpenCommandPalette;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final modes = ctrl.meta.modes;
    final currentMode = modes.where((m) => m.id == ctrl.meta.currentMode).firstOrNull;
    final currentModeName = currentMode?.name ?? (ctrl.meta.currentMode.isNotEmpty ? ctrl.meta.currentMode : '默认');

    final tiles = [
      (
        icon: AppIcons.files,
        label: '文件/图片',
        tint: 0,
        onTap: () {
          Navigator.pop(context);
          ctrl.pickAttachments();
        },
      ),
      (
        icon: AppIcons.diff,
        label: 'Diff 审查',
        tint: 2,
        onTap: () {
          Navigator.pop(context);
          ctrl.openReviewInSidePanel();
        },
      ),
      (
        icon: AppIcons.folderOpen,
        label: '工作区',
        tint: 3,
        onTap: () {
          Navigator.pop(context);
          ctrl.openFilesInSidePanel();
        },
      ),
      (
        icon: AppIcons.terminal,
        label: '终端',
        tint: 4,
        onTap: () {
          Navigator.pop(context);
          ctrl.openTerminalInSidePanel();
        },
      ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(PlusPanelMetrics.side, 4, PlusPanelMetrics.side, 0),
          child: Row(
            spacing: PlusPanelMetrics.gap,
            children: [
              for (final t in tiles)
                Expanded(
                  child: PlusTile(
                    icon: t.icon,
                    label: t.label,
                    tint: t.tint,
                    onTap: t.onTap,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PlusPanelMetrics.side),
          child: SheetSectionLabel('本对话与工具'),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PlusPanelMetrics.side),
          child: SheetGroup(
            children: [
              if (modes.isNotEmpty)
                ListPageRow(
                  icon: AppIcons.modes,
                  title: '执行模式',
                  subtitle: currentModeName,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        currentModeName,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: DshColors.of(context).textTertiary),
                      ),
                      const SizedBox(width: 4),
                      Icon(AppIcons.disclosure, size: 18, color: DshColors.of(context).textTertiary),
                    ],
                  ),
                  onTap: () => SheetNavigator.of(context).push((_) => const _ModePickerPage()),
                ),
              ListPageRow(
                icon: AppIcons.autoApprove,
                title: '自动放行工具权限',
                subtitle: '开启后不再弹出权限确认卡（重连自动生效）',
                trailing: Switch(
                  value: ctrl.skipPermissions,
                  onChanged: (v) {
                    Feel.toggle(v);
                    ctrl.setSkipPermissions(v);
                  },
                ),
                onTap: () {
                  final next = !ctrl.skipPermissions;
                  Feel.toggle(next);
                  ctrl.setSkipPermissions(next);
                },
              ),
              ListPageRow(
                icon: AppIcons.plugin,
                title: '插件、Skill 与 MCP',
                subtitle: '${ctrl.customizations.plugins.where((p) => p.enabled).length} 个已启用插件',
                trailing: Icon(AppIcons.disclosure, size: 18, color: DshColors.of(context).textTertiary),
                onTap: () {
                  Navigator.pop(context);
                  ctrl.setActiveSurface(MainSurfaceKind.customizations);
                },
              ),
              ListPageRow(
                icon: AppIcons.scheduled,
                title: '定时自动化与调度',
                subtitle: ctrl.activeTimers.where((t) => !t.triggered).isNotEmpty
                    ? '${ctrl.activeTimers.where((t) => !t.triggered).length} 个进行中'
                    : '设定延时触发或 Cron 任务',
                trailing: Icon(AppIcons.disclosure, size: 18, color: DshColors.of(context).textTertiary),
                onTap: () {
                  Navigator.pop(context);
                  ctrl.setActiveSurface(MainSurfaceKind.automations);
                },
              ),
              if (onOpenCommandPalette != null)
                ListPageRow(
                  icon: AppIcons.search,
                  title: '命令面板',
                  subtitle: '快速搜索会话、文件、插件与命令',
                  trailing: Icon(AppIcons.disclosure, size: 18, color: DshColors.of(context).textTertiary),
                  onTap: () {
                    Navigator.pop(context);
                    onOpenCommandPalette!();
                  },
                ),
            ],
          ),
        ),
        if (onOpenSettings != null) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: PlusPanelMetrics.side),
            child: SheetGroup(
              children: [
                ListPageRow(
                  icon: AppIcons.settings,
                  title: '设置',
                  trailing: Icon(AppIcons.disclosure, size: 18, color: DshColors.of(context).textTertiary),
                  onTap: () {
                    Navigator.pop(context);
                    onOpenSettings!();
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

class PlusTile extends StatelessWidget {
  const PlusTile({
    super.key,
    required this.icon,
    required this.label,
    required this.tint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final bg = colors.identity[tint % colors.identity.length];
    final fg = colors.onIdentity[tint % colors.onIdentity.length];
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: AppShape.card,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: PlusPanelMetrics.square,
                height: PlusPanelMetrics.square,
                decoration: ShapeDecoration(color: bg, shape: Squircle.border(AppShape.lg)),
                child: Icon(icon, size: 26, color: fg),
              ),
              const SizedBox(height: 8),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModePickerPage extends StatelessWidget {
  const _ModePickerPage();

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetTitleBar('执行模式'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: PlusPanelMetrics.side),
          child: SheetGroup(
            children: [
              for (final m in ctrl.meta.modes)
                ListPageRow(
                  title: m.name,
                  subtitle: m.description.isNotEmpty ? m.description : m.id,
                  trailing: m.id == ctrl.meta.currentMode
                      ? Icon(AppIcons.selected, size: 22, color: theme.colorScheme.primary)
                      : Icon(AppIcons.disclosure, size: 18, color: dsh.textTertiary.withValues(alpha: 0.4)),
                  onTap: () {
                    Feel.tap();
                    ctrl.selectMode(m.id);
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}
