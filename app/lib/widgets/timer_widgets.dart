import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

/// Compact live countdown strip kept for optional compatibility.
class ActiveTimersStrip extends StatelessWidget {
  final List<ActiveScheduleTimer> timers;
  final VoidCallback onOpenPanel;
  final ValueChanged<String> onCancelTimer;

  const ActiveTimersStrip({
    super.key,
    required this.timers,
    required this.onOpenPanel,
    required this.onCancelTimer,
  });

  @override
  Widget build(BuildContext context) {
    if (timers.isEmpty) return const SizedBox.shrink();
    final p = PrismPalette.of(context);
    final visible = timers.take(3).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpenPanel,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < visible.length; i++) ...[
                if (i > 0) Divider(height: 10, color: p.borderEtched),
                _buildRow(p, visible[i]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(PrismPalette p, ActiveScheduleTimer t) {
    final timeLabel = t.isCron
        ? 'CRON ${t.cronExpression}'
        : (t.triggered ? '即将触发…' : formatCountdown(t.remaining));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            PulseDot(color: p.accent, pulse: !t.triggered, size: 6.5),
            const SizedBox(width: 7),
            Text(
              timeLabel,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.accent,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.prompt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textPrimary, fontSize: 12),
              ),
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              iconSize: 15,
              color: p.textMuted,
              icon: const Icon(Icons.close_rounded),
              onPressed: () => onCancelTimer(t.id),
            ),
          ],
        ),
        if (t.fireAt != null && (t.durationSeconds ?? 0) > 0) ...[
          const SizedBox(height: 4),
          SmoothTimerProgressBar(
            createdAt: t.createdAt,
            fireAt: t.fireAt!,
            height: 2.5,
            color: p.accent,
            backgroundColor: p.surfaceElevated,
          ),
        ],
      ],
    );
  }
}

/// Official Google Antigravity `Scheduled Tasks` surface (`ag2-scheduled.png`).
class ScheduledTasksPanel extends StatefulWidget {
  final List<ActiveScheduleTimer> timers;
  final ValueChanged<String> onCancelTimer;
  final void Function(Duration duration, String prompt) onCreateLocalTimer;

  const ScheduledTasksPanel({
    super.key,
    required this.timers,
    required this.onCancelTimer,
    required this.onCreateLocalTimer,
  });

  @override
  State<ScheduledTasksPanel> createState() => _ScheduledTasksPanelState();
}

class _ScheduledTasksPanelState extends State<ScheduledTasksPanel> {
  static const List<(String, int)> _presets = [
    ('30s', 30),
    ('1m', 60),
    ('3m', 180),
    ('5m', 300),
    ('15m', 900),
    ('30m', 1800),
  ];

  String _search = '';

