import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../services/refresh_rate.dart';
import '../theme/prism_theme.dart';
import '../widgets/m3e_widgets.dart';
import '../widgets/pixel_mascots.dart';

class SettingsPage extends StatefulWidget {
  final CoreClient client;
  final EnvStatus status;
  final String workspace;
  final bool skipPermissions;
  final PrismThemeId themeId;
  final AppFont appFont;
  final bool showMascots;
  final PixelMascotStyle mascotStyle;
  final bool keepScreenAwake;
  final RefreshRateMode refreshRateMode;
  final String chatDensity; // 'compact' | 'comfortable' | 'spacious'
  final List<String> logs;
  final String? loginUrl;
  final ValueChanged<PrismThemeId> onThemeChanged;
  final ValueChanged<AppFont> onFontChanged;
  final ValueChanged<bool> onShowMascotsChanged;
  final ValueChanged<PixelMascotStyle> onMascotStyleChanged;
  final ValueChanged<bool> onKeepScreenAwakeChanged;
  final ValueChanged<RefreshRateMode> onRefreshRateModeChanged;
  final ValueChanged<String> onChatDensityChanged;
  final ValueChanged<String> onWorkspaceChanged;
  final ValueChanged<bool> onSkipPermissionsChanged;
  final VoidCallback onRefreshStatus;
  final VoidCallback onStartSession;

