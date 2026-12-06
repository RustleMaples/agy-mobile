import 'dart:async';

import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';

Future<void> showCommandPalette({
  required BuildContext context,
  required CoreClient client,
  required String workspace,
  required List<SessionSummary> sessions,
  required List<InstalledPluginInfo> plugins,
  required List<StandaloneSkillInfo> skills,
  required VoidCallback onNewConversation,
  required void Function({int tab, String? pluginId}) onOpenCustomizations,
  required VoidCallback onOpenReview,
  required VoidCallback onOpenFiles,
  required VoidCallback onOpenTerminal,
  required VoidCallback onOpenSettings,
  required ValueChanged<SessionSummary> onSelectSession,
  required ValueChanged<String> onOpenFile,
  required ValueChanged<String> onRunSkill,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CommandPaletteDialog(
      client: client,
      workspace: workspace,
      sessions: sessions,
      plugins: plugins,
      skills: skills,
      onNewConversation: onNewConversation,
      onOpenCustomizations: onOpenCustomizations,
      onOpenReview: onOpenReview,
      onOpenFiles: onOpenFiles,
      onOpenTerminal: onOpenTerminal,
      onOpenSettings: onOpenSettings,
      onSelectSession: onSelectSession,
      onOpenFile: onOpenFile,
      onRunSkill: onRunSkill,
    ),
  );
}

class _CommandPaletteDialog extends StatefulWidget {
  final CoreClient client;
  final String workspace;
  final List<SessionSummary> sessions;
  final List<InstalledPluginInfo> plugins;
  final List<StandaloneSkillInfo> skills;
  final VoidCallback onNewConversation;
  final void Function({int tab, String? pluginId}) onOpenCustomizations;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenFiles;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenSettings;
  final ValueChanged<SessionSummary> onSelectSession;
  final ValueChanged<String> onOpenFile;
  final ValueChanged<String> onRunSkill;

  const _CommandPaletteDialog({
    required this.client,
    required this.workspace,
    required this.sessions,
    required this.plugins,
    required this.skills,
    required this.onNewConversation,
    required this.onOpenCustomizations,
    required this.onOpenReview,
    required this.onOpenFiles,
    required this.onOpenTerminal,
    required this.onOpenSettings,
    required this.onSelectSession,
    required this.onOpenFile,
    required this.onRunSkill,
  });

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  String _query = '';
  Timer? _debounce;
  List<WorkspaceFileEntry> _files = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onQueryChanged(String val) {
    setState(() => _query = val.trim());
    _debounce?.cancel();
    if (_query.isEmpty) {
      setState(() => _files = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final hits = await widget.client.listWorkspaceFiles(
          dir: widget.workspace,
          query: _query,
        );
        if (mounted) {
          setState(
              () => _files = hits.where((e) => !e.isDir).take(10).toList());
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final q = _query.toLowerCase();

    final actions = <({String label, IconData icon, VoidCallback run})>[
      (
        label: 'New Conversation',
        icon: Icons.add_comment_outlined,
        run: widget.onNewConversation,
      ),
      (
        label: 'Customizations: Installed',
        icon: Icons.work_outline_rounded,
        run: () => widget.onOpenCustomizations(tab: 1),
      ),
      (
        label: 'Customizations: Marketplace',
        icon: Icons.storefront_outlined,
        run: () => widget.onOpenCustomizations(tab: 0),
      ),
      (
        label: 'Open Review (Git Diff)',
        icon: Icons.difference_outlined,
        run: widget.onOpenReview,
      ),
      (
        label: 'Open Workspace Files',
        icon: Icons.folder_open_outlined,
        run: widget.onOpenFiles,
      ),
      (
        label: 'Open Terminal',
        icon: Icons.terminal_rounded,
        run: widget.onOpenTerminal,
      ),
      (
        label: 'Open Settings',
        icon: Icons.settings_outlined,
        run: widget.onOpenSettings,
      ),
    ];

    final items = <({String title, String sub, IconData icon, VoidCallback run})>[];

    for (final a in actions) {
      if (q.isEmpty || a.label.toLowerCase().contains(q)) {
        items.add((
          title: a.label,
          sub: 'Action',
          icon: a.icon,
          run: a.run,
        ));
      }
    }
    for (final f in _files) {
      items.add((
        title: f.name,
        sub: f.path,
        icon: Icons.description_outlined,
        run: () => widget.onOpenFile(f.path),
      ));
    }
    for (final s in widget.sessions
        .where((s) =>
            q.isEmpty ||
            s.title.toLowerCase().contains(q) ||
            s.cwd.toLowerCase().contains(q))
        .take(8)) {
      items.add((
        title: s.title.isNotEmpty ? s.title : s.sessionId,
        sub: 'Conversation · ${s.cwd}',
        icon: Icons.chat_bubble_outline_rounded,
        run: () => widget.onSelectSession(s),
      ));
    }
    for (final pl in widget.plugins
        .where((pl) =>
            q.isNotEmpty &&
            (pl.displayName.toLowerCase().contains(q) ||
                pl.name.toLowerCase().contains(q)))
        .take(5)) {
      items.add((
        title: pl.displayName,
        sub: 'Plugin · ${pl.scope}',
        icon: Icons.extension_outlined,
        run: () => widget.onOpenCustomizations(tab: 1, pluginId: pl.dir),
      ));
    }
    for (final sk in widget.skills
        .where((sk) =>
            !sk.disableSlashCommand &&
            q.isNotEmpty &&
            sk.name.toLowerCase().contains(q))
        .take(5)) {
      items.add((
        title: '/${sk.name}',
        sub: sk.description,
        icon: Icons.bolt_rounded,
        run: () => widget.onRunSkill('/${sk.name} '),
      ));
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                autofocus: true,
                onChanged: _onQueryChanged,
                style: TextStyle(color: p.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search conversations, files, plugins, or commands…',
                  prefixIcon: Icon(Icons.search_rounded,
                      size: 18, color: p.textMuted),
                ),
              ),
            ),
            Divider(height: 1, color: p.borderEtched),
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (ctx, i) {
                  final it = items[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(it.icon, size: 16, color: p.accent),
                    title: Text(
                      it.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textPrimary, fontSize: 13),
                    ),
                    subtitle: Text(
                      it.sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textMuted, fontSize: 11.5),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      it.run();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
