import 'package:flutter/material.dart';
import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';

class DesktopSidebar extends StatefulWidget {
  final EnvStatus status;
  final SessionMeta meta;
  final List<SessionSummary> sessions;
  final bool loadingSessions;
  final List<ActiveScheduleTimer> activeTimers;
  final VoidCallback onNewConversation;
  final VoidCallback onRefreshSessions;
  final ValueChanged<SessionSummary> onSelectSession;
  final VoidCallback onChangeWorkspace;
  final VoidCallback onOpenSettings;
  final ValueChanged<String> onCancelTimer;

  const DesktopSidebar({
    super.key,
    required this.status,
    required this.meta,
    required this.sessions,
    required this.loadingSessions,
    required this.activeTimers,
    required this.onNewConversation,
    required this.onRefreshSessions,
    required this.onSelectSession,
    required this.onChangeWorkspace,
    required this.onOpenSettings,
    required this.onCancelTimer,
  });

  @override
  State<DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<DesktopSidebar> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final filtered = _query.trim().isEmpty
        ? widget.sessions
        : widget.sessions
            .where((s) =>
                s.title.toLowerCase().contains(_query.toLowerCase()) ||
                s.sessionId.toLowerCase().contains(_query.toLowerCase()))
            .toList();

    return Container(
      width: 276,
      color: p.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [p.accent, p.accentSecondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AGY Mobile',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.status.sessionActive
                              ? 'ACP Connected'
                              : (widget.status.agyInstalled ? 'Ready to Start' : 'Setup Needed'),
                          style: TextStyle(
                            color: widget.status.sessionActive ? p.success : p.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: widget.status.sessionActive ? p.success : p.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ElevatedButton.icon(
                onPressed: widget.onNewConversation,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Conversation'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: InkWell(
                onTap: widget.onChangeWorkspace,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.folder_open_rounded, size: 16, color: p.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.meta.workspace.isNotEmpty
                              ? widget.meta.workspace
                              : widget.status.workspace,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Icon(Icons.edit_outlined, size: 14, color: p.textSecondary),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(color: p.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: 'Filter conversations...',
                  hintStyle: TextStyle(color: p.textSecondary, fontSize: 12.5),
                  prefixIcon: Icon(Icons.search_rounded, size: 17, color: p.textSecondary),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
              child: Row(
                children: [
                  Text(
                    'CONVERSATIONS',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(
                      Icons.refresh_rounded,
                      size: 16,
                      color: widget.loadingSessions ? p.accent : p.textSecondary,
                    ),
                    onPressed: widget.loadingSessions ? null : widget.onRefreshSessions,
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Refresh sessions',
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          widget.status.sessionActive
                              ? 'No matching conversations'
                              : 'Start ACP session to list conversations',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.textSecondary, fontSize: 12),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final s = filtered[i];
                        final active = s.sessionId == widget.meta.sessionId;
                        return InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => widget.onSelectSession(s),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            decoration: BoxDecoration(
                              color: active ? p.accent.withAlpha(28) : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                              border: active
                                  ? Border.all(color: p.accent.withAlpha(90))
                                  : null,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 14,
                                  color: active ? p.accent : p.textSecondary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    s.title.isNotEmpty ? s.title : s.sessionId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: active ? p.textPrimary : p.textSecondary,
                                      fontSize: 12.5,
                                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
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
            if (widget.activeTimers.isNotEmpty) ...[
              Divider(height: 1, color: p.border),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SCHEDULED (${widget.activeTimers.length})',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...widget.activeTimers.map((t) => Row(
                          children: [
                            Icon(Icons.timer_outlined, size: 13, color: p.warning),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                t.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: p.textPrimary, fontSize: 11.5),
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.close_rounded, size: 14, color: p.textSecondary),
                              onPressed: () => widget.onCancelTimer(t.id),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        )),
                  ],
                ),
              ),
            ],
            Divider(height: 1, color: p.border),
            ListTile(
              dense: true,
              leading: Icon(Icons.tune_rounded, size: 18, color: p.textSecondary),
              title: Text(
                'Settings & Environment',
                style: TextStyle(color: p.textPrimary, fontSize: 13),
              ),
              trailing: Icon(Icons.chevron_right_rounded, size: 18, color: p.textSecondary),
              onTap: widget.onOpenSettings,
            ),
          ],
        ),
      ),
    );
  }
}
