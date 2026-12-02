import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

/// Compact live countdown strip docked directly above the floating pill composer
/// whenever AGY server-side `schedule` timers or local scheduled prompts are active.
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
    final extra = timers.length - visible.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.accent.withAlpha(90), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(p.brightness == Brightness.dark ? 64 : 18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onOpenPanel,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < visible.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Divider(height: 1, color: p.borderEtched),
                      ),
                    _buildRow(p, visible[i]),
                  ],
                  if (extra > 0) ...[
                    const SizedBox(height: 5),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '+ 还有 $extra 个定时任务 · 点击查看全部',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(PrismPalette p, ActiveScheduleTimer t) {
    final timeLabel = t.isCron
        ? 'CRON ${t.cronExpression}'
        : (t.triggered ? '即将触发…' : formatCountdown(t.remaining));
    final prog = t.progress;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            PulseDot(color: p.accent, pulse: !t.triggered, size: 7),
            const SizedBox(width: 7),
            Text(
              timeLabel,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.accent,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.borderEtched),
              ),
              child: Text(
                t.isAgyTool ? 'AGY 后台' : '本地定时',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.prompt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12,
                ),
              ),
            ),
            SizedBox(
              width: 28,
              height: 28,
              child: IconButton(
                padding: EdgeInsets.zero,
                iconSize: 15,
                color: p.textMuted,
                icon: const Icon(Icons.close_rounded),
                tooltip: t.isAgyTool ? '忽略显示' : '取消定时任务',
                onPressed: () => onCancelTimer(t.id),
              ),
            ),
          ],
        ),
        if (prog != null) ...[
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: prog,
              minHeight: 2.5,
              backgroundColor: p.surface,
              valueColor: AlwaysStoppedAnimation<Color>(p.accent),
            ),
          ),
        ],
      ],
    );
  }
}

/// Touch-friendly Scheduled Tasks GUI inside the Antigravity Workbench
/// displaying live countdowns and a quick local prompt timer creator.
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
    ('30秒', 30),
    ('1分钟', 60),
    ('3分钟', 180),
    ('5分钟', 300),
    ('15分钟', 900),
    ('30分钟', 1800),
  ];

  int _selectedPresetSec = 300;
  bool _customMode = false;
  final _customMinCtrl = TextEditingController(text: '10');
  final _promptCtrl = TextEditingController();

  @override
  void dispose() {
    _customMinCtrl.dispose();
    _promptCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final prompt = _promptCtrl.text.trim();
    if (prompt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先输入到点后要发送的指令')),
      );
      return;
    }
    int seconds = _selectedPresetSec;
    if (_customMode) {
      final mins = int.tryParse(_customMinCtrl.text.trim()) ?? 0;
      if (mins <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请输入有效的自定义分钟数（大于 0）')),
        );
        return;
      }
      seconds = mins * 60;
    }
    HapticFeedback.lightImpact();
    widget.onCreateLocalTimer(Duration(seconds: seconds), prompt);
    _promptCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
      children: [
        Row(
          children: [
            Icon(Icons.schedule_rounded, size: 15, color: p.accent),
            const SizedBox(width: 6),
            Text(
              '进行中的定时任务 (${widget.timers.length})',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.timers.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: p.borderEtched),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前没有活跃的定时器',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '当 Antigravity 调用 schedule / cron 工具监控后台任务，或您在下方创建本地定时提醒时，实时倒计时会自动显示在此处。',
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          )
        else
          ...widget.timers.map((t) => _buildTimerCard(p, t)),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(Icons.add_alarm_rounded, size: 15, color: p.accent),
            const SizedBox(width: 6),
            Text(
              '快速新建定时提示词',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.borderEtched),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final preset in _presets)
                    ChoiceChip(
                      label: Text(preset.$1, style: const TextStyle(fontSize: 11.5)),
                      selected: !_customMode && _selectedPresetSec == preset.$2,
                      onSelected: (_) {
                        setState(() {
                          _customMode = false;
                          _selectedPresetSec = preset.$2;
                        });
                      },
                      selectedColor: p.accent.withAlpha(32),
                      backgroundColor: p.surfaceElevated,
                      side: BorderSide(
                        color: (!_customMode && _selectedPresetSec == preset.$2)
                            ? p.accent
                            : p.borderEtched,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ChoiceChip(
                    label: const Text('自定义', style: TextStyle(fontSize: 11.5)),
                    selected: _customMode,
                    onSelected: (_) => setState(() => _customMode = true),
                    selectedColor: p.accent.withAlpha(32),
                    backgroundColor: p.surfaceElevated,
                    side: BorderSide(
                      color: _customMode ? p.accent : p.borderEtched,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              if (_customMode) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customMinCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: '延迟分钟数',
                    hintText: '例如 10',
                    suffixText: '分钟',
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _promptCtrl,
                minLines: 2,
                maxLines: 4,
                style: TextStyle(color: p.textPrimary, fontSize: 13),
                decoration: const InputDecoration(
                  hintText: '到点后自动向当前会话发送的指令…',
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.timer_outlined, size: 17),
                label: const Text('创建定时任务', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTimerCard(PrismPalette p, ActiveScheduleTimer t) {
    final countdown = t.isCron
        ? 'CRON ${t.cronExpression}'
        : (t.triggered ? '等待触发回应…' : formatCountdown(t.remaining));
    final prog = t.progress;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.accent.withAlpha(75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PulseDot(color: p.accent, pulse: !t.triggered, size: 7.5),
              const SizedBox(width: 7),
              Text(
                countdown,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: p.accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Text(
                  t.isAgyTool ? 'AGY 后台定时器' : '本地定时任务',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => widget.onCancelTimer(t.id),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: p.danger,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                ),
                child: Text(
                  t.isAgyTool ? '忽略' : '取消',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            t.prompt,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          if (prog != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: prog,
                minHeight: 4,
                backgroundColor: p.surfaceElevated,
                valueColor: AlwaysStoppedAnimation<Color>(p.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
