// Adapted from DSH Go `sessions_drawer.dart` onto `AgyController` +
// Antigravity subscription quota pill + workspace & extensions shortcuts.

import 'package:flutter/material.dart';

import '../../core_client.dart';
import '../../feel/feel.dart';
import '../../l10n/l10n.dart';
import '../../models/chat_models.dart';
import '../../state/agy_controller.dart';
import '../../theme/prism_theme.dart' show AgyBrandMark;
import '../chat/usage_sheet.dart';
import '../common/app_dialog.dart';
import '../common/empty_view.dart';
import '../common/pressable.dart';
import '../common/scroll_edge_fade.dart';
import '../common/search_capsule.dart';
import '../common/smooth_progress.dart';
import '../common/status_dot.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'drawer/session_tile.dart';

/// Current/selected row highlight shared with [SessionTile].
Color sessionSelectionColor(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.primary.withValues(alpha: scheme.brightness == Brightness.dark ? 0.18 : 0.09);
}

class SessionsDrawer extends StatefulWidget {
  const SessionsDrawer({
    super.key,
    required this.onClose,
    required this.onOpenSettings,
    required this.onOpenCommandPalette,
    this.isPersistentSidebar = false,
  });

  final VoidCallback onClose;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenCommandPalette;
  final bool isPersistentSidebar;

  @override
  State<SessionsDrawer> createState() => _SessionsDrawerState();
}

