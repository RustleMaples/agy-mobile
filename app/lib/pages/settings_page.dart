import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../theme/prism_theme.dart';

class SettingsPage extends StatefulWidget {
  final CoreClient client;
  final EnvStatus status;
  final String workspace;
  final bool skipPermissions;
  final PrismThemeId themeId;
  final AppFont appFont;
  final bool showMascots;
  final List<String> logs;
  final String? loginUrl;
  final ValueChanged<PrismThemeId> onThemeChanged;
  final ValueChanged<AppFont> onFontChanged;
  final ValueChanged<bool> onShowMascotsChanged;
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
    required this.logs,
    required this.loginUrl,
    required this.onThemeChanged,
    required this.onFontChanged,
    required this.onShowMascotsChanged,
    required this.onWorkspaceChanged,
    required this.onSkipPermissionsChanged,
    required this.onRefreshStatus,
    required this.onStartSession,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _wsCtrl;
  final _authCodeCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  bool _busy = false;
  late PrismThemeId _themeId;
  late AppFont _appFont;
  late bool _showMascots;
  late bool _skipPermissions;

  @override
  void initState() {
    super.initState();
    _wsCtrl = TextEditingController(text: widget.workspace);
    _themeId = widget.themeId;
    _appFont = widget.appFont;
    _showMascots = widget.showMascots;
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
      appBar: AppBar(
        title: const Text('设置与运行环境'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: widget.onRefreshStatus,
            tooltip: '刷新环境状态',
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  const ObsidianPrismLogo(size: 18),
                  const SizedBox(width: 8),
                  _sectionTitle(p, '外观风格 · ANTIGRAVITY × GEMINI 5.20'),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: PrismThemeId.values.map((id) {
                  final selected = id == _themeId;
                  final preview = PrismPalette.resolve(
                    id,
                    MediaQuery.of(context).platformBrightness,
                  );
                  return InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      setState(() => _themeId = id);
                      widget.onThemeChanged(id);
                    },
                    child: Container(
                      width: 172,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selected ? p.accent : p.borderEtched,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Mini 3-swatch desktop preview strip
                          Container(
                            height: 28,
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: preview.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Row(
                              children: [
                                Container(width: 18, color: preview.sidebar),
                                Expanded(
                                  child: Container(
                                    color: preview.bg,
                                    padding: const EdgeInsets.all(5),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 14,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            color: preview.surface,
                                            borderRadius:
                                                BorderRadius.circular(3),
                                          ),
                                        ),
                                        const Spacer(),
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: preview.accent,
                                            shape: BoxShape.circle,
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
                          const SizedBox(height: 3),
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
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              _sectionTitle(p, '界面与阅读字体'),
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
                      setState(() => _appFont = f);
                      widget.onFontChanged(f);
                    },
                    selectedColor: p.accent.withAlpha(36),
                    backgroundColor: p.surface,
                    side: BorderSide(
                      color: selected ? p.accent : p.borderEtched,
                    ),
                    labelStyle: TextStyle(
                      color: selected ? p.accent : p.textPrimary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: prismSurfaceDecoration(p, radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _appFont.subtitle,
                      style: TextStyle(color: p.textMuted, fontSize: 11.5),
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
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                decoration: prismSurfaceDecoration(p, radius: 18),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '输入框像素桌宠伴侣',
                    style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                  ),
                  subtitle: Text(
                    '在输入框右上缘展示静态 8-bit 像素伙伴（零后台动画开销）',
                    style: TextStyle(color: p.textMuted, fontSize: 11.5),
                  ),
                  value: _showMascots,
                  onChanged: (v) {
                    setState(() => _showMascots = v);
                    widget.onShowMascotsChanged(v);
                  },
                ),
              ),
              const SizedBox(height: 22),
              _sectionTitle(p, 'AGENT 与工作区配置'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: prismSurfaceDecoration(p, radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _wsCtrl,
                      decoration: const InputDecoration(
                        labelText: '默认工作区路径（Chroot 内路径）',
                        hintText: '/sdcard',
                      ),
                      onSubmitted: (v) => widget.onWorkspaceChanged(v.trim()),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '自动跳过工具执行确认',
                        style: TextStyle(color: p.textPrimary, fontSize: 14),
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
                              widget.onWorkspaceChanged(_wsCtrl.text.trim());
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('已保存默认工作区')),
                              );
                            },
                            child: const Text('保存工作区'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _busy ? null : widget.onStartSession,
                            icon: const Icon(Icons.play_arrow_rounded, size: 18),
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
              const SizedBox(height: 22),
              _sectionTitle(p, 'LINUX CHROOT 与 GOOGLE 账号认证'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: prismSurfaceDecoration(p, radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _statusBadge(p, 'Root 权限', widget.status.rootAvailable),
                        _statusBadge(
                            p, 'Ubuntu Rootfs', widget.status.rootfsInstalled),
                        _statusBadge(
                            p, 'Chroot 已挂载', widget.status.chrootMounted),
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
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: p.surfaceElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.accent.withAlpha(110)),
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
                              style: TextStyle(color: p.accent, fontSize: 12),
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
                                      final code = _authCodeCtrl.text.trim();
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
              const SizedBox(height: 22),
              _sectionTitle(p, 'CLI 工具箱与 CHROOT 终端'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: prismSurfaceDecoration(p, radius: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cmd in const [
                          'agy --version',
                          'agy usage --json',
                          'agy mcp list',
                          'agy plugin list',
                          'agy agents list',
                        ])
                          ActionChip(
                            label: Text(
                              cmd,
                              style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11.5,
                              ),
                            ),
                            onPressed: () => _runAction(
                              () => widget.client.execInChroot(cmd),
                              '已下发命令: $cmd',
                            ),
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
                    Container(
                      height: 200,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.codeBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.borderEtched),
                      ),
                      child: ListView.builder(
                        reverse: true,
                        itemCount: widget.logs.length,
                        itemBuilder: (ctx, i) {
                          final line = widget.logs[widget.logs.length - 1 - i];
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
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(PrismPalette p, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'JetBrainsMono',
        color: p.textMuted,
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.7,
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
