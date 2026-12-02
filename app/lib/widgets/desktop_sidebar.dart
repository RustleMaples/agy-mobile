import 'dart:async';

import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

class DesktopSidebar extends StatefulWidget {
  final EnvStatus status;
  final SessionMeta meta;
  final List<SessionSummary> sessions;
  final bool loadingSessions;
  final bool collapsed;
  final bool isDrawer;
  final List<ActiveScheduleTimer> activeTimers;
  final String? quotaBadgeText;
  final VoidCallback onNewConversation;
  final VoidCallback onRefreshSessions;
  final ValueChanged<SessionSummary> onSelectSession;
  final VoidCallback onChangeWorkspace;
  final VoidCallback onOpenTimers;
  final VoidCallback onOpenQuota;
  final VoidCallback onOpenSettings;
  final ValueChanged<String> onCancelTimer;
  final VoidCallback? onToggleCollapse;

  const DesktopSidebar({
    super.key,
    required this.status,
    required this.meta,
    required this.sessions,
    required this.loadingSessions,
    this.collapsed = false,
    this.isDrawer = false,
    required this.activeTimers,
    this.quotaBadgeText,
    required this.onNewConversation,
    required this.onRefreshSessions,
    required this.onSelectSession,
    required this.onChangeWorkspace,
    required this.onOpenTimers,
    required this.onOpenQuota,
    required this.onOpenSettings,
    required this.onCancelTimer,
    this.onToggleCollapse,
  });

  @override
  State<DesktopSidebar> createState() => _DesktopSidebarState();
}

sealed class _SidebarEntry {
  const _SidebarEntry();
}

class _GroupHeaderEntry extends _SidebarEntry {
  final String label;
  const _GroupHeaderEntry(this.label);
}

class _SessionEntry extends _SidebarEntry {
  final SessionSummary session;
  const _SessionEntry(this.session);
}

class _DesktopSidebarState extends State<DesktopSidebar> {
  String _query = '';
  bool _searchOpen = false;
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

  String _shortWorkspace(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? trimmed : parts.last;
  }

  List<_SidebarEntry> _buildGroupedEntries(List<SessionSummary> list) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekStart = todayStart.subtract(const Duration(days: 7));

    final todayList = <SessionSummary>[];
    final weekList = <SessionSummary>[];
    final earlierList = <SessionSummary>[];

    for (final s in list) {
      final dt = DateTime.tryParse(s.updatedAt)?.toLocal();
      if (dt == null) {
        earlierList.add(s);
      } else if (!dt.isBefore(todayStart)) {
        todayList.add(s);
      } else if (!dt.isBefore(weekStart)) {
        weekList.add(s);
      } else {
        earlierList.add(s);
      }
    }