class _SessionsDrawerState extends State<SessionsDrawer> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickWorkspaceDialog(BuildContext context, AgyController ctrl) async {
    final pathCtrl = TextEditingController(text: ctrl.workspace);
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('切换工作区'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: pathCtrl,
              decoration: const InputDecoration(
                labelText: '工作区目录路径',
                hintText: '/sdcard/project',
              ),
            ),
            if (ctrl.projects.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('最近工作区', style: AppType.eyebrow(color: DshColors.of(ctx).textTertiary)),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in ctrl.projects)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(AppIcons.workspace, size: 18),
                        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(p.path, maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.pop(ctx, p.path),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, pathCtrl.text.trim()),
            child: const Text('切换'),
          ),
        ],
      ),
    );
    pathCtrl.dispose();
    if (selected != null && selected.isNotEmpty && selected != ctrl.workspace) {
      await ctrl.setWorkspace(selected);
    }
  }

  Map<String, List<SessionSummary>> _groupByDay(List<SessionSummary> items) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));
    final weekStart = todayStart.subtract(const Duration(days: 7));

    final groups = <String, List<SessionSummary>>{
      '今天': [],
      '昨天': [],
      '近 7 天': [],
      '更早': [],
    };
    for (final s in items) {
      final dt = DateTime.tryParse(s.updatedAt)?.toLocal();
      if (dt == null || !dt.isBefore(todayStart)) {
        groups['今天']!.add(s);
      } else if (!dt.isBefore(yesterdayStart)) {
        groups['昨天']!.add(s);
      } else if (!dt.isBefore(weekStart)) {
        groups['近 7 天']!.add(s);
      } else {
        groups['更早']!.add(s);
      }
    }
    groups.removeWhere((_, list) => list.isEmpty);
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final ctrl = AgyScope.of(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    final filtered = _query.trim().isEmpty
        ? ctrl.sessions
        : ctrl.sessions.where((s) {
            final q = _query.trim().toLowerCase();
            return s.title.toLowerCase().contains(q) || s.cwd.toLowerCase().contains(q);
          }).toList();
    final grouped = _groupByDay(filtered);

    return GlassSurface(
      tier: GlassTier.drawer,
      borderRadius: BorderRadius.zero,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, topPad + 10, 12, 8),
              child: Row(
                children: [
                  const AgyBrandMark(size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Antigravity',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.wordmark(size: 17, color: colors.onSurface),
                    ),
                  ),
                  IconButton(
                    icon: Icon(AppIcons.newChat, size: 21, color: colors.onSurface),
                    tooltip: l10n.commonNewChat,
                    onPressed: () {
                      Feel.tap();
                      ctrl.setActiveSurface(MainSurfaceKind.chat);
                      ctrl.newConversation();
                      if (!widget.isPersistentSidebar) widget.onClose();
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
              child: SearchCapsule(
                controller: _searchCtrl,
                hint: '搜索对话或工作区…',
                onChanged: (v) => setState(() => _query = v),
                onClear: () {
                  _searchCtrl.clear();
                  setState(() => _query = '');
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Pressable(
                onTap: () => _pickWorkspaceDialog(context, ctrl),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: ShapeDecoration(
                    color: colors.onSurface.withValues(alpha: 0.05),
                    shape: Squircle.border(AppShape.md),
                  ),
                  child: Row(
                    children: [
                      Icon(AppIcons.workspace, size: 16, color: colors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ctrl.shortWorkspaceName(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurface),
                        ),
                      ),
                      Icon(AppIcons.disclosure, size: 16, color: dsh.textTertiary),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: ScrollEdgeFade(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
                  children: [
                    DrawerEyebrow('拓展与自动化'),
                    _NavTile(
                      icon: AppIcons.plugin,
                      label: '插件、Skill 与 MCP',
                      selected: ctrl.activeSurface == MainSurfaceKind.customizations,
                      trailingText: '${ctrl.customizations.plugins.where((p) => p.enabled).length}',
                      onTap: () {
                        Feel.tap();
                        ctrl.setActiveSurface(MainSurfaceKind.customizations, customizationsTab: 1);
                        if (!widget.isPersistentSidebar) widget.onClose();
                      },
                    ),
                    _NavTile(
                      icon: AppIcons.scheduled,
                      label: '定时自动化',
                      selected: ctrl.activeSurface == MainSurfaceKind.automations,
                      trailingText: ctrl.activeTimers.where((t) => !t.triggered).isNotEmpty
                          ? '${ctrl.activeTimers.where((t) => !t.triggered).length}'
                          : null,
                      onTap: () {
                        Feel.tap();
                        ctrl.setActiveSurface(MainSurfaceKind.automations);
                        if (!widget.isPersistentSidebar) widget.onClose();
                      },
                    ),
                    _NavTile(
                      icon: AppIcons.command,
                      label: '命令面板',
                      onTap: () {
                        Feel.tap();
                        if (!widget.isPersistentSidebar) widget.onClose();
                        widget.onOpenCommandPalette();
                      },
                    ),
                    for (final app in ctrl.globalApps)
                      _NavTile(
                        icon: AppIcons.webApp,
                        label: app.labelFor('global'),
                        selected: ctrl.activeSurface == MainSurfaceKind.globalPlugin &&
                            ctrl.activeGlobalPlugin?.toolName == app.toolName,
                        onTap: () {
                          Feel.tap();
                          ctrl.setActiveSurface(MainSurfaceKind.globalPlugin, globalPlugin: app);
                          if (!widget.isPersistentSidebar) widget.onClose();
                        },
                      ),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
                        child: EmptyView(
                          icon: AppIcons.conversations,
                          title: _query.trim().isEmpty ? '暂无历史对话' : '未找到匹配的对话',
                        ),
                      )
                    else
                      for (final entry in grouped.entries) ...[
                        DrawerEyebrow(entry.key),
                        for (final s in entry.value)
                          SessionTile(
                            title: s.title.isNotEmpty ? s.title : '未命名对话',
                            running: ctrl.isStreaming && s.sessionId == ctrl.meta.sessionId,
                            current: ctrl.activeSurface == MainSurfaceKind.chat &&
                                s.sessionId == ctrl.meta.sessionId,
                            pending: (ctrl.pendingPermission != null && s.sessionId == ctrl.meta.sessionId)
                                ? PendingKind.approval
                                : null,
                            onTap: () {
                              Feel.tap();
                              ctrl.loadConversation(s);
                              if (!widget.isPersistentSidebar) widget.onClose();
                            },
                            onLongPress: () {},
                          ),
                      ],
                  ],
                ),
              ),
            ),
            Divider(height: 1, thickness: 0.5, color: colors.outlineVariant.withValues(alpha: 0.38)),
            Padding(
              padding: EdgeInsets.fromLTRB(10, 8, 10, bottomPad + 10),
              child: _DrawerSubscriptionFooter(
                ctrl: ctrl,
                onOpenUsage: () {
                  Feel.tap();
                  if (!widget.isPersistentSidebar) widget.onClose();
                  showUsageSheet(context);
                },
                onOpenSettings: () {
                  Feel.tap();
                  if (!widget.isPersistentSidebar) widget.onClose();
                  widget.onOpenSettings();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.trailingText,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Material(
        color: selected ? sessionSelectionColor(context) : Colors.transparent,
        shape: Squircle.border(AppShape.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: Squircle.border(AppShape.md),
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: selected ? colors.primary : dsh.textTertiary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurface,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (trailingText != null)
                    Text(
                      trailingText!,
                      style: AppType.tabular(theme.textTheme.labelSmall!.copyWith(color: dsh.textTertiary)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawerSubscriptionFooter extends StatelessWidget {
  const _DrawerSubscriptionFooter({
    required this.ctrl,
    required this.onOpenUsage,
    required this.onOpenSettings,
  });

  final AgyController ctrl;
  final VoidCallback onOpenUsage;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);

    final items = ctrl.quota;
    final withPct = items.where((i) => i.percent != null).toList();
    double? minPct;
    if (withPct.isNotEmpty) {
      minPct = withPct.map((i) => i.percent!).reduce((a, b) => a < b ? a : b).clamp(0.0, 100.0);
    }
    final pctFraction = minPct != null ? (minPct / 100.0).clamp(0.0, 1.0) : null;
    final tierLabel = ctrl.meta.tierName.isNotEmpty ? ctrl.meta.tierName : 'Antigravity 订阅';
    final quotaText = ctrl.compactQuotaSummary();

    return Row(
      children: [
        Expanded(
          child: Pressable(
            onTap: onOpenUsage,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: ShapeDecoration(
                color: colors.onSurface.withValues(alpha: 0.05),
                shape: Squircle.border(AppShape.md),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusDot(
                        tone: !ctrl.status.rootfsInstalled || !ctrl.status.agyInstalled
                            ? StatusTone.warn
                            : ctrl.status.sessionActive
                                ? StatusTone.ok
                                : StatusTone.busy,
                        size: 7,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tierLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (quotaText != null)
                        Text(
                          quotaText,
                          style: AppType.tabular(
                            theme.textTheme.labelSmall!.copyWith(
                              color: (minPct != null && minPct <= 15) ? dsh.warning : colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (pctFraction != null) ...[
                    const SizedBox(height: 5),
                    SmoothProgressBar(
                      value: pctFraction,
                      height: 3,
                      color: (minPct! <= 15) ? dsh.warning : colors.primary,
                      backgroundColor: colors.onSurface.withValues(alpha: 0.10),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          onPressed: onOpenSettings,
          tooltip: '设置',
          icon: Icon(AppIcons.settings, size: 21, color: colors.onSurfaceVariant),
        ),
      ],
    );
  }
}
