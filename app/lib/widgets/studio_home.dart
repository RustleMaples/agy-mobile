import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

/// Tiny static 8-bit pixel companions optionally perched on the composer rim
/// (toggleable in Settings, zero idle CPU cost).
class PixelCompanions extends StatelessWidget {
  const PixelCompanions({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;
    return IgnorePointer(
      child: CustomPaint(
        size: const Size(52, 18),
        painter: _PixelCompanionsPainter(isDark: isDark),
      ),
    );
  }
}

class _PixelCompanionsPainter extends CustomPainter {
  final bool isDark;
  const _PixelCompanionsPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    const px = 2.0;

    void drawBot({
      required double ox,
      required double oy,
      required Color body,
      required Color ear,
      required Color eye,
    }) {
      final bodyPaint = Paint()..color = body;
      final earPaint = Paint()..color = ear;
      final eyePaint = Paint()..color = eye;

      canvas.drawRect(Rect.fromLTWH(ox + px * 2, oy, px * 2, px), earPaint);
      canvas.drawRect(Rect.fromLTWH(ox + px * 6, oy, px * 2, px), earPaint);
      canvas.drawRect(
        Rect.fromLTWH(ox + px, oy + px, px * 8, px * 5),
        bodyPaint,
      );
      canvas.drawRect(Rect.fromLTWH(ox, oy + px * 3, px, px), bodyPaint);
      canvas.drawRect(Rect.fromLTWH(ox + px * 9, oy + px * 3, px, px), bodyPaint);
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 3, oy + px * 3, px, px * 1.3),
        eyePaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 6, oy + px * 3, px, px * 1.3),
        eyePaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 2, oy + px * 6, px * 1.4, px),
        earPaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 6.6, oy + px * 6, px * 1.4, px),
        earPaint,
      );
    }

    final eyeColor = isDark ? const Color(0xFF1A151B) : const Color(0xFF281C18);
    drawBot(
      ox: 0,
      oy: 2,
      body: const Color(0xFFE07D5B),
      ear: const Color(0xFFB85436),
      eye: eyeColor,
    );
    drawBot(
      ox: 28,
      oy: 2,
      body: const Color(0xFF8B7CE8),
      ear: const Color(0xFF6255C2),
      eye: eyeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _PixelCompanionsPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

enum _TrajectoryRange { days7, days30, all }

/// Unified Gemini 5.20 Neural Expressive × Antigravity 2.0 Mobile Studio Home.
class StudioHome extends StatefulWidget {
  final EnvStatus status;
  final SessionMeta meta;
  final List<SessionSummary> sessions;
  final List<QuotaItem> quotaItems;
  final bool quotaLoading;
  final String? quotaError;
  final String workspace;
  final int? usageUsed;
  final int? usageSize;
  final int activeTimerCount;
  final bool useFlex;
  final VoidCallback onRefreshQuota;
  final VoidCallback onOpenVial;
  final VoidCallback onOpenTimers;
  final VoidCallback onOpenModelPicker;
  final ValueChanged<String> onSelectStarterPrompt;
  final VoidCallback onOpenSettings;

  const StudioHome({
    super.key,
    required this.status,
    required this.meta,
    required this.sessions,
    required this.quotaItems,
    required this.quotaLoading,
    this.quotaError,
    required this.workspace,
    required this.usageUsed,
    required this.usageSize,
    required this.activeTimerCount,
    required this.useFlex,
    required this.onRefreshQuota,
    required this.onOpenVial,
    required this.onOpenTimers,
    required this.onOpenModelPicker,
    required this.onSelectStarterPrompt,
    required this.onOpenSettings,
  });

  @override
  State<StudioHome> createState() => _StudioHomeState();
}

class _StudioHomeState extends State<StudioHome> {
  _TrajectoryRange _range = _TrajectoryRange.days30;

  String _timeGreeting() {
    final h = DateTime.now().hour;
    if (h < 6) return '凌晨好，准备构建什么？';
    if (h < 11) return '早上好，准备构建什么？';
    if (h < 14) return '中午好，准备构建什么？';
    if (h < 18) return '下午好，准备构建什么？';
    return '晚上好，准备构建什么？';
  }

  String _shortWorkspace(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? trimmed : parts.last;
  }

  String _compactCountdown(String iso) {
    if (iso.trim().isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final diff = dt.difference(DateTime.now());
      if (diff.isNegative) return '已刷新';
      if (diff.inDays >= 1) {
        return '${diff.inDays}d ${diff.inHours % 24}h';
      }
      if (diff.inHours >= 1) {
        return '${diff.inHours}h ${diff.inMinutes % 60}m';
      }
      return '${diff.inMinutes}m';
    } catch (_) {
      return '';
    }
  }

  String _fmtTok(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return '$n';
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final activeModelName = widget.meta.models
            .where((m) => m.id == widget.meta.currentModel)
            .map((m) => m.name)
            .firstOrNull ??
        (widget.meta.currentModel.isNotEmpty
            ? widget.meta.currentModel
            : '选择模型');

    final active5h = widget.quotaItems
            .where((q) => !q.disabled && q.window == '5h')
            .firstOrNull ??
        widget.quotaItems.where((q) => !q.disabled).firstOrNull;
    final quotaPillLabel = (active5h != null && active5h.percent != null)
        ? '5h ${(active5h.percent! * 100).round()}%'
        : (widget.quotaLoading ? '查询配额…' : '配额详情');

    final starters = [
      (
        icon: Icons.architecture_rounded,
        title: '项目结构梳理',
        subtitle: '浏览工作区目录并总结核心代码模块',
        prompt: '请帮我梳理并审查当前工作区的整体目录结构与核心模块',
      ),
      (
        icon: Icons.checklist_rounded,
        title: '分步实现计划',
        subtitle: '拆解开发需求并开启实时分步进度追踪',
        prompt: '请先调研代码，再用分步任务规划并执行接下来的改造',
      ),
      (
        icon: Icons.bug_report_outlined,
        title: '诊断日志排查',
        subtitle: '定位编译报错、崩溃日志或性能瓶颈',
        prompt: '请检查工作区内的日志或报错信息，定位根因并修复',
      ),
      (
        icon: Icons.terminal_rounded,
        title: widget.status.sessionActive ? '运行环境检查' : '初始化运行环境',
        subtitle: widget.status.sessionActive
            ? '检查工作区 git 状态与工具链可用性'
            : '前往设置挂载 Ubuntu Chroot 并启动 ACP',
        prompt: '检查当前 git 状态与工具链可用性',
      ),
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Gemini 5.20 Airy Greeting Hero
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.borderEtched),
                      gradient: RadialGradient(
                        center: const Alignment(-0.4, -0.4),
                        radius: 1.2,
                        colors: [
                          p.accent.withAlpha(48),
                          p.surfaceElevated,
                        ],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const ObsidianPrismLogo(size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.status.sessionActive
                              ? _timeGreeting()
                              : '欢迎回到 Antigravity',
                          style: flexStyle(
                            useFlex: widget.useFlex,
                            fontSize: width >= 600 ? 27 : 22.5,
                            wght: 560,
                            rond: 85,
                            wdth: 101,
                            color: p.textPrimary,
                            letterSpacing: -0.35,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.status.sessionActive
                              ? '工作区 ${widget.workspace} 已就绪 · 下方可直接输入或挑选场景'
                              : '请先初始化 Ubuntu Chroot、登录账号并启动 ACP 会话',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. Live Telemetry Pill Bar (never uses baseline alignment on Wrap)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _TelemetryPill(
                    leading: PulseDot(
                      color: widget.status.sessionActive
                          ? p.success
                          : p.warning,
                      pulse: widget.status.sessionActive,
                      size: 6.5,
                    ),
                    label: widget.status.sessionActive
                        ? 'ACP 已连接 · ${_shortWorkspace(widget.workspace)}'
                        : '未启动 ACP · 去设置',
                    onTap: widget.onOpenSettings,
                  ),
                  _TelemetryPill(
                    leading: Icon(Icons.speed_rounded, size: 13.5, color: p.accent),
                    label: quotaPillLabel,
                    onTap: widget.onOpenVial,
                  ),
                  _TelemetryPill(
                    leading: Icon(
                      Icons.schedule_rounded,
                      size: 13.5,
                      color: widget.activeTimerCount > 0
                          ? p.accent
                          : p.textSecondary,
                    ),
                    label: widget.activeTimerCount > 0
                        ? '定时中 (${widget.activeTimerCount})'
                        : '定时任务',
                    highlighted: widget.activeTimerCount > 0,
                    onTap: widget.onOpenTimers,
                  ),
                  _TelemetryPill(
                    leading: Icon(
                      Icons.auto_awesome_outlined,
                      size: 13.5,
                      color: p.accentSecondary,
                    ),
                    label: activeModelName,
                    onTap: widget.onOpenModelPicker,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3. Responsive Expressive Quick-Start Cards (2 cols >= 480px, 1 col mobile)
              LayoutBuilder(
                builder: (ctx, constraints) {
                  final twoCols = constraints.maxWidth >= 480;
                  final itemW = twoCols
                      ? (constraints.maxWidth - 10) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: starters.map((s) {
                      return SizedBox(
                        width: itemW,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            if (!widget.status.sessionActive &&
                                s.title == '初始化运行环境') {
                              widget.onOpenSettings();
                              return;
                            }
                            widget.onSelectStarterPrompt(s.prompt);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: p.borderEtched),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        color: p.accent.withAlpha(24),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        s.icon,
                                        size: 16,
                                        color: p.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        s.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  s.subtitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 16),

              // 4. Compact Activity Trajectory & Quota Telemetry Card
              _buildActivityAndQuotaCard(p, activeModelName),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActivityAndQuotaCard(PrismPalette p, String activeModelName) {
    final now = DateTime.now();
    final int windowDays = _range == _TrajectoryRange.days7
        ? 7
        : (_range == _TrajectoryRange.days30 ? 30 : 112);

    int count = 0;
    final cutoff = now.subtract(Duration(days: windowDays));
    for (final s in widget.sessions) {
      if (_range == _TrajectoryRange.all) {
        count++;
      } else {
        final dt = DateTime.tryParse(s.updatedAt)?.toLocal();
        if (dt != null && !dt.isBefore(cutoff)) count++;
      }
    }

    final preferred = widget.quotaItems.where((q) => !q.disabled).toList();
    final quotaRows = (preferred.isNotEmpty ? preferred : widget.quotaItems)
        .take(3)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.borderEtched),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PrismTopFilament(
            leftFraction: 0.08,
            widthFraction: 0.42,
            opacity: 0.65,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '近期活跃轨迹',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$count 段对话',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: p.selectionWash,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _RangePill(
                            label: '7天',
                            active: _range == _TrajectoryRange.days7,
                            onTap: () => setState(
                              () => _range = _TrajectoryRange.days7,
                            ),
                          ),
                          _RangePill(
                            label: '30天',
                            active: _range == _TrajectoryRange.days30,
                            onTap: () => setState(
                              () => _range = _TrajectoryRange.days30,
                            ),
                          ),
                          _RangePill(
                            label: '全部',
                            active: _range == _TrajectoryRange.all,
                            onTap: () => setState(
                              () => _range = _TrajectoryRange.all,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                SizedBox(
                  height: 68,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _ActivityHeatmapPainter(
                      sessions: widget.sessions,
                      heatLevels: p.heatLevels,
                      windowDays: windowDays,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: p.borderEtched),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '模型配额池',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: widget.quotaLoading ? null : widget.onRefreshQuota,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.quotaLoading)
                              SizedBox(
                                width: 11,
                                height: 11,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: p.accent,
                                ),
                              )
                            else
                              Icon(
                                Icons.refresh_rounded,
                                size: 13,
                                color: p.accent,
                              ),
                            const SizedBox(width: 4),
                            Text(
                              widget.quotaLoading ? '查询中' : '刷新配额',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (quotaRows.isEmpty)
                  InkWell(
                    onTap: widget.onRefreshQuota,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        widget.quotaLoading
                            ? '正在获取账户 5h / 每周配额…'
                            : (widget.quotaError ?? '点击右上角「刷新配额」获取实时状态'),
                        style: TextStyle(
                          color: (widget.quotaError != null)
                              ? p.danger
                              : p.textMuted,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  )
                else
                  ...quotaRows.map((q) {
                    final pct = (q.percent ?? 0.0).clamp(0.0, 1.0);
                    final isClaude = q.group.toLowerCase().contains('claude');
                    final barColor = q.disabled
                        ? p.textMuted
                        : (pct <= 0.15
                            ? p.danger
                            : (isClaude ? p.poolClaude : p.poolGemini));
                    final winTag = q.window == '5h'
                        ? '5h'
                        : (q.window == 'weekly' ? '周' : q.limitName);
                    final cd = _compactCountdown(q.resetAt);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                isClaude ? '✳ ' : '✦ ',
                                style: TextStyle(color: barColor, fontSize: 11),
                              ),
                              Expanded(
                                child: Text(
                                  '${q.group} · $winTag',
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
                                q.disabled ? '已暂停' : q.remaining,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: p.textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (cd.isNotEmpty) ...[
                                const SizedBox(width: 5),
                                Text(
                                  cd,
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    color: p.textMuted,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: q.disabled ? 0.0 : pct,
                              minHeight: 3.5,
                              backgroundColor: p.selectionWash,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(barColor),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: p.codeHeaderBg,
              border: Border(top: BorderSide(color: p.borderEtched)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    (widget.usageUsed != null &&
                            widget.usageSize != null &&
                            widget.usageSize! > 0)
                        ? '上下文 ${_fmtTok(widget.usageUsed!)} / ${_fmtTok(widget.usageSize!)} · $activeModelName'
                        : '主力模型 $activeModelName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: p.textMuted,
                      fontSize: 10.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _BentoFooterPill(
                  label: '光学瓶',
                  icon: Icons.science_outlined,
                  onTap: widget.onOpenVial,
                ),
                const SizedBox(width: 6),
                _BentoFooterPill(
                  label: '周期表',
                  icon: Icons.grid_view_rounded,
                  onTap: widget.onOpenModelPicker,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemetryPill extends StatelessWidget {
  final Widget leading;
  final String label;
  final bool highlighted;
  final VoidCallback onTap;

  const _TelemetryPill({
    required this.leading,
    required this.label,
    this.highlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: highlighted ? p.accent.withAlpha(24) : p.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: highlighted ? p.accent.withAlpha(110) : p.borderEtched,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: highlighted ? p.accent : p.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RangePill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _RangePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
        decoration: BoxDecoration(
          color: active ? p.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: active ? Border.all(color: p.specular, width: 0.6) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? p.textPrimary : p.textMuted,
            fontSize: 10.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _BentoFooterPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _BentoFooterPill({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.borderEtched),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: p.accent),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityHeatmapPainter extends CustomPainter {
  final List<SessionSummary> sessions;
  final List<Color> heatLevels;
  final int windowDays;

  const _ActivityHeatmapPainter({
    required this.sessions,
    required this.heatLevels,
    required this.windowDays,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const int cols = 18;
    const int rows = 5;
    const double gap = 3.0;
    final cellW = (size.width - gap * (cols - 1)) / cols;
    final cellH = (size.height - gap * (rows - 1)) / rows;
    final side = cellW < cellH ? cellW : cellH;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final totalCells = cols * rows;
    final counts = List<int>.filled(totalCells, 0);

    for (final s in sessions) {
      final dt = DateTime.tryParse(s.updatedAt)?.toLocal();
      if (dt == null) continue;
      final day = DateTime(dt.year, dt.month, dt.day);
      final diffDays = today.difference(day).inDays;
      if (diffDays >= 0 && diffDays < totalCells) {
        final idx = totalCells - 1 - diffDays;
        if (idx >= 0 && idx < totalCells) {
          counts[idx]++;
        }
      }
    }

    final startOffsetX = (size.width - (cols * side + gap * (cols - 1))) / 2;

    for (var c = 0; c < cols; c++) {
      for (var r = 0; r < rows; r++) {
        final idx = c * rows + r;
        final daysAgo = totalCells - 1 - idx;
        final count = counts[idx];
        int level;
        if (daysAgo > windowDays && windowDays < 90) {
          level = 0;
        } else if (count >= 5) {
          level = 5;
        } else if (count == 4) {
          level = 4;
        } else if (count == 3) {
          level = 3;
        } else if (count == 2) {
          level = 2;
        } else if (count == 1) {
          level = 1;
        } else {
          level = 0;
        }

        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(
            startOffsetX + c * (side + gap),
            r * (side + gap),
            side,
            side,
          ),
          const Radius.circular(2.6),
        );
        final color = heatLevels[level.clamp(0, heatLevels.length - 1)];
        canvas.drawRRect(rect, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityHeatmapPainter oldDelegate) =>
      oldDelegate.sessions.length != sessions.length ||
      oldDelegate.windowDays != windowDays ||
      oldDelegate.heatLevels != heatLevels;
}
