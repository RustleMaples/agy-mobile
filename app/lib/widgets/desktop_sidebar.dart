import 'dart:async';

import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

enum MainSurfaceKind {
  chat,
  customizations,
  automations,
  globalPlugin,
}

class DesktopSidebar extends StatefulWidget {
  final EnvStatus status;
  final SessionMeta meta;
  final List<SessionSummary> sessions;
  final List<ProjectInfo> projects;
  final List<McpAppTool> globalPluginApps;
  final MainSurfaceKind activeSurface;
  final String? activeGlobalAppKey;
  final bool loadingSessions;
  final bool isDrawer;
  final List<ActiveScheduleTimer> activeTimers;
  final String? quotaBadgeText;
  final VoidCallback onNewConversation;
  final VoidCallback onOpenAutomations;
  final VoidCallback onOpenCustomizations;
  final VoidCallback onRefreshSessions;
  final ValueChanged<SessionSummary> onSelectSession;
  final ValueChanged<String> onSelectProject;
  final VoidCallback onAddOrSwitchWorkspace;
  final ValueChanged<McpAppTool> onOpenGlobalPlugin;
  final VoidCallback onOpenQuota;
  final VoidCallback onOpenSettings;
  final ValueChanged<String> onCancelTimer;
  final VoidCallback? onToggleCollapse;

  const DesktopSidebar({
    super.key,
    required this.status,
    required this.meta,
    required this.sessions,
    required this.projects,
    required this.globalPluginApps,
    required this.activeSurface,
    this.activeGlobalAppKey,
    required this.loadingSessions,
    this.isDrawer = false,
    required this.activeTimers,
    this.quotaBadgeText,
    required this.onNewConversation,
    required this.onOpenAutomations,
    required this.onOpenCustomizations,
    required this.onRefreshSessions,
    required this.onSelectSession,
    required this.onSelectProject,
    required this.onAddOrSwitchWorkspace,
    required this.onOpenGlobalPlugin,
    required this.onOpenQuota,
    required this.onOpenSettings,
    required this.onCancelTimer,
    this.onToggleCollapse,
  });

