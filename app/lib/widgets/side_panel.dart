import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core_client.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';
import 'chat_widgets.dart';
import 'mcp_app_webview.dart';

class SidePanel extends StatefulWidget {
  final CoreClient client;
  final String workspace;
  final String? sessionId;
  final List<SidePanelTab> tabs;
  final int activeIndex;
  final bool maximized;
  final bool isFullScreenPhone;
  final List<ArtifactItem> artifacts;
  final List<McpAppTool> auxPaneApps;
  final List<({InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view})>
      auxPaneSidecars;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<int> onCloseTab;
  final ValueChanged<int> onPromotePreviewTab;
  final VoidCallback onAddNewTab;
  final VoidCallback onToggleMaximize;
  final VoidCallback onClosePanel;
  final ValueChanged<SidePanelTab> onReplaceTab;
  final ValueChanged<String> onOpenFile;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final ValueChanged<McpAppTool> onOpenMcpApp;
  final void Function(InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view)
      onOpenSidecar;
  final void Function(String text, {bool startNew}) onSendMessage;
  final void Function(String label, String text) onUpdateModelContext;
  final ValueChanged<String> onQuoteText;
  final ValueChanged<String> onOpenUrl;

  const SidePanel({
    super.key,
    required this.client,
    required this.workspace,
    this.sessionId,
    required this.tabs,
    required this.activeIndex,
    required this.maximized,
    this.isFullScreenPhone = false,
    required this.artifacts,
    required this.auxPaneApps,
    required this.auxPaneSidecars,
    required this.onSelectTab,
    required this.onCloseTab,
    required this.onPromotePreviewTab,
    required this.onAddNewTab,
    required this.onToggleMaximize,
    required this.onClosePanel,
    required this.onReplaceTab,
    required this.onOpenFile,
    required this.onOpenArtifact,
    required this.onOpenMcpApp,
    required this.onOpenSidecar,
    required this.onSendMessage,
    required this.onUpdateModelContext,
    required this.onQuoteText,
    required this.onOpenUrl,
  });