    final entries = <_SidebarEntry>[];
    if (todayList.isNotEmpty) {
      entries.add(const _GroupHeaderEntry('今天'));
      entries.addAll(todayList.map(_SessionEntry.new));
    }
    if (weekList.isNotEmpty) {
      entries.add(const _GroupHeaderEntry('过去 7 天'));
      entries.addAll(weekList.map(_SessionEntry.new));
    }
    if (earlierList.isNotEmpty) {
      entries.add(const _GroupHeaderEntry('更早'));
      entries.addAll(earlierList.map(_SessionEntry.new));
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final showRail =
        widget.collapsed && widget.onToggleCollapse != null && !widget.isDrawer;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: widget.isDrawer ? double.infinity : (showRail ? 64 : 256),
      margin: widget.isDrawer
          ? const EdgeInsets.all(10)
          : const EdgeInsets.fromLTRB(10, 10, 0, 10),
      decoration: islandDecoration(p, radius: 22),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SafeArea(
          top: true,
          bottom: true,
          left: false,
          right: false,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: showRail
                ? KeyedSubtree(
                    key: const ValueKey('rail'),
                    child: _buildRail(p),
                  )
                : KeyedSubtree(
                    key: const ValueKey('expanded'),
                    child: _buildExpanded(p),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded(PrismPalette p) {
    final workspacePath = widget.meta.workspace.isNotEmpty
        ? widget.meta.workspace
        : widget.status.workspace;
    final filtered = _query.trim().isEmpty
        ? widget.sessions
        : widget.sessions
            .where((s) =>
                s.title.toLowerCase().contains(_query.toLowerCase()) ||
                s.sessionId.toLowerCase().contains(_query.toLowerCase()) ||
                s.cwd.toLowerCase().contains(_query.toLowerCase()))
            .toList();
    final entries = _buildGroupedEntries(filtered);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
            // Brand header + search / refresh / collapse or close
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
              child: Row(
                children: [
                  const ObsidianPrismLogo(size: 22),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Antigravity',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: flexStyle(
                        useFlex: true,
                        fontSize: 15.5,
                        wght: 620,
                        rond: 70,
                        color: p.textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  _RailIconButton(
                    icon: Icons.search_rounded,
                    tooltip: '搜索历史对话',
                    active: _searchOpen,
                    onTap: () => setState(() {
                      _searchOpen = !_searchOpen;
                      if (!_searchOpen) _query = '';
                    }),
                  ),
                  _RailIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: '刷新会话列表',
                    active: widget.loadingSessions,
                    onTap: widget.loadingSessions
                        ? null
                        : widget.onRefreshSessions,
                  ),
                  if (widget.onToggleCollapse != null && !widget.isDrawer)
                    _RailIconButton(
                      icon: Icons.menu_open_rounded,
                      tooltip: '收起侧边栏',
                      onTap: widget.onToggleCollapse,
                    )
                  else if (widget.isDrawer)
                    _RailIconButton(
                      icon: Icons.close_rounded,
                      tooltip: '关闭抽屉',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                ],
              ),
            ),

            // Prominent M3E pill New Conversation CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
              child: SpringTap(
                haptic: true,
                borderRadius: BorderRadius.circular(999),
                onTap: widget.onNewConversation,
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: p.accent.withAlpha(22),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.accent.withAlpha(75)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.add_rounded, size: 19, color: p.accent),
                      const SizedBox(width: 8),
                      Text(
                        '新建对话',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Compact Antigravity 2.0 Surface Shortcuts
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Container(
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Column(
                  children: [
                    _SurfaceNavTile(
                      icon: Icons.folder_outlined,
                      label: '工作区',
                      trailingText: _shortWorkspace(workspacePath),
                      onTap: widget.onChangeWorkspace,
                    ),
                    Divider(height: 1, color: p.borderEtched),
                    _SurfaceNavTile(
                      icon: Icons.schedule_rounded,
                      label: '定时任务',
                      badgeCount: widget.activeTimers.length,
                      onTap: widget.onOpenTimers,
                    ),
                    Divider(height: 1, color: p.borderEtched),
                    _SurfaceNavTile(
                      icon: Icons.speed_rounded,
                      label: '配额与光学瓶',
                      trailingText: widget.quotaBadgeText,
                      onTap: widget.onOpenQuota,
                    ),
                  ],
                ),
              ),
            ),

            // Collapsible Search Bar
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: _searchOpen
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: '搜索标题或工作区…',
                          hintStyle: TextStyle(
                            color: p.placeholder,
                            fontSize: 12,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 16,
                            color: p.textMuted,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Time-grouped conversation list
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          widget.status.sessionActive
                              ? (_query.isNotEmpty
                                  ? '没有匹配的对话'
                                  : '暂无历史记录\n发送消息即可开启对话')
                              : '启动 ACP 后将自动加载列表',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.placeholder,
                            fontSize: 12,
                            height: 1.5,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                      itemCount: entries.length,
                      itemBuilder: (ctx, i) {
                        final entry = entries[i];
                        if (entry is _GroupHeaderEntry) {
                          return Padding(
                            padding: EdgeInsets.fromLTRB(
                              10,
                              i == 0 ? 4 : 12,
                              8,
                              4,
                            ),
                            child: Text(
                              entry.label,
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }
                        final s = (entry as _SessionEntry).session;
                        final active = s.sessionId == widget.meta.sessionId;
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          hoverColor: p.selectionWash,
                          onTap: () => widget.onSelectSession(s),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8.5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? p.selectionWash
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              border: active
                                  ? Border.all(
                                      color: p.borderEtched,
                                      width: 0.8,
                                    )
                                  : null,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.title.isNotEmpty ? s.title : s.sessionId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: active
                                          ? p.textPrimary
                                          : p.textSecondary,
                                      fontSize: 13,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (active) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 6.5,
                                    height: 6.5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: p.accent,
                                      boxShadow: [
                                        BoxShadow(
                                          color: p.accent.withAlpha(110),
                                          blurRadius: 5,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Live active timers quick preview (when running)
            if (widget.activeTimers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.accent.withAlpha(70)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: widget.onOpenTimers,
                        child: Row(
                          children: [
                            PulseDot(color: p.accent, pulse: true, size: 6),
                            const SizedBox(width: 6),
                            Text(
                              '运行中定时器 (${widget.activeTimers.length})',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 14,
                              color: p.textMuted,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      ...widget.activeTimers.take(2).map((t) {
                        final label = t.isCron
                            ? 'CRON ${t.cronExpression}'
                            : (t.triggered
                                ? '触发中'
                                : formatCountdown(t.remaining));
                        return Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Row(
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.accent,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  t.prompt,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => widget.onCancelTimer(t.id),
                                borderRadius: BorderRadius.circular(999),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 13,
                                    color: p.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),

            // Footer: Settings + ACP connection pulse pill
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: SpringTap(
                haptic: true,
                borderRadius: BorderRadius.circular(999),
                onTap: widget.onOpenSettings,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.borderEtched),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 16,
                        color: p.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '外观与空间设置',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      PulseDot(
                        color: widget.status.sessionActive
                            ? p.success
                            : (widget.status.agyInstalled
                                ? p.warning
                                : p.placeholder),
                        pulse: widget.status.sessionActive,
                        size: 6,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.status.sessionActive ? '已连接' : '待连接',
                        style: TextStyle(
                          color: p.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
  }

  /// Collapsed 64px Tablet Rail inside floating island.
  Widget _buildRail(PrismPalette p) {
    return Column(
      children: [
        const SizedBox(height: 12),
        const ObsidianPrismLogo(size: 24),
        const SizedBox(height: 10),
        _RailIconButton(
          icon: Icons.chevron_right_rounded,
          tooltip: '展开侧边栏',
          size: 20,
          onTap: widget.onToggleCollapse,
        ),
        const SizedBox(height: 12),
        Tooltip(
          message: '新建对话',
          child: SpringTap(
            haptic: true,
            borderRadius: BorderRadius.circular(999),
            onTap: widget.onNewConversation,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: p.accent.withAlpha(28),
                shape: BoxShape.circle,
                border: Border.all(color: p.accent.withAlpha(90)),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.add_rounded, size: 20, color: p.accent),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _RailIconButton(
              icon: Icons.schedule_rounded,
              tooltip: '定时任务',
              size: 19,
              active: widget.activeTimers.isNotEmpty,
              onTap: widget.onOpenTimers,
            ),
            if (widget.activeTimers.isNotEmpty)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${widget.activeTimers.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _RailIconButton(
          icon: Icons.speed_rounded,
          tooltip: '配额与光学瓶',
          size: 19,
          onTap: widget.onOpenQuota,
        ),
        const SizedBox(height: 8),
        _RailIconButton(
          icon: Icons.folder_outlined,
          tooltip: '切换工作区',
          size: 19,
          onTap: widget.onChangeWorkspace,
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PulseDot(
            color: widget.status.sessionActive ? p.success : p.warning,
            pulse: widget.status.sessionActive,
            size: 7,
          ),
        ),
        _RailIconButton(
          icon: Icons.tune_rounded,
          tooltip: '外观与空间设置',
          size: 19,
          onTap: widget.onOpenSettings,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _SurfaceNavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? trailingText;
  final int badgeCount;
  final VoidCallback onTap;

  const _SurfaceNavTile({
    required this.icon,
    required this.label,
    this.trailingText,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 16, color: p.accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (badgeCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: p.accent.withAlpha(32),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.accent.withAlpha(90)),
                ),
                child: Text(
                  '$badgeCount',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.accent,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
            else if (trailingText != null && trailingText!.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(
                  trailingText!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textMuted,
                    fontSize: 10.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RailIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final double size;

  const _RailIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.size = 17,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: active ? p.selectionWash : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: size,
            color: active ? p.accent : p.textMuted,
          ),
        ),
      ),
    );
  }
}
