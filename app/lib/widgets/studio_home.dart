import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';

/// Tiny static 8-bit pixel companions perched on the right edge of the composer
/// matching `companions.webp` / `social-preview.png` (zero idle CPU cost).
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

      // Ear / crown nubs
      canvas.drawRect(Rect.fromLTWH(ox + px * 2, oy, px * 2, px), earPaint);
      canvas.drawRect(Rect.fromLTWH(ox + px * 6, oy, px * 2, px), earPaint);
      // Head & torso (8x5 pixel grid)
      canvas.drawRect(
        Rect.fromLTWH(ox + px, oy + px, px * 8, px * 5),
        bodyPaint,
      );
      // Tiny side pixel arms
      canvas.drawRect(Rect.fromLTWH(ox, oy + px * 3, px, px), bodyPaint);
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 9, oy + px * 3, px, px),
        bodyPaint,
      );
      // Eyes
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 3, oy + px * 3, px, px * 1.3),
        eyePaint,
      );
      canvas.drawRect(
        Rect.fromLTWH(ox + px * 6, oy + px * 3, px, px * 1.3),
        eyePaint,
      );
      // Feet sitting on composer rim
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
  final bool useFlex;
  final VoidCallback onRefreshQuota;
  final VoidCallback onOpenVial;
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
    required this.useFlex,
    required this.onRefreshQuota,
    required this.onOpenVial,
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
    final twoCol = width >= 680;
    final activeModelName = widget.meta.models
            .where((m) => m.id == widget.meta.currentModel)
            .map((m) => m.name)
            .firstOrNull ??
        (widget.meta.currentModel.isNotEmpty
            ? widget.meta.currentModel
            : '未选定模型');

    final starters = const [
      (label: '审查项目架构', prompt: '请帮我梳理并审查当前工作区的整体目录结构与核心模块'),
      (label: '制定分步计划', prompt: '请先调研代码，再用分步任务规划并执行接下来的改造'),
      (label: '排查近期日志', prompt: '请检查工作区内的日志或报错信息，定位根因并修复'),
      (label: '运行环境自检', prompt: '检查当前 git 状态与工具链可用性'),
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Greeting row + Google 4-dot READY pill
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    widget.status.sessionActive
                        ? _timeGreeting()
                        : '欢迎回到 Antigravity',
                    style: flexStyle(
                      useFlex: widget.useFlex,
                      fontSize: width >= 600 ? 25 : 21,
                      wght: 510,
                      rond: 70,
                      wdth: 101,
                      color: p.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: widget.status.sessionActive
                        ? widget.onOpenVial
                        : widget.onOpenSettings,
                    child: Container(
                      height: 25,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: p.surface.withAlpha(190),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final c in kPrismSpectrum)
                            Container(
                              width: 4.5,
                              height: 4.5,
                              margin: const EdgeInsets.only(right: 3),
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                              ),
                            ),
                          const SizedBox(width: 3),
                          Text(
                            widget.status.sessionActive
                                ? 'WORKSPACE READY'
                                : 'SETUP NEEDED',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10,
                              letterSpacing: 0.4,
                              color: p.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. Monolithic Etched Glass Bento Chassis (matches social-preview.png)
              Container(
                decoration: prismSurfaceDecoration(p, radius: 10),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(-0.75, -0.85),
                            radius: 1.25,
                            colors: [
                              p.ambientGlowA.withAlpha(14),
                              p.ambientGlowB.withAlpha(6),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (twoCol)
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  flex: 62,
                                  child: _buildTrajectoryZone(p, activeModelName),
                                ),
                                Container(width: 1, color: p.borderEtched),
                                Expanded(
                                  flex: 38,
                                  child: _buildQuotaZone(p),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          _buildTrajectoryZone(p, activeModelName),
                          Container(height: 1, color: p.borderEtched),
                          _buildQuotaZone(p),
                        ],

                        // Bottom monolithic footer
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: p.borderEtched),
                            ),
                            color: p.codeHeaderBg,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  (widget.usageUsed != null &&
                                          widget.usageSize != null &&
                                          widget.usageSize! > 0)
                                      ? '上下文 ${_fmtTok(widget.usageUsed!)} / ${_fmtTok(widget.usageSize!)} · 运行健康'
                                      : (widget.status.sessionActive
                                          ? 'ACP 已就绪 · 工作区 ${widget.workspace}'
                                          : '请前往设置页完成 Chroot 与登录配置'),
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
                    const PrismTopFilament(
                      leftFraction: 0.08,
                      widthFraction: 0.40,
                      opacity: 0.72,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // 3. Quiet single-row starter chips
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: starters.map((s) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      if (!widget.status.sessionActive &&
                          s.label == '运行环境自检') {
                        widget.onOpenSettings();
                        return;
                      }
                      widget.onSelectStarterPrompt(s.prompt);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface.withAlpha(180),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: Text(
                        s.label,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrajectoryZone(PrismPalette p, String activeModelName) {
    final now = DateTime.now();
    final int windowDays = _range == _TrajectoryRange.days7
        ? 7
        : (_range == _TrajectoryRange.days30 ? 30 : 112);

    // Count real sessions falling inside selected window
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '活跃轨迹',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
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
                      onTap: () =>
                          setState(() => _range = _TrajectoryRange.days7),
                    ),
                    _RangePill(
                      label: '30天',
                      active: _range == _TrajectoryRange.days30,
                      onTap: () =>
                          setState(() => _range = _TrajectoryRange.days30),
                    ),
                    _RangePill(
                      label: '全部',
                      active: _range == _TrajectoryRange.all,
                      onTap: () =>
                          setState(() => _range = _TrajectoryRange.all),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          SizedBox(
            height: 76,
            width: double.infinity,
            child: CustomPaint(
              painter: _ActivityHeatmapPainter(
                sessions: widget.sessions,
                heatLevels: p.heatLevels,
                windowDays: windowDays,
              ),
            ),
          ),
          const SizedBox(height: 11),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 6,
            children: [
              Text(
                '已记录 $count 段对话轨迹',
                style: flexStyle(
                  useFlex: widget.useFlex,
                  fontSize: 17.5,
                  wght: 580,
                  rond: 60,
                  color: p.textPrimary,
                ),
              ),
              Text(
                '(本地工作区实时同步)',
                style: TextStyle(color: p.textMuted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '主力模型 $activeModelName · 工作区 ${widget.workspace}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaZone(PrismPalette p) {
    // Prefer displaying compact 5h buckets alongside any non-empty quota rows
    final preferred = widget.quotaItems.where((q) => !q.disabled).toList();
    final rows = (preferred.isNotEmpty ? preferred : widget.quotaItems)
        .take(3)
        .toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '5h 配额池余量',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: widget.quotaLoading ? null : widget.onRefreshQuota,
                borderRadius: BorderRadius.circular(4),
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
                      ),
                    if (widget.quotaLoading) const SizedBox(width: 5),
                    Text(
                      widget.quotaLoading
                          ? '刷新中'
                          : (widget.quotaError != null && rows.isEmpty
                              ? '点击重试'
                              : '实时健康'),
                      style: TextStyle(
                        color: widget.quotaError != null && rows.isEmpty
                            ? p.danger
                            : p.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: InkWell(
                onTap: widget.onRefreshQuota,
                borderRadius: BorderRadius.circular(8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.quotaLoading
                        ? '正在查询账户配额池…'
                        : (widget.quotaError ?? '点击右上角实时健康查询配额'),
                    style: TextStyle(color: p.textMuted, fontSize: 11.5),
                  ),
                ),
              ),
            )
          else
            Column(
              children: rows.map((q) {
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
                  padding: const EdgeInsets.only(bottom: 11),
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
                          const SizedBox(width: 6),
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
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: q.disabled ? 0.0 : pct,
                          minHeight: 3,
                          backgroundColor: p.selectionWash,
                          valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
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
          const Radius.circular(2.2),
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