  @override
  State<SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends State<SidePanel> {
  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final idx = widget.tabs.isEmpty
        ? -1
        : widget.activeIndex.clamp(0, widget.tabs.length - 1);
    final activeTab = idx >= 0 ? widget.tabs[idx] : null;

    return Container(
      decoration: BoxDecoration(
        color: p.bg,
        border: widget.isFullScreenPhone || widget.maximized
            ? null
            : Border(left: BorderSide(color: p.borderEtched, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Tab Strip + Controls
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: p.sidebar,
              border: Border(bottom: BorderSide(color: p.borderEtched)),
            ),
            child: Row(
              children: [
                if (widget.isFullScreenPhone)
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded,
                        size: 18, color: p.textPrimary),
                    onPressed: widget.onClosePanel,
                    visualDensity: VisualDensity.compact,
                    tooltip: '返回对话',
                  ),
                Expanded(
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    itemCount: widget.tabs.length + 1,
                    itemBuilder: (ctx, i) {
                      if (i == widget.tabs.length) {
                        return Center(
                          child: IconButton(
                            onPressed: widget.onAddNewTab,
                            icon: Icon(Icons.add_rounded,
                                size: 17, color: p.textMuted),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'New Tab',
                          ),
                        );
                      }
                      final tab = widget.tabs[i];
                      final active = i == idx;
                      return GestureDetector(
                        onTap: () => widget.onSelectTab(i),
                        onDoubleTap: () => widget.onPromotePreviewTab(i),
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 2, vertical: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: active
                                ? p.bg
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: active
                                ? Border.all(color: p.borderEtched)
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _iconForKind(tab.kind),
                                size: 13.5,
                                color: active ? p.accent : p.textMuted,
                              ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 130),
                                child: Text(
                                  tab.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: active
                                        ? p.textPrimary
                                        : p.textSecondary,
                                    fontSize: 12,
                                    fontWeight: active
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                    fontStyle: tab.isPreview
                                        ? FontStyle.italic
                                        : FontStyle.normal,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                borderRadius: BorderRadius.circular(4),
                                onTap: () => widget.onCloseTab(i),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(Icons.close_rounded,
                                      size: 13, color: p.textMuted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (!widget.isFullScreenPhone)
                  IconButton(
                    icon: Icon(
                      widget.maximized
                          ? Icons.close_fullscreen_rounded
                          : Icons.open_in_full_rounded,
                      size: 16,
                      color: p.textSecondary,
                    ),
                    onPressed: widget.onToggleMaximize,
                    visualDensity: VisualDensity.compact,
                    tooltip: widget.maximized ? 'Restore Pane' : 'Maximize Pane',
                  ),
                IconButton(
                  icon: Icon(Icons.view_sidebar_outlined,
                      size: 17, color: p.textSecondary),
                  onPressed: widget.onClosePanel,
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Close Side Panel',
                ),
              ],
            ),
          ),

          // Active Tab Body
          Expanded(
            child: activeTab == null
                ? const SizedBox.shrink()
                : KeyedSubtree(
                    key: ValueKey('${activeTab.id}:${activeTab.kind.name}:${activeTab.filePath ?? activeTab.artifactPath ?? activeTab.url ?? ''}'),
                    child: _buildTabBody(activeTab),
                  ),
          ),
        ],
      ),
    );
  }

  IconData _iconForKind(SidePanelTabKind kind) {
    switch (kind) {
      case SidePanelTabKind.newTab:
        return Icons.tab_rounded;
      case SidePanelTabKind.review:
        return Icons.difference_outlined;
      case SidePanelTabKind.files:
        return Icons.folder_open_outlined;
      case SidePanelTabKind.fileView:
        return Icons.code_rounded;
      case SidePanelTabKind.terminal:
        return Icons.terminal_rounded;
      case SidePanelTabKind.browser:
        return Icons.language_rounded;
      case SidePanelTabKind.artifact:
        return Icons.menu_book_outlined;
      case SidePanelTabKind.mcpApp:
        return Icons.widgets_outlined;
      case SidePanelTabKind.sidecar:
        return Icons.bolt_rounded;
    }
  }

  Widget _buildTabBody(SidePanelTab tab) {
    switch (tab.kind) {
      case SidePanelTabKind.newTab:
        return _NewTabView(
          client: widget.client,
          workspace: widget.workspace,
          artifacts: widget.artifacts,
          auxPaneApps: widget.auxPaneApps,
          auxPaneSidecars: widget.auxPaneSidecars,
          onOpenReview: () => widget.onReplaceTab(
            SidePanelTab(
              id: tab.id,
              kind: SidePanelTabKind.review,
              title: 'Review',
            ),
          ),
          onOpenFiles: () => widget.onReplaceTab(
            SidePanelTab(
              id: tab.id,
              kind: SidePanelTabKind.files,
              title: 'Files',
            ),
          ),
          onOpenTerminal: () => widget.onReplaceTab(
            SidePanelTab(
              id: tab.id,
              kind: SidePanelTabKind.terminal,
              title: 'Terminal',
            ),
          ),
          onOpenBrowser: (url) => widget.onReplaceTab(
            SidePanelTab(
              id: tab.id,
              kind: SidePanelTabKind.browser,
              title: 'Browser',
              url: url,
            ),
          ),
          onOpenFile: widget.onOpenFile,
          onOpenArtifact: widget.onOpenArtifact,
          onOpenMcpApp: widget.onOpenMcpApp,
          onOpenSidecar: widget.onOpenSidecar,
        );
      case SidePanelTabKind.review:
        return _GitReviewView(
          client: widget.client,
          workspace: widget.workspace,
          onQuoteText: widget.onQuoteText,
        );
      case SidePanelTabKind.files:
        return _FilesBrowserView(
          client: widget.client,
          initialDir: widget.workspace,
          onOpenFile: widget.onOpenFile,
        );
      case SidePanelTabKind.fileView:
        return _FileViewerView(
          client: widget.client,
          filePath: tab.filePath ?? '',
          onQuoteText: widget.onQuoteText,
        );
      case SidePanelTabKind.terminal:
        return _TerminalView(
          client: widget.client,
          cwd: widget.workspace,
        );
      case SidePanelTabKind.browser:
        return _BrowserView(initialUrl: tab.url ?? 'https://www.google.com');
      case SidePanelTabKind.artifact:
        return _ArtifactViewerView(
          client: widget.client,
          artifactPath: tab.artifactPath ?? '',
          onQuoteText: widget.onQuoteText,
        );
      case SidePanelTabKind.mcpApp:
        final tool = tab.mcpAppTool!;
        return McpAppWebView(
          client: widget.client,
          tool: tool,
          mode: tab.filePath != null
              ? McpAppSurfaceMode.file
              : McpAppSurfaceMode.auxPane,
          initialArgs: tab.mcpInitialArgs,
          initialResult: tab.mcpInitialResult,
          onSendMessage: widget.onSendMessage,
          onUpdateModelContext: widget.onUpdateModelContext,
          onOpenUrl: widget.onOpenUrl,
          onOpenFileUri: (uri) {
            final clean =
                uri.startsWith('file://') ? uri.substring(7) : uri;
            widget.onOpenFile(clean);
          },
        );
      case SidePanelTabKind.sidecar:
        return SidecarWebView(
          client: widget.client,
          sidecarId: tab.sidecarId ?? 'sidecar',
          sidecarDir: tab.sidecarDir ?? '',
          viewPath: tab.sidecarViewPath ?? '/',
          sessionId: widget.sessionId,
        );
    }
  }
}

class _NewTabView extends StatefulWidget {
  final CoreClient client;
  final String workspace;
  final List<ArtifactItem> artifacts;
  final List<McpAppTool> auxPaneApps;
  final List<({InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view})>
      auxPaneSidecars;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenFiles;
  final VoidCallback onOpenTerminal;
  final ValueChanged<String> onOpenBrowser;
  final ValueChanged<String> onOpenFile;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final ValueChanged<McpAppTool> onOpenMcpApp;
  final void Function(InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view)
      onOpenSidecar;