  @override
  State<DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<DesktopSidebar> {
  String _filterQuery = '';
  bool _filterOpen = false;
  final Set<String> _collapsedProjects = {};
  Timer? _countdownTicker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant DesktopSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  void _syncTicker() {
    if (widget.activeTimers.isNotEmpty && _countdownTicker == null) {
      _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (widget.activeTimers.isEmpty && _countdownTicker != null) {
      _countdownTicker?.cancel();
      _countdownTicker = null;
    }
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }

  String _shortName(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t == '/') return '/';
    final parts = t.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? t : parts.last;
  }

  String _normPath(String p) {
    final trimmed = p.trim();
    if (trimmed.length > 1 && trimmed.endsWith('/')) {
      return trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final activeWs = _normPath(
      widget.meta.workspace.isNotEmpty
          ? widget.meta.workspace
          : widget.status.workspace,
    );

    final q = _filterQuery.trim().toLowerCase();
    final filteredSessions = q.isEmpty
        ? widget.sessions
        : widget.sessions
            .where((s) =>
                s.title.toLowerCase().contains(q) ||
                s.sessionId.toLowerCase().contains(q) ||
                s.cwd.toLowerCase().contains(q))
            .toList();

    // Build project list ensuring active workspace is always first
    final projectMap = <String, ProjectInfo>{};
    projectMap[activeWs] = ProjectInfo(
      id: _shortName(activeWs),
      name: _shortName(activeWs),
      path: activeWs,
    );
    for (final pr in widget.projects) {
      final np = _normPath(pr.path);
      if (np.isNotEmpty && !projectMap.containsKey(np)) {
        projectMap[np] = ProjectInfo(
          id: pr.id,
          name: pr.name.isNotEmpty ? pr.name : _shortName(np),
          path: np,
        );
      }
    }

    final Map<String, List<SessionSummary>> grouped = {
      for (final k in projectMap.keys) k: <SessionSummary>[],
    };
    final List<SessionSummary> otherSessions = [];

    for (final s in filteredSessions) {
      final scwd = _normPath(s.cwd);
      if (grouped.containsKey(scwd)) {
        grouped[scwd]!.add(s);
      } else if (scwd.isEmpty && grouped.containsKey(activeWs)) {
        grouped[activeWs]!.add(s);
      } else {
        otherSessions.add(s);
      }
    }

    return Container(
      width: widget.isDrawer ? 284 : 248,
      decoration: BoxDecoration(
        color: p.sidebar,
        border: Border(right: BorderSide(color: p.borderEtched, width: 1)),
      ),
      child: SafeArea(
        top: true,
        bottom: true,
        left: false,
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Compact Brand Header when in drawer or narrow mode
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
              child: Row(
                children: [
                  const AgyBrandMark(size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Antigravity',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ),
                  _SmallIconBtn(
                    icon: Icons.refresh_rounded,
                    tooltip: '刷新会话与项目',
                    onTap: widget.loadingSessions
                        ? null
                        : widget.onRefreshSessions,
                  ),
                  if (widget.isDrawer)
                    _SmallIconBtn(
                      icon: Icons.close_rounded,
                      tooltip: '关闭侧栏',
                      onTap: () => Navigator.of(context).maybePop(),
                    )
                  else if (widget.onToggleCollapse != null)
                    _SmallIconBtn(
                      icon: Icons.keyboard_double_arrow_left_rounded,
                      tooltip: '收起侧边栏',
                      onTap: widget.onToggleCollapse,
                    ),
                ],
              ),
            ),

            // Outlined + New Conversation Button
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: widget.onNewConversation,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.add_rounded, size: 17, color: p.textPrimary),
                      const SizedBox(width: 9),
                      Text(
                        'New Conversation',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Automations & Customizations Navigation Rows
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                children: [
                  _NavItemRow(
                    icon: Icons.schedule_rounded,
                    label: 'Automations',
                    active: widget.activeSurface == MainSurfaceKind.automations,
                    badgeCount: widget.activeTimers.length,
                    onTap: widget.onOpenAutomations,
                  ),
                  const SizedBox(height: 2),
                  _NavItemRow(
                    icon: Icons.work_outline_rounded,
                    label: 'Customizations',
                    active:
                        widget.activeSurface == MainSurfaceKind.customizations,
                    onTap: widget.onOpenCustomizations,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Projects Header
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Projects',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  _SmallIconBtn(
                    icon: Icons.filter_list_rounded,
                    tooltip: '筛选对话',
                    active: _filterOpen,
                    onTap: () => setState(() {
                      _filterOpen = !_filterOpen;
                      if (!_filterOpen) _filterQuery = '';
                    }),
                  ),
                  _SmallIconBtn(
                    icon: Icons.create_new_folder_outlined,
                    tooltip: '添加或切换工作区',
                    onTap: widget.onAddOrSwitchWorkspace,
                  ),
                ],
              ),
            ),

            if (_filterOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    onChanged: (v) => setState(() => _filterQuery = v),
                    style: TextStyle(color: p.textPrimary, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Filter conversations…',
                      hintStyle: TextStyle(color: p.placeholder, fontSize: 12),
                      prefixIcon: Icon(Icons.search_rounded,
                          size: 14, color: p.textMuted),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    ),
                  ),
                ),
              ),

            // Scrollable Projects + Conversations + Plugins List
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
                children: [
                  for (final proj in projectMap.values) ...[
                    _ProjectRow(
                      name: proj.name,
                      isActiveWorkspace: proj.path == activeWs,
                      collapsed: _collapsedProjects.contains(proj.path),
                      onTap: () {
                        if (proj.path != activeWs) {
                          widget.onSelectProject(proj.path);
                        } else {
                          setState(() {
                            if (_collapsedProjects.contains(proj.path)) {
                              _collapsedProjects.remove(proj.path);
                            } else {
                              _collapsedProjects.add(proj.path);
                            }
                          });
                        }
                      },
                      onToggleExpand: () => setState(() {
                        if (_collapsedProjects.contains(proj.path)) {
                          _collapsedProjects.remove(proj.path);
                        } else {
                          _collapsedProjects.add(proj.path);
                        }
                      }),
                    ),
                    if (!_collapsedProjects.contains(proj.path))
                      ...grouped[proj.path]!.map(
                        (s) => _SessionRow(
                          session: s,
                          active: widget.activeSurface == MainSurfaceKind.chat &&
                              s.sessionId == widget.meta.sessionId,
                          onTap: () => widget.onSelectSession(s),
                        ),
                      ),
                  ],
                  if (otherSessions.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _ProjectRow(
                      name: 'Other Sessions (${otherSessions.length})',
                      isActiveWorkspace: false,
                      collapsed: _collapsedProjects.contains('__other__'),
                      icon: Icons.history_rounded,
                      onTap: () => setState(() {
                        if (_collapsedProjects.contains('__other__')) {
                          _collapsedProjects.remove('__other__');
                        } else {
                          _collapsedProjects.add('__other__');
                        }
                      }),
                      onToggleExpand: () => setState(() {
                        if (_collapsedProjects.contains('__other__')) {
                          _collapsedProjects.remove('__other__');
                        } else {
                          _collapsedProjects.add('__other__');
                        }
                      }),
                    ),
                    if (!_collapsedProjects.contains('__other__'))
                      ...otherSessions.map(
                        (s) => _SessionRow(
                          session: s,
                          active: widget.activeSurface == MainSurfaceKind.chat &&
                              s.sessionId == widget.meta.sessionId,
                          onTap: () => widget.onSelectSession(s),
                        ),
                      ),
                  ],
                  if (widget.sessions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                      child: Text(
                        widget.status.sessionActive
                            ? 'No conversations yet'
                            : 'Start ACP to load conversations',
                        style: TextStyle(color: p.placeholder, fontSize: 11.5),
                      ),
                    ),

                  // Global Plugins Section (when enabled plugins expose global UI entrypoints)
                  if (widget.globalPluginApps.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 0, 6, 4),
                      child: Text(
                        'Plugins',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    for (final app in widget.globalPluginApps)
                      _GlobalPluginRow(
                        label: app.labelFor('global'),
                        active: widget.activeSurface ==
                                MainSurfaceKind.globalPlugin &&
                            widget.activeGlobalAppKey ==
                                '${app.serverKey}:${app.toolName}',
                        onTap: () => widget.onOpenGlobalPlugin(app),
                      ),
                  ],
                ],
              ),
            ),

            // Bottom Pinned Footer: Settings + ACP & Quota Pill
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.borderEtched)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: widget.onOpenSettings,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 7),
                        child: Row(
                          children: [
                            Icon(Icons.settings_outlined,
                                size: 16, color: p.textSecondary),
                            const SizedBox(width: 8),
                            Text(
                              'Settings',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: widget.onOpenQuota,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PulseDot(
                            color: widget.status.sessionActive
                                ? p.success
                                : (widget.status.agyInstalled
                                    ? p.warning
                                    : p.placeholder),
                            pulse: widget.status.sessionActive,
                            size: 6,
                          ),
                          if (widget.quotaBadgeText != null &&
                              widget.quotaBadgeText!.isNotEmpty) ...[
                            const SizedBox(width: 5),
                            Text(
                              widget.quotaBadgeText!,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                color: p.textSecondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SmallIconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;

  const _SmallIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: active ? p.surfaceElevated : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 15,
            color: active ? p.textPrimary : p.textMuted,
          ),
        ),
      ),
    );
  }
}