  Future<void> _openCreateDialog() async {
    final promptCtrl = TextEditingController();
    final customCtrl = TextEditingController(text: '10');
    int selectedSec = 300;
    bool customMode = false;

    final created = await showDialog<({Duration dur, String prompt})>(
      context: context,
      builder: (ctx) {
        final p = PrismPalette.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: const Text('New Scheduled Task'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '延迟时长',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in _presets)
                        ChoiceChip(
                          label: Text(preset.$1,
                              style: const TextStyle(fontSize: 12)),
                          selected: !customMode && selectedSec == preset.$2,
                          onSelected: (_) => setDlg(() {
                            customMode = false;
                            selectedSec = preset.$2;
                          }),
                          selectedColor: p.selectionWash,
                          backgroundColor: p.surfaceElevated,
                          side: BorderSide(
                            color: (!customMode && selectedSec == preset.$2)
                                ? p.accent
                                : p.borderEtched,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ChoiceChip(
                        label: const Text('Custom',
                            style: TextStyle(fontSize: 12)),
                        selected: customMode,
                        onSelected: (_) => setDlg(() => customMode = true),
                        selectedColor: p.selectionWash,
                        backgroundColor: p.surfaceElevated,
                        side: BorderSide(
                          color: customMode ? p.accent : p.borderEtched,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  if (customMode) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: customCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: '延迟分钟数',
                        hintText: '10',
                        suffixText: 'min',
                        isDense: true,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: promptCtrl,
                    minLines: 2,
                    maxLines: 4,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Prompt',
                      hintText: '到点后自动发送到当前会话的指令…',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              ElevatedButton(
                onPressed: () {
                  final txt = promptCtrl.text.trim();
                  if (txt.isEmpty) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('请先输入触发指令')),
                    );
                    return;
                  }
                  int secs = selectedSec;
                  if (customMode) {
                    final mins = int.tryParse(customCtrl.text.trim()) ?? 0;
                    if (mins <= 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('请输入大于 0 的分钟数')),
                      );
                      return;
                    }
                    secs = mins * 60;
                  }
                  Navigator.pop(
                    ctx,
                    (dur: Duration(seconds: secs), prompt: txt),
                  );
                },
                child: const Text('Create'),
              ),
            ],
          ),
        );
      },
    );

    if (created != null && mounted) {
      HapticFeedback.lightImpact();
      widget.onCreateLocalTimer(created.dur, created.prompt);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final q = _search.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.timers
        : widget.timers
            .where((t) =>
                t.prompt.toLowerCase().contains(q) ||
                (t.cronExpression ?? '').toLowerCase().contains(q))
            .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      children: [
        // Header: "Scheduled Tasks" + tonal "+ New" button (ag2-scheduled.png)
        Row(
          children: [
            Expanded(
              child: Text(
                'Scheduled Tasks',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _openCreateDialog,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 16, color: p.textPrimary),
                    const SizedBox(width: 5),
                    Text(
                      'New',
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
          ],
        ),
        const SizedBox(height: 16),

        // Clean full-width Google search box
        SizedBox(
          height: 40,
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            style: TextStyle(color: p.textPrimary, fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Search tasks...',
              prefixIcon:
                  Icon(Icons.search_rounded, size: 17, color: p.textMuted),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 9),
              filled: true,
              fillColor: p.surfaceElevated,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: p.borderEtched),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: p.borderEtched),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: p.accent, width: 1.2),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Column(
              children: [
                Icon(Icons.schedule_rounded, size: 32, color: p.placeholder),
                const SizedBox(height: 10),
                Text(
                  widget.timers.isEmpty
                      ? '暂无运行中的定时任务'
                      : '未找到匹配的定时任务',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '点击右上角 + New 创建本地定时指令，或由 Agent 自动注册后台 schedule / cron 任务。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          )
        else
          for (var i = 0; i < filtered.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.borderEtched),
            _buildTaskRow(p, filtered[i]),
          ],
      ],
    );
  }

  Widget _buildTaskRow(PrismPalette p, ActiveScheduleTimer t) {
    final scheduleSummary = t.isCron
        ? 'Cron · ${t.cronExpression}'
        : (t.triggered ? 'Triggering now…' : 'In ${formatCountdown(t.remaining)}');
    final sourceTag = t.isAgyTool ? 'Agent background' : 'Local timer';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.prompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        style: TextStyle(color: p.textMuted, fontSize: 12),
                        children: [
                          TextSpan(
                            text: scheduleSummary,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(text: ' · $sourceTag'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded,
                    size: 18, color: p.textMuted),
                onSelected: (v) {
                  if (v == 'cancel') widget.onCancelTimer(t.id);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'cancel',
                    child: Text(t.isAgyTool ? 'Hide from list' : 'Delete task'),
                  ),
                ],
              ),
              Switch(
                value: true,
                onChanged: (_) => widget.onCancelTimer(t.id),
              ),
            ],
          ),
          if (t.fireAt != null && (t.durationSeconds ?? 0) > 0) ...[
            const SizedBox(height: 8),
            SmoothTimerProgressBar(
              createdAt: t.createdAt,
              fireAt: t.fireAt!,
              height: 3,
              color: p.accent,
              backgroundColor: p.surfaceElevated,
            ),
          ],
        ],
      ),
    );
  }
}