  const _NewTabView({
    required this.client,
    required this.workspace,
    required this.artifacts,
    required this.auxPaneApps,
    required this.auxPaneSidecars,
    required this.onOpenReview,
    required this.onOpenFiles,
    required this.onOpenTerminal,
    required this.onOpenBrowser,
    required this.onOpenFile,
    required this.onOpenArtifact,
    required this.onOpenMcpApp,
    required this.onOpenSidecar,
  });

  @override
  State<_NewTabView> createState() => _NewTabViewState();
}

class _NewTabViewState extends State<_NewTabView> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<WorkspaceFileEntry> _fileMatches = const [];
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String val) {
    setState(() => _query = val.trim());
    _debounce?.cancel();
    if (_query.isEmpty) {
      setState(() => _fileMatches = const []);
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
              () => _fileMatches = hits.where((e) => !e.isDir).take(12).toList());
        }
      } catch (_) {}
    });
  }

  bool _looksLikeUrl(String q) {
    if (q.contains(' ')) return false;
    return q.startsWith('http://') ||
        q.startsWith('https://') ||
        RegExp(r'^[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}(/.*)?$').hasMatch(q);
  }

  void _submit() {
    if (_query.isEmpty) return;
    if (_looksLikeUrl(_query)) {
      final url = _query.startsWith('http') ? _query : 'https://$_query';
      widget.onOpenBrowser(url);
    } else if (_fileMatches.isNotEmpty) {
      widget.onOpenFile(_fileMatches.first.path);
    } else {
      widget.onOpenBrowser(
        'https://www.google.com/search?q=${Uri.encodeComponent(_query)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _ctrl,
                  onChanged: _onChanged,
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Search or enter a URL',
                    prefixIcon: Icon(Icons.search_rounded,
                        size: 18, color: p.textMuted),
                    filled: true,
                    fillColor: p.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: p.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: p.accent, width: 1.4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_query.isNotEmpty) ...[
                  if (_looksLikeUrl(_query))
                    _NewTabActionRow(
                      icon: Icons.open_in_browser_rounded,
                      label:
                          'Open ${_query.startsWith('http') ? _query : 'https://$_query'}',
                      onTap: () => widget.onOpenBrowser(
                        _query.startsWith('http') ? _query : 'https://$_query',
                      ),
                    )
                  else
                    _NewTabActionRow(
                      icon: Icons.travel_explore_rounded,
                      label: 'Search Google for "$_query"',
                      onTap: () => widget.onOpenBrowser(
                        'https://www.google.com/search?q=${Uri.encodeComponent(_query)}',
                      ),
                    ),
                  if (_fileMatches.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Files',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final f in _fileMatches)
                      _NewTabActionRow(
                        icon: Icons.insert_drive_file_outlined,
                        label: f.name,
                        onTap: () => widget.onOpenFile(f.path),
                      ),
                  ],
                ] else ...[
                  _NewTabActionRow(
                    icon: Icons.difference_outlined,
                    label: 'Review',
                    onTap: widget.onOpenReview,
                  ),
                  _NewTabActionRow(
                    icon: Icons.description_outlined,
                    label: 'Open File',
                    onTap: widget.onOpenFiles,
                  ),
                  _NewTabActionRow(
                    icon: Icons.terminal_rounded,
                    label: 'Terminal',
                    onTap: widget.onOpenTerminal,
                  ),
                  _NewTabActionRow(
                    icon: Icons.language_rounded,
                    label: 'Browser',
                    onTap: () => widget.onOpenBrowser('https://www.google.com'),
                  ),
                  if (widget.auxPaneApps.isNotEmpty ||
                      widget.auxPaneSidecars.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Plugins',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final app in widget.auxPaneApps)
                      _NewTabActionRow(
                        icon: Icons.widgets_outlined,
                        label: app.labelFor('aux_pane'),
                        onTap: () => widget.onOpenMcpApp(app),
                      ),
                    for (final sc in widget.auxPaneSidecars)
                      _NewTabActionRow(
                        icon: Icons.bolt_rounded,
                        label: sc.view.title.isNotEmpty
                            ? sc.view.title
                            : sc.sidecar.displayName,
                        onTap: () => widget.onOpenSidecar(
                            sc.plugin, sc.sidecar, sc.view),
                      ),
                  ],
                  if (widget.artifacts.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Text(
                          'Artifacts',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${widget.artifacts.length}',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.placeholder,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final a in widget.artifacts)
                      _NewTabActionRow(
                        icon: a.filename.toLowerCase().contains('walkthrough')
                            ? Icons.menu_book_outlined
                            : Icons.article_outlined,
                        label: a.title,
                        onTap: () => widget.onOpenArtifact(a),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _NewTabActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _NewTabActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 16, color: p.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textPrimary, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GitReviewView extends StatefulWidget {
  final CoreClient client;
  final String workspace;
  final ValueChanged<String> onQuoteText;

  const _GitReviewView({
    required this.client,
    required this.workspace,
    required this.onQuoteText,
  });

  @override
  State<_GitReviewView> createState() => _GitReviewViewState();
}

class _GitReviewViewState extends State<_GitReviewView> {
  GitReviewData? _data;
  bool _loading = true;
  int _selectedFile = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await widget.client.getGitReview(workspace: widget.workspace);
      if (mounted) {
        setState(() {
          _data = d;
          _loading = false;
          if (_selectedFile >= d.files.length) _selectedFile = 0;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: p.accent));
    }
    final data = _data;
    if (data == null || !data.isGitRepo) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.difference_outlined, size: 32, color: p.textMuted),
            const SizedBox(height: 10),
            Text(
              '当前工作区不是 Git 仓库',
              style: TextStyle(color: p.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('刷新'),
            ),
          ],
        ),
      );
    }
    if (data.files.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline_rounded,
                size: 32, color: p.success),
            const SizedBox(height: 10),
            Text(
              '${data.branch.isNotEmpty ? data.branch : 'Working tree'} 无未提交更改',
              style: TextStyle(color: p.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: const Text('刷新'),
            ),
          ],
        ),
      );
    }

    final file = data.files[_selectedFile.clamp(0, data.files.length - 1)];
    final lines = file.diff.split('\n');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.borderEtched)),
          ),
          child: Row(
            children: [
              Icon(Icons.account_tree_outlined, size: 14, color: p.textMuted),
              const SizedBox(width: 6),
              Text(
                data.branch.isNotEmpty ? data.branch : 'HEAD',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: p.textPrimary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${data.files.length} files',
                style: TextStyle(color: p.textMuted, fontSize: 11.5),
              ),
              const SizedBox(width: 8),
              Text(
                '+${data.totalAdded}',
                style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.success,
                    fontSize: 11.5),
              ),
              const SizedBox(width: 4),
              Text(
                '-${data.totalDeleted}',
                style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.danger,
                    fontSize: 11.5),
              ),
              const Spacer(),
              IconButton(
                onPressed: _load,
                icon: Icon(Icons.refresh_rounded,
                    size: 16, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
                tooltip: '刷新 Diff',
              ),
            ],
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            itemCount: data.files.length,
            itemBuilder: (_, i) {
              final f = data.files[i];
              final sel = i == _selectedFile;
              final base = f.path.split('/').last;
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(7),
                  onTap: () => setState(() => _selectedFile = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: sel ? p.surfaceElevated : p.surface,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                          color: sel ? p.accent : p.borderEtched),
                    ),
                    alignment: Alignment.center,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          base,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: sel ? p.textPrimary : p.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '+${f.added}/-${f.deleted}',
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.textMuted,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.codeHeaderBg,
            border: Border(
              top: BorderSide(color: p.borderEtched),
              bottom: BorderSide(color: p.borderEtched),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  file.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
              TextButton(
                onPressed: () =>
                    widget.onQuoteText('Diff of ${file.path}:\n```diff\n${file.diff}\n```'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('Quote', style: TextStyle(fontSize: 11)),
              ),
              IconButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: file.diff));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已复制 Diff')),
                  );
                },
                icon: Icon(Icons.copy_rounded, size: 14, color: p.textMuted),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: p.codeBg,
            child: ListView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: lines.length,
              itemBuilder: (_, i) {
                final line = lines[i];
                Color? bg;
                Color fg = p.textSecondary;
                if (line.startsWith('+') && !line.startsWith('+++')) {
                  bg = p.success.withAlpha(24);
                  fg = p.success;
                } else if (line.startsWith('-') && !line.startsWith('---')) {
                  bg = p.danger.withAlpha(24);
                  fg = p.danger;
                } else if (line.startsWith('@@')) {
                  fg = p.accent;
                }
                return Container(
                  color: bg,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  child: SelectableText(
                    line,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11.5,
                      color: fg,
                      height: 1.45,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _FilesBrowserView extends StatefulWidget {
  final CoreClient client;
  final String initialDir;
  final ValueChanged<String> onOpenFile;

  const _FilesBrowserView({
    required this.client,
    required this.initialDir,
    required this.onOpenFile,
  });

  @override
  State<_FilesBrowserView> createState() => _FilesBrowserViewState();
}

class _FilesBrowserViewState extends State<_FilesBrowserView> {
  late String _currentDir;
  String _query = '';
  List<WorkspaceFileEntry> _entries = const [];
  bool _loading = true;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _currentDir = widget.initialDir;
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.client.listWorkspaceFiles(
        dir: _currentDir,
        query: _query,
      );
      if (mounted) {
        setState(() {
          _entries = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goUp() {
    if (_currentDir == '/' || _currentDir.isEmpty) return;
    final parts =
        _currentDir.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.length <= 1) {
      _currentDir = '/';
    } else {
      parts.removeLast();
      _currentDir = '/${parts.join('/')}';
    }
    _query = '';
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: Row(
            children: [
              IconButton(
                onPressed: _currentDir == '/' ? null : _goUp,
                icon: Icon(Icons.arrow_upward_rounded,
                    size: 16, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
                tooltip: '上一级',
              ),
              Expanded(
                child: Text(
                  _currentDir,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ),
              IconButton(
                onPressed: _load,
                icon: Icon(Icons.refresh_rounded,
                    size: 16, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: SizedBox(
            height: 34,
            child: TextField(
              onChanged: (v) {
                _query = v.trim();
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 220), _load);
              },
              style: TextStyle(color: p.textPrimary, fontSize: 12.5),
              decoration: InputDecoration(
                hintText: 'Search files in directory…',
                hintStyle: TextStyle(color: p.placeholder, fontSize: 12),
                prefixIcon:
                    Icon(Icons.search_rounded, size: 15, color: p.textMuted),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
              ),
            ),
          ),
        ),
        Divider(height: 1, color: p.borderEtched),
        Expanded(
          child: _loading
              ? Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: p.accent))
              : _entries.isEmpty
                  ? Center(
                      child: Text(
                        '目录为空',
                        style: TextStyle(color: p.textMuted, fontSize: 12.5),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _entries.length,
                      itemBuilder: (_, i) {
                        final e = _entries[i];
                        return InkWell(
                          onTap: () {
                            if (e.isDir) {
                              _currentDir = e.path;
                              _query = '';
                              _load();
                            } else {
                              widget.onOpenFile(e.path);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            child: Row(
                              children: [
                                Icon(
                                  e.isDir
                                      ? Icons.folder_outlined
                                      : Icons.insert_drive_file_outlined,
                                  size: 16,
                                  color: e.isDir ? p.accent : p.textMuted,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    e.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                if (!e.isDir)
                                  Text(
                                    _fmtBytes(e.size),
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      color: p.textMuted,
                                      fontSize: 10.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  String _fmtBytes(int b) {
    if (b >= 1024 * 1024) return '${(b / (1024 * 1024)).toStringAsFixed(1)}M';
    if (b >= 1024) return '${(b / 1024).round()}K';
    return '${b}B';
  }
}

class _FileViewerView extends StatefulWidget {
  final CoreClient client;
  final String filePath;
  final ValueChanged<String> onQuoteText;

  const _FileViewerView({
    required this.client,
    required this.filePath,
    required this.onQuoteText,
  });

  @override
  State<_FileViewerView> createState() => _FileViewerViewState();
}

class _FileViewerViewState extends State<_FileViewerView> {
  WorkspaceFileContent? _file;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final f = await widget.client.readWorkspaceFile(widget.filePath);
      if (mounted) {
        setState(() {
          _file = f;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: p.accent));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(_error!, style: TextStyle(color: p.danger, fontSize: 12)),
        ),
      );
    }
    final file = _file!;
    final isMd = widget.filePath.toLowerCase().endsWith('.md');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.borderEtched)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  file.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textSecondary,
                    fontSize: 11,
                  ),
                ),
              ),
              if (!file.isBinary) ...[
                TextButton(
                  onPressed: () {
                    final snippet = file.content.length > 2000
                        ? '${file.content.substring(0, 2000)}\n...'
                        : file.content;
                    widget.onQuoteText('File `${file.path}`:\n```\n$snippet\n```');
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Quote', style: TextStyle(fontSize: 11)),
                ),
                IconButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: file.content));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已复制文件内容')),
                    );
                  },
                  icon: Icon(Icons.copy_rounded, size: 15, color: p.textMuted),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: file.isBinary
              ? Center(
                  child: Text(
                    '二进制文件 (${file.size} bytes)，暂不支持纯文本预览',
                    style: TextStyle(color: p.textMuted, fontSize: 12.5),
                  ),
                )
              : isMd
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: SelectionArea(
                        child: MarkdownBody(
                          data: file.content,
                          styleSheet: MarkdownStyleSheet.fromTheme(
                            Theme.of(context),
                          ),
                          builders: {
                            'pre': PrismCodeBlockBuilder(
                              palette: p,
                              onCopy: (c) =>
                                  Clipboard.setData(ClipboardData(text: c)),
                            ),
                          },
                        ),
                      ),
                    )
                  : Container(
                      color: p.codeBg,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SelectableText(
                            file.content,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              color: p.textPrimary,
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
        ),
      ],
    );
  }
}

class _ArtifactViewerView extends StatefulWidget {
  final CoreClient client;
  final String artifactPath;
  final ValueChanged<String> onQuoteText;

  const _ArtifactViewerView({
    required this.client,
    required this.artifactPath,
    required this.onQuoteText,
  });

  @override
  State<_ArtifactViewerView> createState() => _ArtifactViewerViewState();
}

class _ArtifactViewerViewState extends State<_ArtifactViewerView> {
  String _content = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final f = await widget.client.readWorkspaceFile(widget.artifactPath);
      if (mounted) {
        setState(() {
          _content = f.content;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _content = '读取 Artifact 失败: $e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    if (_loading) {
      return Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: p.accent));
    }
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.borderEtched)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.artifactPath.split('/').last,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => widget.onQuoteText(_content),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('Quote', style: TextStyle(fontSize: 11)),
              ),
              IconButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: _content)),
                icon: Icon(Icons.copy_rounded, size: 15, color: p.textMuted),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectionArea(
              child: MarkdownBody(
                data: _content,
                styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)),
                builders: {
                  'pre': PrismCodeBlockBuilder(
                    palette: p,
                    onCopy: (c) => Clipboard.setData(ClipboardData(text: c)),
                  ),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TerminalView extends StatefulWidget {
  final CoreClient client;
  final String cwd;

  const _TerminalView({required this.client, required this.cwd});

  @override
  State<_TerminalView> createState() => _TerminalViewState();
}

class _TerminalViewState extends State<_TerminalView> {
  final _cmdCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<({String cmd, String out, bool ok})> _history = [];
  bool _running = false;

  @override
  void dispose() {
    _cmdCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _run([String? preset]) async {
    final cmd = (preset ?? _cmdCtrl.text).trim();
    if (cmd.isEmpty || _running) return;
    if (preset == null) _cmdCtrl.clear();
    setState(() => _running = true);
    try {
      final res =
          await widget.client.runTerminalCommand(cmd, cwd: widget.cwd);
      if (!mounted) return;
      setState(() {
        _history.add((cmd: cmd, out: res.output, ok: res.ok));
        _running = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _history.add((cmd: cmd, out: e.toString(), ok: false));
        _running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.borderEtched)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final cmd in const [
                  'git status',
                  'git diff --stat',
                  'ls -la',
                  'agy --version',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: OutlinedButton(
                      onPressed: _running ? null : () => _run(cmd),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        cmd,
                        style: const TextStyle(
                            fontFamily: 'JetBrainsMono', fontSize: 11),
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => setState(() => _history.clear()),
                  icon: Icon(Icons.delete_outline_rounded,
                      size: 16, color: p.textMuted),
                  visualDensity: VisualDensity.compact,
                  tooltip: '清空',
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Container(
            color: p.codeBg,
            child: _history.isEmpty
                ? Center(
                    child: Text(
                      'Chroot Terminal (${widget.cwd})\n输入命令并按回车执行',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: p.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount: _history.length,
                    itemBuilder: (_, i) {
                      final h = _history[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '\$ ${h.cmd}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                color: p.accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (h.out.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              SelectableText(
                                h.out,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  color: h.ok ? p.textPrimary : p.textSecondary,
                                  fontSize: 11.5,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(top: BorderSide(color: p.borderEtched)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cmdCtrl,
                  onSubmitted: (_) => _run(),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textPrimary,
                    fontSize: 12.5,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Enter shell command…',
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _running ? null : () => _run(),
                style: ElevatedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                ),
                child: _running
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Run', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BrowserView extends StatefulWidget {
  final String initialUrl;

  const _BrowserView({required this.initialUrl});

  @override
  State<_BrowserView> createState() => _BrowserViewState();
}

class _BrowserViewState extends State<_BrowserView> {
  late final TextEditingController _urlCtrl;
  late final WebViewController _ctrl;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.initialUrl);
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (mounted) {
              _urlCtrl.text = url;
              setState(() => _loading = true);
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.initialUrl));
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _navigate(String raw) {
    final q = raw.trim();
    if (q.isEmpty) return;
    final url = (q.startsWith('http://') || q.startsWith('https://'))
        ? q
        : (q.contains('.') && !q.contains(' ')
            ? 'https://$q'
            : 'https://www.google.com/search?q=${Uri.encodeComponent(q)}');
    _ctrl.loadRequest(Uri.parse(url));
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border(bottom: BorderSide(color: p.borderEtched)),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () async {
                  if (await _ctrl.canGoBack()) _ctrl.goBack();
                },
                icon: Icon(Icons.arrow_back_rounded,
                    size: 16, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: () => _ctrl.reload(),
                icon: Icon(Icons.refresh_rounded,
                    size: 16, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
              ),
              Expanded(
                child: SizedBox(
                  height: 32,
                  child: TextField(
                    controller: _urlCtrl,
                    onSubmitted: _navigate,
                    style: TextStyle(color: p.textPrimary, fontSize: 12),
                    decoration: const InputDecoration(
                      isDense: true,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_loading) LinearProgressIndicator(minHeight: 2, color: p.accent),
        Expanded(child: WebViewWidget(controller: _ctrl)),
      ],
    );
  }
}