class _NavItemRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavItemRow({
    required this.icon,
    required this.label,
    required this.active,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isLight = p.brightness == Brightness.light;
    final activeBg = isLight ? p.selectionWash : p.surfaceElevated;
    final activeFg = isLight ? p.accent : p.textPrimary;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: active && !isLight ? Border.all(color: p.borderEtched) : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? activeFg : p.textSecondary,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: active ? activeFg : p.textSecondary,
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (badgeCount > 0)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: p.accent.withAlpha(32),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$badgeCount',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  final String name;
  final bool isActiveWorkspace;
  final bool collapsed;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onToggleExpand;

  const _ProjectRow({
    required this.name,
    required this.isActiveWorkspace,
    required this.collapsed,
    this.icon = Icons.folder_outlined,
    required this.onTap,
    required this.onToggleExpand,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            Icon(
              icon,
              size: 15,
              color: isActiveWorkspace ? p.textPrimary : p.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isActiveWorkspace ? p.textPrimary : p.textSecondary,
                  fontSize: 13,
                  fontWeight:
                      isActiveWorkspace ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            GestureDetector(
              onTap: onToggleExpand,
              child: Icon(
                collapsed
                    ? Icons.keyboard_arrow_right_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 15,
                color: p.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  final SessionSummary session;
  final bool active;
  final VoidCallback onTap;

  const _SessionRow({
    required this.session,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isLight = p.brightness == Brightness.light;
    final activeBg = isLight ? p.selectionWash : p.surfaceElevated;
    final activeFg = isLight ? p.accent : p.textPrimary;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(left: 8, bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 13.5,
              color: active ? activeFg : p.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                session.title.isNotEmpty ? session.title : session.sessionId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? activeFg : p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlobalPluginRow extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _GlobalPluginRow({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isLight = p.brightness == Brightness.light;
    final activeBg = isLight ? p.selectionWash : p.surfaceElevated;
    final activeFg = isLight ? p.accent : p.textPrimary;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: p.accent.withAlpha(24),
                borderRadius: BorderRadius.circular(5),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.widgets_outlined, size: 12, color: p.accent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? activeFg : p.textSecondary,
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
