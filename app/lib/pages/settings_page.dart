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
  final List<String> logs;
  final String? loginUrl;
  final ValueChanged<PrismThemeId> onThemeChanged;
  final ValueChanged<AppFont> onFontChanged;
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
    required this.logs,
    required this.loginUrl,
    required this.onThemeChanged,
    required this.onFontChanged,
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

  @override
  void initState() {
    super.initState();
    _wsCtrl = TextEditingController(text: widget.workspace);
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okMsg)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & Environment'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: widget.onRefreshStatus,
            tooltip: 'Refresh status',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(p, 'APPEARANCE · OBSIDIAN PRISM'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: PrismThemeId.values.map((id) {
              final selected = id == widget.themeId;
              final preview = PrismPalette.resolve(
                id,
                MediaQuery.of(context).platformBrightness,
              );
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => widget.onThemeChanged(id),
                child: Container(
                  width: 162,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? p.accent : p.border,
                      width: selected ? 1.6 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: preview.bg,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: preview.accent, width: 2),
                            ),
                          ),
                          const SizedBox(width: 8),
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
                            Icon(Icons.check_circle_rounded, size: 15, color: p.accent),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        id.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AppFont.values.map((f) {
              final selected = f == widget.appFont;
              return ChoiceChip(
                label: Text(f.label),
                selected: selected,
                onSelected: (_) => widget.onFontChanged(f),
                selectedColor: p.accent.withAlpha(38),
                backgroundColor: p.surface,
                side: BorderSide(color: selected ? p.accent : p.border),
              );
            }).toList(),
          ),
          const SizedBox(height: 22),
          _sectionTitle(p, 'AGENT & WORKSPACE'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _wsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Default Workspace (inside chroot)',
                    hintText: '/sdcard',
                  ),
                  onSubmitted: (v) => widget.onWorkspaceChanged(v.trim()),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Skip Tool Permissions',
                    style: TextStyle(color: p.textPrimary, fontSize: 14),
                  ),
                  subtitle: Text(
                    'Pass --dangerously-skip-permissions to agy acp',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                  value: widget.skipPermissions,
                  onChanged: widget.onSkipPermissionsChanged,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          widget.onWorkspaceChanged(_wsCtrl.text.trim());
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Workspace saved')),
                          );
                        },
                        child: const Text('Save Workspace'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busy ? null : widget.onStartSession,
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(widget.status.sessionActive ? 'Restart ACP' : 'Start ACP'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _sectionTitle(p, 'LINUX CHROOT & GOOGLE AUTH'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _statusBadge(p, 'Root', widget.status.rootAvailable),
                    _statusBadge(p, 'Rootfs', widget.status.rootfsInstalled),
                    _statusBadge(p, 'Mounted', widget.status.chrootMounted),
                    _statusBadge(
                      p,
                      widget.status.agyInstalled
                          ? 'agy ${widget.status.agyVersion}'
                          : 'agy missing',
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
                                'Bootstrap started (see logs below)',
                              ),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Bootstrap Ubuntu'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _runAction(
                                () => widget.client.mountChroot(),
                                'Chroot mounted',
                              ),
                      icon: const Icon(Icons.storage_rounded, size: 16),
                      label: const Text('Mount Chroot'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _runAction(
                                () => widget.client.startGoogleLogin(),
                                'OAuth login started — check URL below',
                              ),
                      icon: const Icon(Icons.login_rounded, size: 16),
                      label: const Text('Google OAuth Login'),
                    ),
                  ],
                ),
                if (widget.loginUrl != null && widget.loginUrl!.isNotEmpty) ...[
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
                          'Open this OAuth URL in browser, then paste code below:',
                          style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          widget.loginUrl!,
                          style: TextStyle(color: p.accent, fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: widget.loginUrl!));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('OAuth URL copied')),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 14),
                          label: const Text('Copy URL'),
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
                          hintText: 'Paste Google OAuth code / redirect URL',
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
                                  if (code.isEmpty) throw Exception('Enter auth code first');
                                  await widget.client.submitGoogleAuthCode(code);
                                  _authCodeCtrl.clear();
                                },
                                'Auth code submitted',
                              ),
                      child: const Text('Submit'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          _sectionTitle(p, 'CLI TOOLBOX & CHROOT SHELL'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final cmd in const [
                      'agy --version',
                      'agy mcp list',
                      'agy plugin list',
                      'agy agents list',
                      'agy -p /usage',
                    ])
                      ActionChip(
                        label: Text(cmd, style: const TextStyle(fontSize: 12)),
                        onPressed: () => _runAction(
                          () => widget.client.execInChroot(cmd),
                          'Running: $cmd',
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
                          hintText: 'Run command inside Ubuntu chroot...',
                          isDense: true,
                        ),
                        onSubmitted: (v) {
                          if (v.trim().isNotEmpty) {
                            _runAction(
                              () => widget.client.execInChroot(v.trim()),
                              'Command dispatched',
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
                          'Command dispatched',
                        );
                        _cmdCtrl.clear();
                      },
                      child: const Text('Run'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 200,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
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
    );
  }

  Widget _sectionTitle(PrismPalette p, String text) {
    return Text(
      text,
      style: TextStyle(
        color: p.textSecondary,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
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
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.info_outline_rounded,
              size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(color: p.textPrimary, fontSize: 11.5, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
