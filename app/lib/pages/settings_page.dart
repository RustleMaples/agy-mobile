import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../services/refresh_rate.dart';
import '../theme/prism_theme.dart';
import '../widgets/m3e_widgets.dart';

class SettingsPage extends StatefulWidget {
  final CoreClient client;
  final EnvStatus status;
  final String workspace;
  final bool skipPermissions;
  final PrismThemeId themeId;
  final AppFont appFont;
  final bool keepScreenAwake;
  final RefreshRateMode refreshRateMode;
  final String chatDensity; // 'compact' | 'comfortable' | 'spacious'
  final List<String> logs;
  final String? loginUrl;
  final ValueChanged<PrismThemeId> onThemeChanged;
  final ValueChanged<AppFont> onFontChanged;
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
    required this.keepScreenAwake,
    required this.refreshRateMode,
    required this.chatDensity,
    required this.logs,
    required this.loginUrl,
    required this.onThemeChanged,
    required this.onFontChanged,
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
      backgroundColor: p.bg,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              children: [
                // Flat Google Header Bar
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: p.bg,
                    border: Border(bottom: BorderSide(color: p.borderEtched)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          size: 19,
                          color: p.textPrimary,
                        ),
                        onPressed: () => Navigator.pop(context),
                        tooltip: '返回',
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Settings',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16,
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
                        style: TextStyle(color: p.textMuted, fontSize: 11.5),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: p.textSecondary,
                        ),
                        onPressed: widget.onRefreshStatus,
                        tooltip: '刷新环境状态',
                      ),
                    ],
                  ),
                ),

                // Flat Google Grouped Sections
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                    children: [
                      // Section 1: Appearance (3-Segment Google Picker)
                      _SectionHeader(
                        title: 'Appearance',
                        subtitle: '官方 Google Antigravity 配色与排版选项',
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.borderEtched),
                        ),
                        child: Row(
                          children: PrismThemeId.values.map((id) {
                            return _SegmentedOption(
                              label: id.label,
                              active: id == _themeId,
                              onTap: () {
                                setState(() => _themeId = id);
                                widget.onThemeChanged(id);
                              },
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _themeId.subtitle,
                        style: TextStyle(color: p.textMuted, fontSize: 11.5),
                      ),
                      const SizedBox(height: 16),

                      Text(
                        '字体与阅读密度',
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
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
                            selectedColor: p.selectionWash,
                            backgroundColor: p.surfaceElevated,
                            side: BorderSide(
                              color: selected ? p.accent : p.borderEtched,
                            ),
                            labelStyle: TextStyle(
                              color: selected ? p.accent : p.textPrimary,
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
                          borderRadius: BorderRadius.circular(12),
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
                                      wght: 700,
                                      rond: 40,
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
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.borderEtched),
                        ),
                        child: Row(
                          children: [
                            _SegmentedOption(
                              label: '紧凑',
                              active: _chatDensity == 'compact',
                              onTap: () {
                                setState(() => _chatDensity = 'compact');
                                widget.onChatDensityChanged('compact');
                              },
                            ),
                            _SegmentedOption(
                              label: '标准',
                              active: _chatDensity == 'comfortable',
                              onTap: () {
                                setState(() => _chatDensity = 'comfortable');
                                widget.onChatDensityChanged('comfortable');
                              },
                            ),
                            _SegmentedOption(
                              label: '舒展',
                              active: _chatDensity == 'spacious',
                              onTap: () {
                                setState(() => _chatDensity = 'spacious');
                                widget.onChatDensityChanged('spacious');
                              },
                            ),
                          ],
                        ),
                      ),

                      Divider(height: 34, color: p.borderEtched),

                      // Section 2: Display & Power
                      _SectionHeader(
                        title: 'Display & Power',
                        subtitle: '屏幕唤醒与刷新率策略',
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '活跃对话期间屏幕常亮',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          '流式输出或存在运行中的定时任务时自动保持亮屏',
                          style: TextStyle(color: p.textMuted, fontSize: 12),
                        ),
                        value: _keepScreenAwake,
                        onChanged: (v) {
                          setState(() => _keepScreenAwake = v);
                          widget.onKeepScreenAwakeChanged(v);
                        },
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.borderEtched),
                        ),
                        child: Row(
                          children: RefreshRateMode.values.map((m) {
                            return _SegmentedOption(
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
                        style: TextStyle(color: p.textMuted, fontSize: 11.5),
                      ),

                      Divider(height: 34, color: p.borderEtched),

                      // Section 3: Workspace & Agent Policy
                      _SectionHeader(
                        title: 'Workspace & Agent',
                        subtitle: '工作区默认路径与工具审批策略',
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: _presetWorkspaces.map((ws) {
                          final active = _wsCtrl.text.trim() == ws;
                          return ChoiceChip(
                            label: Text(
                              ws,
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11.5,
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
                            selectedColor: p.selectionWash,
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
                        onSubmitted: (v) => widget.onWorkspaceChanged(v.trim()),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '自动跳过工具执行确认',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          '启动 agy acp 时附加 --dangerously-skip-permissions',
                          style: TextStyle(color: p.textMuted, fontSize: 12),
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
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('已保存默认工作区')),
                                );
                              },
                              child: const Text('保存路径'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _busy ? null : widget.onStartSession,
                              icon: const Icon(Icons.play_arrow_rounded,
                                  size: 18),
                              label: Text(
                                widget.status.sessionActive
                                    ? '重启 ACP'
                                    : '启动 ACP',
                              ),
                            ),
                          ),
                        ],
                      ),

                      Divider(height: 34, color: p.borderEtched),

                      // Section 4: Environment & Google Auth
                      _SectionHeader(
                        title: 'Environment & Runtime',
                        subtitle: 'Ubuntu Chroot 运行环境与 Google OAuth 登录',
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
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
                                      () => widget.client.bootstrapRootfs(),
                                      '已开始下载并初始化 Ubuntu Rootfs（见下方日志）',
                                    ),
                            icon: const Icon(Icons.download_rounded, size: 16),
                            label: const Text('初始化 Ubuntu'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _runAction(
                                      () => widget.client.mountChroot(),
                                      'Chroot 挂载成功',
                                    ),
                            icon: const Icon(Icons.storage_rounded, size: 16),
                            label: const Text('挂载 Chroot'),
                          ),
                          ElevatedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _runAction(
                                      () => widget.client.startGoogleLogin(),
                                      '已启动 OAuth 登录，请查看下方链接',
                                    ),
                            icon: const Icon(Icons.login_rounded, size: 16),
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
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '请在浏览器中打开以下登录链接，并在完成后将授权码或回调 URL 粘贴到下方：',
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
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
                                  Clipboard.setData(
                                      ClipboardData(text: widget.loginUrl!));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('已复制登录链接')),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 14),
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

                      Divider(height: 34, color: p.borderEtched),

                      // Section 5: CLI Toolbox & Diagnostics Logs
                      _SectionHeader(
                        title: 'Diagnostics & CLI',
                        subtitle: 'Chroot 内快捷命令与核心运行日志',
                      ),
                      const SizedBox(height: 10),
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
                                    () => widget.client.execInChroot(v.trim()),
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
                        borderRadius: BorderRadius.circular(12),
                        onTap: () =>
                            setState(() => _logsExpanded = !_logsExpanded),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: p.surfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: p.borderEtched),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.terminal_rounded,
                                  size: 15, color: p.accent),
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
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('已复制全部日志')),
                                    );
                                  },
                                  visualDensity: VisualDensity.compact,
                                  tooltip: '复制日志',
                                ),
                              AnimatedRotation(
                                turns: _logsExpanded ? 0.5 : 0.0,
                                duration: const Duration(milliseconds: 180),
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
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: p.borderEtched),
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
        border: Border.all(color: color.withAlpha(80)),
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

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(color: p.textMuted, fontSize: 12),
        ),
      ],
    );
  }
}

class _SegmentedOption extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentedOption({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;
    return Expanded(
      child: SpringTap(
        haptic: true,
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7.5, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? (isDark ? p.surface : p.bg) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: Colors.black.withAlpha(isDark ? 45 : 14),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: TextStyle(
                color: active ? p.accent : p.textSecondary,
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
