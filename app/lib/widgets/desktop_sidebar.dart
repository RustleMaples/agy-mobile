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
  final List<ActiveScheduleTimer> activeTimers;
  final VoidCallback onNewConversation;
  final VoidCallback onRefreshSessions;
  final ValueChanged<SessionSummary> onSelectSession;
  final VoidCallback onChangeWorkspace;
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
    required this.activeTimers,
    required this.onNewConversation,
    required this.onRefreshSessions,
    required this.onSelectSession,
    required this.onChangeWorkspace,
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

  String _formatCountdown(DateTime endsAt) {
    final diff = endsAt.difference(DateTime.now());
    if (diff.isNegative) return '0s';
    return formatElapsedShort(diff);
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
    if (widget.collapsed && widget.onToggleCollapse != null) {
      return _buildZenRail(p);
    }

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

    return Container(
      width: 232,
      color: p.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Layer 1: Borderless pure typographic workspace header + icon triggers
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 8, 2),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: widget.onChangeWorkspace,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _shortWorkspace(workspacePath),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 14,
                              color: p.placeholder,
                            ),
                          ],
                        ),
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
                    onTap: widget.loadingSessions ? null : widget.onRefreshSessions,
                  ),
                  if (widget.onToggleCollapse != null)
                    _RailIconButton(
                      icon: Icons.dock_to_left_outlined,
                      tooltip: '收起为极简图标轨',
                      onTap: widget.onToggleCollapse,
                    ),
                ],
              ),
            ),

            // Layer 2: Borderless flat New Chat row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: InkWell(
                onTap: widget.onNewConversation,
                borderRadius: BorderRadius.circular(6),
                hoverColor: p.selectionWash,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  child: Row(
                    children: [
                      Icon(
                        Icons.edit_square,
                        size: 14.5,
                        color: p.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '新建对话',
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

            // Hidden-by-default collapsible Search drawer
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: _searchOpen
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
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
                            size: 15,
                            color: p.textMuted,
                          ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 7,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            // Layer 3: Time-grouped conversation list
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
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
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
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          );
                        }
                        final s = (entry as _SessionEntry).session;
                        final active = s.sessionId == widget.meta.sessionId;
                        return InkWell(
                          borderRadius: BorderRadius.circular(7),
                          hoverColor: p.selectionWash,
                          onTap: () => widget.onSelectSession(s),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 1.5),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7.5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? p.selectionWash
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(7),
                              border: active
                                  ? Border(
                                      top: BorderSide(
                                        color: p.specular,
                                        width: 0.8,
                                      ),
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
                                      fontSize: 12.5,
                                      fontWeight: active
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (active) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 6,
                                    height: 6,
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

            // Active scheduled timers (when present)
            if (widget.activeTimers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Divider(height: 1, color: p.borderEtched),
                    const SizedBox(height: 6),
                    Text(
                      '定时任务 (${widget.activeTimers.length})',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...widget.activeTimers.map((t) => Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                size: 13,
                                color: p.warning,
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
                              const SizedBox(width: 4),
                              Text(
                                _formatCountdown(t.endsAt),
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.warning,
                                  fontSize: 10.5,
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 13,
                                  color: p.textMuted,
                                ),
                                onPressed: () => widget.onCancelTimer(t.id),
                                visualDensity: VisualDensity.compact,
                                tooltip: '取消定时任务',
                              ),
                            ],
                          ),
                        )),
                  ],
                ),
              ),

            // Layer 4: Quiet borderless footer
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
              child: InkWell(
                onTap: widget.onOpenSettings,
                borderRadius: BorderRadius.circular(6),
                hoverColor: p.selectionWash,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  child: Row(
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 15,
                        color: p.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '外观与偏好设置',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 12,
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
                        size: 5.5,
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
        ),
      ),
    );
  }

  /// Collapsed 54px Zen Rail state matching Obsidian Prism `.ag-v2-sidebar-rail-body`.
  Widget _buildZenRail(PrismPalette p) {
    return Container(
      width: 54,
      color: p.sidebar,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            _RailIconButton(
              icon: Icons.dock_to_right_outlined,
              tooltip: '展开侧边栏',
              size: 18,
              onTap: widget.onToggleCollapse,
            ),
            const SizedBox(height: 8),
            _RailIconButton(
              icon: Icons.edit_square,
              tooltip: '新建对话',
              size: 17,
              active: true,
              onTap: widget.onNewConversation,
            ),
            const SizedBox(height: 6),
            _RailIconButton(
              icon: Icons.folder_outlined,
              tooltip: '切换工作区',
              size: 17,
              onTap: widget.onChangeWorkspace,
            ),
            const SizedBox(height: 6),
            _RailIconButton(
              icon: Icons.search_rounded,
              tooltip: '搜索对话',
              size: 17,
              onTap: () {
                widget.onToggleCollapse?.call();
                setState(() => _searchOpen = true);
              },
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PulseDot(
                color: widget.status.sessionActive ? p.success : p.warning,
                pulse: widget.status.sessionActive,
                size: 6.5,
              ),
            ),
            _RailIconButton(
              icon: Icons.tune_rounded,
              tooltip: '外观与偏好设置',
              size: 17,
              onTap: widget.onOpenSettings,
            ),
            const SizedBox(height: 10),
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
    this.size = 15,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: active ? p.selectionWash : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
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
