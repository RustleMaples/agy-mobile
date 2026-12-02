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
    if (parts.isEmpty) return trimmed;
    return parts.last;
  }

  String _formatCountdown(DateTime endsAt) {
    final diff = endsAt.difference(DateTime.now());
    if (diff.isNegative) return '0s';
    return formatElapsedShort(diff);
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

    return Container(
      width: 248,
      color: p.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Layer 1: Borderless workspace header + quiet action triggers
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: widget.onChangeWorkspace,
                      borderRadius: BorderRadius.circular(7),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.folder_outlined,
                              size: 15,
                              color: p.accent,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _shortWorkspace(workspacePath),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.unfold_more_rounded,
                              size: 14,
                              color: p.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _RailIconButton(
                    icon: Icons.search_rounded,
                    tooltip: '搜索对话',
                    active: _searchOpen,
                    onTap: () => setState(() {
                      _searchOpen = !_searchOpen;
                      if (!_searchOpen) _query = '';
                    }),
                  ),
                  _RailIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: '刷新列表',
                    active: widget.loadingSessions,
                    onTap: widget.loadingSessions ? null : widget.onRefreshSessions,
                  ),
                  if (widget.onToggleCollapse != null)
                    _RailIconButton(
                      icon: Icons.keyboard_double_arrow_left_rounded,
                      tooltip: '收起侧边栏',
                      onTap: widget.onToggleCollapse,
                    ),
                ],
              ),
            ),

            // Layer 2: Borderless flat "+ 新建对话" row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: InkWell(
                onTap: widget.onNewConversation,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: p.selectionWash,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: p.borderEtched),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.edit_square, size: 15, color: p.accent),
                      const SizedBox(width: 8),
                      Text(
                        '新建对话',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '/new',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: p.placeholder,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Smooth collapsible search field
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              child: _searchOpen
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: '筛选对话标题或路径…',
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

            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 6),
              child: Row(
                children: [
                  Text(
                    '历史对话',
                    style: TextStyle(
                      color: p.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${filtered.length}',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: p.placeholder,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),

            // Layer 3: Conversation list
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          widget.status.sessionActive
                              ? (_query.isNotEmpty
                                  ? '没有匹配的对话'
                                  : '暂无历史记录\n发送消息即可开始')
                              : '启动 ACP 后将自动加载对话列表',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 12,
                            height: 1.45,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final s = filtered[i];
                        final active = s.sessionId == widget.meta.sessionId;
                        final timeStr = formatRelativeTime(s.updatedAt);
                        final cwdShort = _shortWorkspace(s.cwd);
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => widget.onSelectSession(s),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? p.selectionWash
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: active
                                  ? Border(
                                      top: BorderSide(
                                        color: p.specular,
                                        width: 0.8,
                                      ),
                                    )
                                  : null,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: active
                                            ? p.accent
                                            : Colors.transparent,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        s.title.isNotEmpty
                                            ? s.title
                                            : s.sessionId,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: active
                                              ? p.textPrimary
                                              : p.textSecondary,
                                          fontSize: 12.5,
                                          fontWeight: active
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (cwdShort.isNotEmpty || timeStr.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 11,
                                      top: 2,
                                    ),
                                    child: Text(
                                      [
                                        if (cwdShort.isNotEmpty) cwdShort,
                                        if (timeStr.isNotEmpty) timeStr,
                                      ].join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textMuted,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Active scheduled timers
            if (widget.activeTimers.isNotEmpty) ...[
              Divider(height: 1, color: p.borderEtched),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
            ],

            // Layer 4: Quiet borderless footer
            Divider(height: 1, color: p.borderEtched),
            InkWell(
              onTap: widget.onOpenSettings,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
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
                        '设置与环境',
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
                              : p.textMuted),
                      pulse: widget.status.sessionActive,
                      size: 6,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      widget.status.sessionActive ? '已连接' : '待连接',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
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
            const SizedBox(height: 8),
            _RailIconButton(
              icon: Icons.keyboard_double_arrow_right_rounded,
              tooltip: '展开侧边栏',
              size: 19,
              onTap: widget.onToggleCollapse,
            ),
            const SizedBox(height: 8),
            _RailIconButton(
              icon: Icons.edit_square,
              tooltip: '新建对话',
              size: 18,
              active: true,
              onTap: widget.onNewConversation,
            ),
            const SizedBox(height: 6),
            _RailIconButton(
              icon: Icons.folder_outlined,
              tooltip: '切换工作区',
              size: 18,
              onTap: widget.onChangeWorkspace,
            ),
            const SizedBox(height: 6),
            _RailIconButton(
              icon: Icons.search_rounded,
              tooltip: '搜索对话',
              size: 18,
              onTap: () {
                widget.onToggleCollapse?.call();
                setState(() => _searchOpen = true);
              },
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: PulseDot(
                color: widget.status.sessionActive ? p.success : p.warning,
                pulse: widget.status.sessionActive,
                size: 7,
              ),
            ),
            _RailIconButton(
              icon: Icons.tune_rounded,
              tooltip: '设置与环境',
              size: 18,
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
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: active ? p.selectionWash : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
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
