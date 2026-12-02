import 'package:flutter/material.dart';
import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';

class AuxiliaryPane extends StatelessWidget {
  final List<PlanStep> plan;
  final List<QuotaItem> quotaItems;
  final List<ToolCallItem> recentTools;
  final bool quotaLoading;
  final VoidCallback onRefreshQuota;
  final ValueChanged<ToolCallItem> onInspectTool;

  const AuxiliaryPane({
    super.key,
    required this.plan,
    required this.quotaItems,
    required this.recentTools,
    required this.quotaLoading,
    required this.onRefreshQuota,
    required this.onInspectTool,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Container(
      width: 300,
      color: p.sidebar,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _SectionCard(
            title: 'Execution Plan',
            icon: Icons.checklist_rounded,
            child: plan.isEmpty
                ? Text(
                    'No active checklist steps.',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  )
                : Column(
                    children: plan.map((step) {
                      final done = step.status == 'completed';
                      final active = step.status == 'in_progress';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              done
                                  ? Icons.check_circle_rounded
                                  : (active
                                      ? Icons.timelapse_rounded
                                      : Icons.radio_button_unchecked_rounded),
                              size: 15,
                              color: done
                                  ? p.success
                                  : (active ? p.accent : p.textSecondary),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                step.content,
                                style: TextStyle(
                                  color: done ? p.textSecondary : p.textPrimary,
                                  fontSize: 12,
                                  decoration: done ? TextDecoration.lineThrough : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Quota Monitor',
            icon: Icons.speed_rounded,
            trailing: IconButton(
              icon: Icon(
                Icons.refresh_rounded,
                size: 16,
                color: quotaLoading ? p.accent : p.textSecondary,
              ),
              onPressed: quotaLoading ? null : onRefreshQuota,
              visualDensity: VisualDensity.compact,
            ),
            child: quotaItems.isEmpty
                ? Text(
                    'Tap refresh to inspect 5h / weekly quota.',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  )
                : Column(
                    children: quotaItems.take(4).map((q) {
                      final pct = (q.percent ?? 0.0).clamp(0.0, 1.0);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${q.group} · ${q.limitName}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                Text(
                                  q.remaining,
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 5,
                                backgroundColor: p.bg,
                                valueColor: AlwaysStoppedAnimation<Color>(p.accent),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Recent Tools (${recentTools.length})',
            icon: Icons.build_circle_outlined,
            child: recentTools.isEmpty
                ? Text(
                    'Tool calls from the current turn appear here.',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  )
                : Column(
                    children: recentTools.take(8).map((t) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => onInspectTool(t),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Icon(
                                t.icon,
                                size: 14,
                                color: t.isCompleted
                                    ? p.success
                                    : (t.isFailed ? p.danger : p.accent),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.textPrimary, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