  const SettingsPage({
    super.key,
    required this.client,
    required this.status,
    required this.workspace,
    required this.skipPermissions,
    required this.themeId,
    required this.appFont,
    required this.showMascots,
    required this.mascotStyle,
    required this.keepScreenAwake,
    required this.refreshRateMode,
    required this.chatDensity,
    required this.logs,
    required this.loginUrl,
    required this.onThemeChanged,
    required this.onFontChanged,
    required this.onShowMascotsChanged,
    required this.onMascotStyleChanged,
    required this.onKeepScreenAwakeChanged,
    required this.onRefreshRateModeChanged,
    required this.onChatDensityChanged,
    required this.onWorkspaceChanged,
    required this.onSkipPermissionsChanged,
    required this.onRefreshStatus,
    required this.onStartSession,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const List<String> _presetWorkspaces = [
    '/workspace',
    '/sdcard',
    '/sdcard/Download',
    '/root',
  ];

  late final TextEditingController _wsCtrl;
  final _authCodeCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  bool _busy = false;
  bool _logsExpanded = false;
  late PrismThemeId _themeId;
  late AppFont _appFont;
  late bool _showMascots;
  late PixelMascotStyle _mascotStyle;
  late bool _keepScreenAwake;
  late RefreshRateMode _refreshRateMode;
  late String _chatDensity;
  late bool _skipPermissions;

  @override
  void initState() {
    super.initState();
    _wsCtrl = TextEditingController(text: widget.workspace);
    _themeId = widget.themeId;
    _appFont = widget.appFont;
    _showMascots = widget.showMascots;
    _mascotStyle = widget.mascotStyle;
    _keepScreenAwake = widget.keepScreenAwake;
    _refreshRateMode = widget.refreshRateMode;
    _chatDensity = widget.chatDensity;
    _skipPermissions = widget.skipPermissions;
  }

  @override
  void dispose() {
    _wsCtrl.dispose();
    _authCodeCtrl.dispose();
    _cmdCtrl.dispose();
    super.dispose();
  }

  Future<void> _runAction(Future<void> Function() fn, String okMsg) async {
    setState(() => _busy = true);
    try {
      await fn();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(okMsg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('操作失败: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final useFlex = _appFont == AppFont.googleSansFlex;

    return Scaffold(
      backgroundColor: p.sidebar,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                // Floating Top Header Island
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: islandDecoration(
                      p,
                      radius: 999,
                      shadowScale: 0.8,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                            color: p.textPrimary,
                          ),
                          onPressed: () => Navigator.pop(context),
                          tooltip: '返回',
                        ),
                        Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: p.accent,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            '外观与空间设置',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        PulseDot(
                          color: widget.status.sessionActive
                              ? p.success
                              : p.warning,
                          pulse: widget.status.sessionActive,
                          size: 6.5,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.status.sessionActive ? 'ACP 运行中' : '未启动',
                          style: TextStyle(color: p.textMuted, fontSize: 11),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          icon: Icon(
                            Icons.refresh_rounded,
                            size: 19,
                            color: p.textSecondary,
                          ),
                          onPressed: widget.onRefreshStatus,
                          tooltip: '刷新环境状态',
                        ),
                      ],
                    ),
                  ),
                ),

                // Floating Settings Islands Feed
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
                    children: [
                      // Island 1: Theme Swatches with Miniature Islands Preview
                      _IslandCard(
                        title: '外观主题 · ISLANDS × PRISM',
                        icon: Icons.palette_outlined,
                        child: LayoutBuilder(
                          builder: (ctx, c) {
                            final cols = c.maxWidth >= 560 ? 3 : 2;
                            final cardW =
                                (c.maxWidth - 10 * (cols - 1)) / cols;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: PrismThemeId.values.map((id) {
                                final selected = id == _themeId;
                                final preview = PrismPalette.resolve(
                                  id,
                                  MediaQuery.of(context).platformBrightness,
                                );
                                return SizedBox(
                                  width: cardW,
                                  child: SpringTap(
                                    haptic: true,
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () {
                                      setState(() => _themeId = id);
                                      widget.onThemeChanged(id);
                                    },
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: const EdgeInsets.all(11),
                                      decoration: BoxDecoration(
                                        color: p.surfaceElevated,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: selected
                                              ? p.accent
                                              : p.borderEtched,
                                          width: selected ? 1.6 : 1,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Miniature Islands UI Preview
                                          Container(
                                            height: 36,
                                            padding: const EdgeInsets.all(4),
                                            margin: const EdgeInsets.only(
                                                bottom: 8),
                                            decoration: BoxDecoration(
                                              color: preview.sidebar,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: preview.borderEtched,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                // Mini left sidebar island
                                                Container(
                                                  width: 16,
                                                  decoration: BoxDecoration(
                                                    color: preview.surface,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            5),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                // Mini pure canvas + composer island
                                                Expanded(
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    decoration: BoxDecoration(
                                                      color: preview.bg,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Row(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .end,
                                                      children: [
                                                        Expanded(
                                                          child: Container(
                                                            height: 9,
                                                            decoration:
                                                                BoxDecoration(
                                                              color: preview
                                                                  .surface,
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          4),
                                                              border:
                                                                  Border.all(
                                                                color: preview
                                                                    .borderEtched,
                                                                width: 0.6,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 4),
                                                        Container(
                                                          width: 9,
                                                          height: 9,
                                                          decoration:
                                                              BoxDecoration(
                                                            color:
                                                                preview.accent,
                                                            shape:
                                                                BoxShape.circle,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  id.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              if (selected)
                                                Icon(
                                                  Icons.check_circle_rounded,
                                                  size: 15,
                                                  color: p.accent,
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            id.subtitle,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: p.textMuted,
                                              fontSize: 10.5,
                                              height: 1.3,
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
                      ),
                      const SizedBox(height: 14),

                      // Island 2: Typography & Spatial Density
                      _IslandCard(
                        title: '排版字体与空间留白',
                        icon: Icons.space_dashboard_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: AppFont.values.map((f) {
                                final selected = f == _appFont;
                                return ChoiceChip(
                                  label: Text(f.label),
                                  selected: selected,
                                  onSelected: (_) {
                                    HapticFeedback.selectionClick();
                                    setState(() => _appFont = f);
                                    widget.onFontChanged(f);
                                  },
                                  selectedColor: p.accent.withAlpha(34),
                                  backgroundColor: p.surfaceElevated,
                                  side: BorderSide(
                                    color:
                                        selected ? p.accent : p.borderEtched,
                                  ),
                                  labelStyle: TextStyle(
                                    color:
                                        selected ? p.accent : p.textPrimary,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _appFont.subtitle,
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  RichText(
                                    text: TextSpan(
                                      style: TextStyle(
                                        fontFamily: _appFont.fontFamily,
                                        color: p.textPrimary,
                                        fontSize: 13.5,
                                      ),
                                      children: [
                                        const TextSpan(text: '排版预览：常规中文与 '),
                                        TextSpan(
                                          text: '加粗强调效果 Bold',
                                          style: flexStyle(
                                            useFlex: useFlex,
                                            fontSize: 13.5,
                                            wght: 720,
                                            rond: 60,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '对话画布空间密度',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Row(
                                children: [
                                  _DensityPill(
                                    label: '紧凑 · 高密度',
                                    active: _chatDensity == 'compact',
                                    onTap: () {
                                      setState(() => _chatDensity = 'compact');
                                      widget.onChatDensityChanged('compact');
                                    },
                                  ),
                                  _DensityPill(
                                    label: '标准 · 平衡',
                                    active: _chatDensity == 'comfortable',
                                    onTap: () {
                                      setState(
                                          () => _chatDensity = 'comfortable');
                                      widget
                                          .onChatDensityChanged('comfortable');
                                    },
                                  ),
                                  _DensityPill(
                                    label: '舒展 · 宽适',
                                    active: _chatDensity == 'spacious',
                                    onTap: () {
                                      setState(() => _chatDensity = 'spacious');
                                      widget.onChatDensityChanged('spacious');
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '输入框像素桌宠伴侣',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                '栖居于输入框上方状态栏同排，随思考/命令切换动态动作',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                              value: _showMascots,
                              onChanged: (v) {
                                setState(() => _showMascots = v);
                                widget.onShowMascotsChanged(v);
                              },
                            ),
                            if (_showMascots) ...[
                              const SizedBox(height: 8),
                              LayoutBuilder(
                                builder: (ctx, c) {
                                  final cols = c.maxWidth >= 500 ? 4 : 2;
                                  final cardW =
                                      (c.maxWidth - 8 * (cols - 1)) / cols;
                                  return Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: PixelMascotStyle.values.map((st) {
                                      final sel = st == _mascotStyle;
                                      return SizedBox(
                                        width: cardW,
                                        child: SpringTap(
                                          haptic: true,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          onTap: () {
                                            setState(() => _mascotStyle = st);
                                            widget.onMascotStyleChanged(st);
                                          },
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 160,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: sel
                                                  ? p.accent.withAlpha(24)
                                                  : p.surfaceElevated,
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: sel
                                                    ? p.accent
                                                    : p.borderEtched,
                                                width: sel ? 1.4 : 1,
                                              ),
                                            ),
                                            child: Column(
                                              children: [
                                                SizedBox(
                                                  height: 30,
                                                  child: Center(
                                                    child: PixelMascot(
                                                      style: st,
                                                      mood: sel
                                                          ? MascotMood.working
                                                          : MascotMood.idle,
                                                      interactive: false,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  st.label,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontSize: 11.5,
                                                    fontWeight: sel
                                                        ? FontWeight.w600
                                                        : FontWeight.w500,
                                                  ),
                                                ),
                                                Text(
                                                  st.subtitle,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textMuted,
                                                    fontSize: 10,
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
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Island 2B: Screen Awake & Refresh Rate Performance
                      _IslandCard(
                        title: '性能与屏幕唤醒 · DISPLAY',
                        icon: Icons.bolt_rounded,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '活跃对话期间屏幕常亮',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                '流式输出或存在运行中的定时任务时自动保持亮屏',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                              value: _keepScreenAwake,
                              onChanged: (v) {
                                setState(() => _keepScreenAwake = v);
                                widget.onKeepScreenAwakeChanged(v);
                              },
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '屏幕刷新率调度',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Row(
                                children: RefreshRateMode.values.map((m) {
                                  return _DensityPill(
                                    label: m.label,
                                    active: _refreshRateMode == m,
                                    onTap: () {
                                      setState(() => _refreshRateMode = m);
                                      widget.onRefreshRateModeChanged(m);
                                    },
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _refreshRateMode.subtitle,
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Island 3: Workspace & Agent Execution
                      _IslandCard(
                        title: '工作区目录与 AGENT 策略',
                        icon: Icons.folder_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 7,
                              runSpacing: 7,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: _presetWorkspaces.map((ws) {
                                final active = _wsCtrl.text.trim() == ws;
                                return ChoiceChip(
                                  label: Text(
                                    ws,
                                    style: const TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 11,
                                    ),
                                  ),
                                  selected: active,
                                  onSelected: (_) {
                                    HapticFeedback.selectionClick();
                                    setState(() => _wsCtrl.text = ws);
                                    widget.onWorkspaceChanged(ws);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('已切换默认工作区: $ws')),
                                    );
                                  },
                                  selectedColor: p.accent.withAlpha(32),
                                  backgroundColor: p.surfaceElevated,
                                  side: BorderSide(
                                    color: active ? p.accent : p.borderEtched,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _wsCtrl,
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12.5,
                              ),
                              decoration: const InputDecoration(
                                labelText: '默认工作区路径（Chroot 内路径）',
                                hintText: '/sdcard',
                              ),
                              onSubmitted: (v) =>
                                  widget.onWorkspaceChanged(v.trim()),
                            ),
                            const SizedBox(height: 8),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '自动跳过工具执行确认',
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                '启动 agy acp 时附加 --dangerously-skip-permissions',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                              value: _skipPermissions,
                              onChanged: (v) {
                                setState(() => _skipPermissions = v);
                                widget.onSkipPermissionsChanged(v);
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () {
                                      final ws = _wsCtrl.text.trim();
                                      if (ws.isEmpty) return;
                                      widget.onWorkspaceChanged(ws);
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                            content: Text('已保存默认工作区')),
                                      );
                                    },
                                    child: const Text('保存路径'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed:
                                        _busy ? null : widget.onStartSession,
                                    icon: const Icon(
                                      Icons.play_arrow_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      widget.status.sessionActive
                                          ? '重启 ACP'
                                          : '启动 ACP',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Island 4: Linux Chroot & Google Auth
                      _IslandCard(
                        title: 'LINUX CHROOT 与 GOOGLE 账号认证',
                        icon: Icons.verified_user_outlined,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _statusBadge(
                                  p,
                                  'Root 权限',
                                  widget.status.rootAvailable,
                                ),
                                _statusBadge(
                                  p,
                                  'Ubuntu Rootfs',
                                  widget.status.rootfsInstalled,
                                ),
                                _statusBadge(
                                  p,
                                  'Chroot 已挂载',
                                  widget.status.chrootMounted,
                                ),
                                _statusBadge(
                                  p,
                                  widget.status.agyInstalled
                                      ? 'agy ${widget.status.agyVersion}'
                                      : '未检测到 agy',
                                  widget.status.agyInstalled,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            () => widget.client
                                                .bootstrapRootfs(),
                                            '已开始下载并初始化 Ubuntu Rootfs（见下方日志）',
                                          ),
                                  icon: const Icon(
                                    Icons.download_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('初始化 Ubuntu'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            () => widget.client.mountChroot(),
                                            'Chroot 挂载成功',
                                          ),
                                  icon: const Icon(
                                    Icons.storage_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('挂载 Chroot'),
                                ),
                                ElevatedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            () => widget.client
                                                .startGoogleLogin(),
                                            '已启动 OAuth 登录，请查看下方链接',
                                          ),
                                  icon: const Icon(
                                    Icons.login_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Google OAuth 登录'),
                                ),
                              ],
                            ),
                            if (widget.loginUrl != null &&
                                widget.loginUrl!.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: p.accent.withAlpha(110),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '请在浏览器中打开以下登录链接，并在完成后将授权码或回调 URL 粘贴到下方：',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    SelectableText(
                                      widget.loginUrl!,
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(
                                          text: widget.loginUrl!,
                                        ));
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text('已复制登录链接'),
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 14,
                                      ),
                                      label: const Text('复制链接'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _authCodeCtrl,
                                    decoration: const InputDecoration(
                                      hintText: '粘贴 Google OAuth 授权码 / 回调链接',
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _runAction(
                                            () async {
                                              final code =
                                                  _authCodeCtrl.text.trim();
                                              if (code.isEmpty) {
                                                throw Exception('请先输入授权码');
                                              }
                                              await widget.client
                                                  .submitGoogleAuthCode(code);
                                              _authCodeCtrl.clear();
                                            },
                                            '已提交授权码',
                                          ),
                                  child: const Text('提交'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Island 5: CLI Toolbox & Collapsible Logs
                      _IslandCard(
                        title: 'CLI 工具箱与运行日志',
                        icon: Icons.terminal_rounded,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final cmd in const [
                                  'agy --version',
                                  'agy models',
                                  'agy usage --json',
                                  'agy mcp list',
                                  'agy plugin list',
                                ])
                                  ActionChip(
                                    label: Text(
                                      cmd,
                                      style: const TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    onPressed: () {
                                      setState(() => _logsExpanded = true);
                                      _runAction(
                                        () => widget.client.execInChroot(cmd),
                                        '已下发命令: $cmd',
                                      );
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _cmdCtrl,
                                    decoration: const InputDecoration(
                                      hintText: '在 Ubuntu Chroot 内执行终端命令…',
                                      isDense: true,
                                    ),
                                    onSubmitted: (v) {
                                      if (v.trim().isNotEmpty) {
                                        setState(() => _logsExpanded = true);
                                        _runAction(
                                          () => widget.client
                                              .execInChroot(v.trim()),
                                          '已执行命令',
                                        );
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () {
                                    final v = _cmdCtrl.text.trim();
                                    if (v.isEmpty) return;
                                    setState(() => _logsExpanded = true);
                                    _runAction(
                                      () => widget.client.execInChroot(v),
                                      '已执行命令',
                                    );
                                    _cmdCtrl.clear();
                                  },
                                  child: const Text('运行'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(
                                  () => _logsExpanded = !_logsExpanded),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: p.surfaceElevated,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: p.borderEtched),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.terminal_rounded,
                                      size: 15,
                                      color: p.accent,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '运行日志 (${widget.logs.length} 条)',
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    if (widget.logs.isNotEmpty)
                                      IconButton(
                                        icon: Icon(
                                          Icons.copy_rounded,
                                          size: 15,
                                          color: p.textMuted,
                                        ),
                                        onPressed: () {
                                          Clipboard.setData(ClipboardData(
                                            text: widget.logs.join('\n'),
                                          ));
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                                content: Text('已复制全部日志')),
                                          );
                                        },
                                        visualDensity: VisualDensity.compact,
                                        tooltip: '复制日志',
                                      ),
                                    AnimatedRotation(
                                      turns: _logsExpanded ? 0.5 : 0.0,
                                      duration:
                                          const Duration(milliseconds: 180),
                                      child: Icon(
                                        Icons.expand_more_rounded,
                                        size: 18,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: _logsExpanded
                                  ? Container(
                                      margin: const EdgeInsets.only(top: 8),
                                      height: 210,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: p.codeBg,
                                        borderRadius: BorderRadius.circular(14),
                                        border:
                                            Border.all(color: p.borderEtched),
                                      ),
                                      child: widget.logs.isEmpty
                                          ? Center(
                                              child: Text(
                                                '暂无日志记录',
                                                style: TextStyle(
                                                  color: p.textMuted,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            )
                                          : ListView.builder(
                                              reverse: true,
                                              itemCount: widget.logs.length,
                                              itemBuilder: (ctx, i) {
                                                final line = widget.logs[
                                                    widget.logs.length - 1 - i];
                                                return SelectableText(
                                                  line,
                                                  style: TextStyle(
                                                    fontFamily: 'JetBrainsMono',
                                                    fontSize: 11,
                                                    color: p.textSecondary,
                                                  ),
                                                );
                                              },
                                            ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(PrismPalette p, String label, bool ok) {
    final color = ok ? p.success : p.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withAlpha(85)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _IslandCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _IslandCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Container(
      decoration: islandDecoration(p, radius: 22),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PrismTopFilament(
            leftFraction: 0.08,
            widthFraction: 0.36,
            opacity: 0.55,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: p.accent),
                    const SizedBox(width: 7),
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: p.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DensityPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DensityPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Expanded(
      child: SpringTap(
        haptic: true,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? p.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : p.textSecondary,
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
