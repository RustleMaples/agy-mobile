import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../core_client.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';
import '../widgets/chat_widgets.dart';

class CustomizationsPage extends StatefulWidget {
  final CoreClient client;
  final String workspace;
  final CustomizationsData data;
  final List<MarketplacePlugin> marketplace;
  final List<McpAppTool> mcpApps;
  final bool loadingCustomizations;
  final bool loadingMarketplace;
  final bool sessionActive;
  final bool pendingAcpReload;
  final int initialTab; // 0 = Marketplace, 1 = Installed
  final String? initialTargetPluginId;
  final VoidCallback onRefreshAll;
  final VoidCallback onReloadAcpSession;
  final VoidCallback onMarkAcpNeedsReload;
  final ValueChanged<String> onUsePromptInChat;
  final ValueChanged<McpAppTool> onOpenMcpAppInSidePanel;
  final ValueChanged<McpAppTool> onOpenMcpAppGlobal;
  final void Function(InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view)
      onOpenSidecar;
  final ValueChanged<String> onOpenUrl;

  const CustomizationsPage({
    super.key,
    required this.client,
    required this.workspace,
    required this.data,
    required this.marketplace,
    required this.mcpApps,
    required this.loadingCustomizations,
    required this.loadingMarketplace,
    required this.sessionActive,
    required this.pendingAcpReload,
    this.initialTab = 1,
    this.initialTargetPluginId,
    required this.onRefreshAll,
    required this.onReloadAcpSession,
    required this.onMarkAcpNeedsReload,
    required this.onUsePromptInChat,
    required this.onOpenMcpAppInSidePanel,
    required this.onOpenMcpAppGlobal,
    required this.onOpenSidecar,
    required this.onOpenUrl,
  });

  @override
  State<CustomizationsPage> createState() => _CustomizationsPageState();
}

class _CustomizationsPageState extends State<CustomizationsPage> {
  late int _tab; // 0 = Marketplace, 1 = Installed
  String _search = '';
  String _shelfFilter = 'All';
  String _scopeFilter = 'All';
  bool _pluginsExpanded = true;
  bool _skillsExpanded = true;
  bool _mcpExpanded = true;

  final Set<String> _busyOps = {};
  InstalledPluginInfo? _detailInstalled;
  MarketplacePlugin? _detailMarketplace;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    _resolveInitialTarget();
  }

  @override
  void didUpdateWidget(covariant CustomizationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTargetPluginId != widget.initialTargetPluginId &&
        widget.initialTargetPluginId != null) {
      _resolveInitialTarget();
    }
    if (oldWidget.initialTab != widget.initialTab &&
        widget.initialTargetPluginId == null) {
      _tab = widget.initialTab.clamp(0, 1);
    }
    if (_detailInstalled != null) {
      final updated = widget.data.plugins
          .where((p) => p.dir == _detailInstalled!.dir)
          .firstOrNull;
      if (updated != null) {
        _detailInstalled = updated;
      } else {
        _detailInstalled = null;
      }
    }
  }

  void _resolveInitialTarget() {
    final target = widget.initialTargetPluginId?.trim();
    if (target == null || target.isEmpty) return;
    final inst = widget.data.plugins
        .where((p) => p.dir == target || p.name == target)
        .firstOrNull;
    final mp = widget.marketplace
        .where((m) => m.id == target || m.name == target)
        .firstOrNull;
    if (inst != null || mp != null) {
      _detailInstalled = inst;
      _detailMarketplace = mp;
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  InstalledPluginInfo? _findInstalledForMp(MarketplacePlugin mp) {
    return widget.data.plugins
        .where((p) =>
            p.dir == mp.id ||
            p.name.toLowerCase() == mp.id.toLowerCase() ||
            p.name.toLowerCase() == mp.name.toLowerCase())
        .firstOrNull;
  }

  Future<void> _installTarget(String target, String key) async {
    setState(() => _busyOps.add(key));
    try {
      await widget.client.installPlugin(target);
      widget.onMarkAcpNeedsReload();
      widget.onRefreshAll();
      _snack('已安装 $target');
    } catch (e) {
      _snack('安装失败: $e');
    } finally {
      if (mounted) setState(() => _busyOps.remove(key));
    }
  }

  Future<void> _uninstallPlugin(InstalledPluginInfo plugin) async {
    setState(() => _busyOps.add('un:${plugin.dir}'));
    try {
      await widget.client.uninstallPlugin(plugin.dir);
      widget.onMarkAcpNeedsReload();
      if (_detailInstalled?.dir == plugin.dir) {
        _detailInstalled = null;
      }
      widget.onRefreshAll();
      _snack('已卸载 ${plugin.displayName}');
    } catch (e) {
      _snack('卸载失败: $e');
    } finally {
      if (mounted) setState(() => _busyOps.remove('un:${plugin.dir}'));
    }
  }

  Future<void> _togglePlugin(InstalledPluginInfo plugin, bool enabled) async {
    setState(() => _busyOps.add('tg:${plugin.dir}'));
    try {
      await widget.client.togglePlugin(plugin.dir, enabled);
      widget.onMarkAcpNeedsReload();
      widget.onRefreshAll();
    } catch (e) {
      _snack('操作失败: $e');
    } finally {
      if (mounted) setState(() => _busyOps.remove('tg:${plugin.dir}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    if (_detailInstalled != null || _detailMarketplace != null) {
      return _PluginDetailView(
        client: widget.client,
        installed: _detailInstalled,
        marketplace: _detailMarketplace,
        mcpApps: widget.mcpApps,
        busy: _busyOps.isNotEmpty,
        onBack: () => setState(() {
          _detailInstalled = null;
          _detailMarketplace = null;
        }),
        onInstall: (spec) => _installTarget(spec, 'detail:$spec'),
        onUninstall: _uninstallPlugin,
        onToggle: _togglePlugin,
        onRefreshAll: widget.onRefreshAll,
        onMarkAcpNeedsReload: widget.onMarkAcpNeedsReload,
        onUsePrompt: widget.onUsePromptInChat,
        onOpenMcpAppInSidePanel: widget.onOpenMcpAppInSidePanel,
        onOpenMcpAppGlobal: widget.onOpenMcpAppGlobal,
        onOpenSidecar: widget.onOpenSidecar,
        onOpenUrl: widget.onOpenUrl,
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Customizations + [Marketplace | Installed]
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Customizations',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.loadingCustomizations ||
                          widget.loadingMarketplace)
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: p.accent,
                          ),
                        )
                      else
                        IconButton(
                          onPressed: widget.onRefreshAll,
                          icon: Icon(Icons.refresh_rounded,
                              size: 18, color: p.textMuted),
                          visualDensity: VisualDensity.compact,
                          tooltip: '刷新插件与自定义',
                        ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _SegmentPill(
                          label: 'Marketplace',
                          active: _tab == 0,
                          onTap: () => setState(() => _tab = 0),
                        ),
                        _SegmentPill(
                          label: 'Installed',
                          active: _tab == 1,
                          onTap: () => setState(() => _tab = 1),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: TextField(
                onChanged: (v) => setState(() => _search = v.trim()),
                style: TextStyle(color: p.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Search customizations...',
                  prefixIcon: Icon(Icons.search_rounded,
                      size: 18, color: p.textMuted),
                  filled: true,
                  fillColor: p.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(color: p.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(color: p.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide(color: p.accent, width: 1.4),
                  ),
                ),
              ),
            ),

            if (widget.pendingAcpReload && widget.sessionActive)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.accent.withAlpha(22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.accent.withAlpha(90)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.sync_rounded, size: 16, color: p.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '插件或 MCP 配置已更新，重载 ACP 会话后生效',
                          style:
                              TextStyle(color: p.textPrimary, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: widget.onReloadAcpSession,
                        style: ElevatedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                        ),
                        child: const Text('Reload ACP',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),

            if (widget.data.error != null && widget.data.error!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.warning.withAlpha(110)),
                  ),
                  child: Text(
                    widget.data.error!,
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ),
              ),

            Expanded(
              child: _tab == 0
                  ? _buildMarketplaceTab(p)
                  : _buildInstalledTab(p),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMarketplaceTab(PrismPalette p) {
    final q = _search.toLowerCase();
    final filtered = widget.marketplace.where((m) {
      final shelfMatch = _shelfFilter == 'All' || m.shelf == _shelfFilter;
      if (!shelfMatch) return false;
      if (q.isEmpty) return true;
      return m.name.toLowerCase().contains(q) ||
          m.id.toLowerCase().contains(q) ||
          m.description.toLowerCase().contains(q) ||
          m.publisher.toLowerCase().contains(q);
    }).toList();

    final featured = widget.marketplace
            .where((m) => m.id == 'notion')
            .firstOrNull ??
        widget.marketplace.firstOrNull;

    final shelves = <String>{'All'};
    for (final m in widget.marketplace) {
      if (m.shelf.isNotEmpty) shelves.add(m.shelf);
    }

    // Group by shelf
    final Map<String, List<MarketplacePlugin>> grouped = {};
    for (final m in filtered) {
      final key = m.shelf.isNotEmpty ? m.shelf : 'Other';
      grouped.putIfAbsent(key, () => []).add(m);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        if (featured != null && q.isEmpty && _shelfFilter == 'All') ...[
          _FeaturedMarketplaceBanner(
            plugin: featured,
            installed: _findInstalledForMp(featured) != null,
            busy: _busyOps.contains('mp:${featured.id}'),
            onAdd: () =>
                _installTarget(featured.installSpec, 'mp:${featured.id}'),
            onDetails: () => setState(() {
              _detailMarketplace = featured;
              _detailInstalled = _findInstalledForMp(featured);
            }),
          ),
          const SizedBox(height: 16),
        ],

        // Shelf Filters + Custom Install
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final s in shelves)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          selected: _shelfFilter == s,
                          onSelected: (_) => setState(() => _shelfFilter = s),
                          selectedColor: p.accent.withAlpha(32),
                          backgroundColor: p.surface,
                          side: BorderSide(
                            color: _shelfFilter == s ? p.accent : p.border,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _promptInstallCustom,
              icon: const Icon(Icons.add_rounded, size: 16),
              label:
                  const Text('Install Custom', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Center(
              child: Text(
                widget.loadingMarketplace
                    ? '正在加载 Marketplace 目录…'
                    : '未找到匹配的插件',
                style: TextStyle(color: p.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Text(
                entry.key,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            LayoutBuilder(
              builder: (ctx, c) {
                final twoCols = c.maxWidth >= 660;
                final itemW =
                    twoCols ? (c.maxWidth - 16) / 2 : c.maxWidth;
                return Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: entry.value.map((mp) {
                    final inst = _findInstalledForMp(mp);
                    final busy = _busyOps.contains('mp:${mp.id}');
                    return SizedBox(
                      width: itemW,
                      child: _MarketplacePluginTile(
                        plugin: mp,
                        installed: inst,
                        busy: busy,
                        onTap: () => setState(() {
                          _detailMarketplace = mp;
                          _detailInstalled = inst;
                        }),
                        onInstall: () =>
                            _installTarget(mp.installSpec, 'mp:${mp.id}'),
                        onToggle: inst != null
                            ? (v) => _togglePlugin(inst, v)
                            : null,
                        onUninstall:
                            inst != null && inst.scope != 'builtin'
                                ? () => _uninstallPlugin(inst)
                                : null,
                      ),
                    );
                  }).toList(),
                );
              },
            ),
            const SizedBox(height: 18),
          ],
      ],
    );
  }

  Widget _buildInstalledTab(PrismPalette p) {
    final q = _search.toLowerCase();
    final plugins = widget.data.plugins.where((pl) {
      if (q.isEmpty) return true;
      return pl.displayName.toLowerCase().contains(q) ||
          pl.name.toLowerCase().contains(q) ||
          pl.description.toLowerCase().contains(q);
    }).toList();

    final skills = widget.data.skills.where((sk) {
      if (_scopeFilter != 'All') {
        if (_scopeFilter == 'Built In' && sk.scope != 'builtin') return false;
        if (_scopeFilter == 'Global' && sk.scope != 'global') return false;
        if (_scopeFilter == 'Workspace' && sk.scope != 'workspace') {
          return false;
        }
        if (_scopeFilter == 'Plugin' && sk.scope != 'plugin') return false;
      }
      if (q.isEmpty) return true;
      return sk.name.toLowerCase().contains(q) ||
          sk.description.toLowerCase().contains(q);
    }).toList();

    final rules = widget.data.rules.where((rl) {
      if (q.isEmpty) return true;
      return rl.name.toLowerCase().contains(q) ||
          rl.pluginName.toLowerCase().contains(q);
    }).toList();

    final mcps = widget.data.mcpServers.where((m) {
      if (q.isEmpty) return true;
      return m.name.toLowerCase().contains(q) ||
          m.command.toLowerCase().contains(q) ||
          m.url.toLowerCase().contains(q);
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        // Plugins Section Header
        Row(
          children: [
            InkWell(
              onTap: () => setState(() => _pluginsExpanded = !_pluginsExpanded),
              child: Row(
                children: [
                  Text(
                    'Plugins',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _CountBadge(count: plugins.length),
                  const SizedBox(width: 4),
                  Icon(
                    _pluginsExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 18,
                    color: p.textMuted,
                  ),
                ],
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _promptImportPlugins,
              icon: const Icon(Icons.file_download_outlined, size: 15),
              label: const Text('Import', style: TextStyle(fontSize: 12.5)),
            ),
            TextButton.icon(
              onPressed: _promptCreatePlugin,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Create', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
        if (_pluginsExpanded) ...[
          const SizedBox(height: 8),
          if (plugins.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                '暂无已安装插件，可前往 Marketplace 安装或点击 + Create 新建',
                style: TextStyle(color: p.textMuted, fontSize: 12.5),
              ),
            )
          else
            LayoutBuilder(
              builder: (ctx, c) {
                final twoCols = c.maxWidth >= 660;
                final itemW =
                    twoCols ? (c.maxWidth - 16) / 2 : c.maxWidth;
                return Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: plugins.map((pl) {
                    final uiApps = widget.mcpApps
                        .where((a) =>
                            a.pluginDir == pl.dir &&
                            (a.hasAuxPane || a.hasGlobal))
                        .toList();
                    final hasUi = uiApps.isNotEmpty ||
                        pl.sidecars.any((s) => s.hasWebUi);
                    return SizedBox(
                      width: itemW,
                      child: _InstalledPluginTile(
                        plugin: pl,
                        hasUi: hasUi,
                        onTap: () => setState(() {
                          _detailInstalled = pl;
                          _detailMarketplace = widget.marketplace
                              .where((m) => m.id == pl.dir || m.id == pl.name)
                              .firstOrNull;
                        }),
                        onToggle: (v) => _togglePlugin(pl, v),
                        onUninstall: pl.scope != 'builtin'
                            ? () => _uninstallPlugin(pl)
                            : null,
                        onOpenUi: hasUi
                            ? () {
                                if (uiApps.isNotEmpty) {
                                  final app = uiApps.first;
                                  if (app.hasAuxPane) {
                                    widget.onOpenMcpAppInSidePanel(app);
                                  } else {
                                    widget.onOpenMcpAppGlobal(app);
                                  }
                                } else if (pl.sidecars.isNotEmpty &&
                                    pl.sidecars.first.views.isNotEmpty) {
                                  widget.onOpenSidecar(pl, pl.sidecars.first,
                                      pl.sidecars.first.views.first);
                                }
                              }
                            : null,
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],

        const SizedBox(height: 22),

        // Skills & Rules Section Header
        Row(
          children: [
            InkWell(
              onTap: () => setState(() => _skillsExpanded = !_skillsExpanded),
              child: Row(
                children: [
                  Text(
                    'Skills & Rules',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _CountBadge(count: skills.length + rules.length),
                  const SizedBox(width: 4),
                  Icon(
                    _skillsExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 18,
                    color: p.textMuted,
                  ),
                ],
              ),
            ),
            const Spacer(),
            PopupMenuButton<String>(
              initialValue: _scopeFilter,
              color: p.surfaceElevated,
              onSelected: (v) => setState(() => _scopeFilter = v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'All', child: Text('All')),
                PopupMenuItem(value: 'Built In', child: Text('Built In')),
                PopupMenuItem(value: 'Global', child: Text('Global')),
                PopupMenuItem(value: 'Workspace', child: Text('Workspace')),
                PopupMenuItem(value: 'Plugin', child: Text('Plugin')),
              ],
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.filter_list_rounded,
                        size: 14, color: p.textSecondary),
                    const SizedBox(width: 5),
                    Text(_scopeFilter,
                        style:
                            TextStyle(color: p.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_skillsExpanded) ...[
          const SizedBox(height: 8),
          for (final sk in skills)
            _SkillListRow(
              skill: sk,
              onTap: () => _inspectSkill(sk),
            ),
          for (final rl in rules)
            _RuleListRow(
              rule: rl,
              onTap: () => _inspectRule(rl),
            ),
        ],

        const SizedBox(height: 22),

        // Standalone MCP Servers Section
        Row(
          children: [
            InkWell(
              onTap: () => setState(() => _mcpExpanded = !_mcpExpanded),
              child: Row(
                children: [
                  Text(
                    'MCP Servers',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _CountBadge(count: mcps.length),
                  const SizedBox(width: 4),
                  Icon(
                    _mcpExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_right_rounded,
                    size: 18,
                    color: p.textMuted,
                  ),
                ],
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _promptAddMcpServer,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add MCP', style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
        if (_mcpExpanded) ...[
          const SizedBox(height: 6),
          if (mcps.isEmpty)
            Text(
              '暂无独立配置的 MCP 服务器（来自 ~/.gemini/config/mcp_config.json）',
              style: TextStyle(color: p.textMuted, fontSize: 12),
            )
          else
            for (final m in mcps)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Row(
                  children: [
                    Icon(Icons.dns_outlined, size: 16, color: p.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            m.name,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            m.url.isNotEmpty
                                ? m.url
                                : '${m.command} ${m.args.join(' ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              color: p.textMuted,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: !m.disabled,
                      onChanged: (v) async {
                        try {
                          await widget.client.toggleMcpServer(m.name, v);
                          widget.onMarkAcpNeedsReload();
                          widget.onRefreshAll();
                        } catch (e) {
                          _snack('切换失败: $e');
                        }
                      },
                    ),
                    IconButton(
                      onPressed: () async {
                        try {
                          await widget.client.removeMcpServer(m.name);
                          widget.onMarkAcpNeedsReload();
                          widget.onRefreshAll();
                        } catch (e) {
                          _snack('删除失败: $e');
                        }
                      },
                      icon: Icon(Icons.delete_outline_rounded,
                          size: 16, color: p.textMuted),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }

  Future<void> _inspectSkill(StandaloneSkillInfo sk) async {
    String content = '';
    try {
      final f = await widget.client.readWorkspaceFile(sk.path);
      content = f.content;
    } catch (e) {
      content = sk.description;
    }
    if (!mounted) return;
    final p = PrismPalette.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('/${sk.name}'),
        content: SizedBox(
          width: 560,
          height: 360,
          child: SingleChildScrollView(
            child: SelectableText(
              content,
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 12,
                color: p.textSecondary,
                height: 1.5,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
          if (!sk.disableSlashCommand)
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onUsePromptInChat('/${sk.name} ');
              },
              child: const Text('在对话中调用'),
            ),
        ],
      ),
    );
  }

  Future<void> _inspectRule(StandaloneRuleInfo rl) async {
    String content = '';
    try {
      final f = await widget.client.readWorkspaceFile(rl.path);
      content = f.content;
    } catch (e) {
      content = '读取失败: $e';
    }
    if (!mounted) return;
    final p = PrismPalette.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(rl.name),
        content: SizedBox(
          width: 560,
          height: 360,
          child: SingleChildScrollView(
            child: MarkdownBody(
              data: content,
              styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(ctx)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _promptInstallCustom() async {
    final ctrl = TextEditingController();
    final target = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Install Custom Plugin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '支持格式：plugin@antigravity-plugins-official、GitHub URL、.zip 链接或 Chroot 本地目录路径',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'e.g. flutter@antigravity-plugins-official',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Install'),
          ),
        ],
      ),
    );
    if (target != null && target.isNotEmpty) {
      await _installTarget(target, 'custom:$target');
    }
  }

  Future<void> _promptImportPlugins() async {
    final ctrl = TextEditingController();
    final source = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Plugins'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '从 Gemini CLI 或 Claude Code 导入插件（留空则自动探测，或输入 gemini / claude / 路径）',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(hintText: 'gemini / claude'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (source == null) return;
    try {
      final out = await widget.client
          .importPlugins(source: source.isEmpty ? null : source);
      widget.onMarkAcpNeedsReload();
      widget.onRefreshAll();
      _snack(out.isEmpty ? '导入完成' : out);
    } catch (e) {
      _snack('导入失败: $e');
    }
  }

  Future<void> _promptCreatePlugin() async {
    final nameCtrl = TextEditingController();
    final dispCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Plugin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                  labelText: 'Plugin ID (kebab-case)', hintText: 'my-toolkit'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: dispCtrl,
              decoration: const InputDecoration(
                  labelText: 'Display Name', hintText: 'My Toolkit'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      await widget.client.createPlugin(
        name: nameCtrl.text.trim(),
        displayName: dispCtrl.text.trim(),
        description: descCtrl.text.trim(),
      );
      widget.onMarkAcpNeedsReload();
      widget.onRefreshAll();
      _snack('已创建插件 ${nameCtrl.text.trim()}');
    } catch (e) {
      _snack('创建失败: $e');
    }
  }

  Future<void> _promptAddMcpServer() async {
    final nameCtrl = TextEditingController();
    final cmdCtrl = TextEditingController();
    final argsCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add MCP Server'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Server Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                    labelText: 'Remote HTTP URL (可选)',
                    hintText: 'https://...'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: cmdCtrl,
                decoration: const InputDecoration(
                    labelText: 'Stdio Command (如 npx / node / python3)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: argsCtrl,
                decoration: const InputDecoration(
                    labelText: 'Args (空格分隔)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || nameCtrl.text.trim().isEmpty) return;
    try {
      final args = argsCtrl.text
          .trim()
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .toList();
      await widget.client.addMcpServer(
        name: nameCtrl.text.trim(),
        command: cmdCtrl.text.trim(),
        args: args,
        url: urlCtrl.text.trim(),
      );
      widget.onMarkAcpNeedsReload();
      widget.onRefreshAll();
      _snack('已添加 MCP 服务器 ${nameCtrl.text.trim()}');
    } catch (e) {
      _snack('添加失败: $e');
    }
  }
}

class _SegmentPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentPill({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? p.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: active ? Border.all(color: p.border) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? p.textPrimary : p.textSecondary,
            fontSize: 12.5,
            fontWeight: active ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  const _CountBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          color: p.textSecondary,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _FeaturedMarketplaceBanner extends StatelessWidget {
  final MarketplacePlugin plugin;
  final bool installed;
  final bool busy;
  final VoidCallback onAdd;
  final VoidCallback onDetails;

  const _FeaturedMarketplaceBanner({
    required this.plugin,
    required this.installed,
    required this.busy,
    required this.onAdd,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (ctx, c) {
          final wide = c.maxWidth >= 560;
          final artwork = Container(
            height: wide ? 176 : 116,
            width: wide ? c.maxWidth * 0.50 : double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF1E325F),
                  Color(0xFF101935),
                  Color(0xFF1D3E8A),
                ],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Wrap(
                  spacing: 14,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final entry in const [
                      (Icons.local_fire_department_rounded, Color(0xFFF59E0B), false),
                      (Icons.article_rounded, Color(0xFFECEEF2), true),
                      (Icons.code_rounded, Color(0xFF34D399), false),
                      (Icons.bolt_rounded, Color(0xFF8B5CF6), false),
                      (Icons.layers_rounded, Color(0xFF60A5FA), false),
                    ])
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF141926),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: entry.$3
                                ? const Color(0xFF3B82F6)
                                : const Color(0x33FFFFFF),
                            width: entry.$3 ? 1.6 : 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(entry.$1, size: 22, color: entry.$2),
                      ),
                  ],
                ),
              ],
            ),
          );

          final info = Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Featured',
                  style: TextStyle(color: p.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 4),
                Text(
                  plugin.name,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  plugin.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: (installed || busy) ? null : onAdd,
                      icon: busy
                          ? const SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : Icon(
                              installed
                                  ? Icons.check_rounded
                                  : Icons.add_rounded,
                              size: 16,
                            ),
                      label: Text(installed ? 'Installed' : 'Add'),
                      style: ElevatedButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: onDetails,
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                      ),
                      child: const Text('Details'),
                    ),
                  ],
                ),
              ],
            ),
          );

          return wide
              ? Row(children: [artwork, Expanded(child: info)])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [artwork, info],
                );
        },
      ),
    );
  }
}

class _MarketplacePluginTile extends StatelessWidget {
  final MarketplacePlugin plugin;
  final InstalledPluginInfo? installed;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onInstall;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onUninstall;

  const _MarketplacePluginTile({
    required this.plugin,
    this.installed,
    required this.busy,
    required this.onTap,
    required this.onInstall,
    this.onToggle,
    this.onUninstall,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            _PluginLogoBox(
              logoUrl: plugin.logoUrl,
              name: plugin.name,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plugin.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plugin.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (busy)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: p.accent),
              )
            else if (installed != null)
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert_rounded,
                    size: 17, color: p.textMuted),
                color: p.surfaceElevated,
                onSelected: (v) {
                  if (v == 'details') onTap();
                  if (v == 'toggle') onToggle?.call(!installed!.enabled);
                  if (v == 'uninstall') onUninstall?.call();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'details', child: Text('Details')),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Text(installed!.enabled ? 'Disable' : 'Enable'),
                  ),
                  if (onUninstall != null)
                    const PopupMenuItem(
                        value: 'uninstall', child: Text('Uninstall')),
                ],
              )
            else
              IconButton(
                onPressed: onInstall,
                icon: Icon(Icons.add_rounded, size: 19, color: p.textSecondary),
                visualDensity: VisualDensity.compact,
                tooltip: 'Add ${plugin.name}',
              ),
          ],
        ),
      ),
    );
  }
}

class _InstalledPluginTile extends StatelessWidget {
  final InstalledPluginInfo plugin;
  final bool hasUi;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onUninstall;
  final VoidCallback? onOpenUi;

  const _InstalledPluginTile({
    required this.plugin,
    required this.hasUi,
    required this.onTap,
    required this.onToggle,
    this.onUninstall,
    this.onOpenUi,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: [
            _PluginLogoBox(
              rasterBytes: plugin.decodedRasterLogoBytes,
              name: plugin.displayName,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          plugin.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (plugin.scope == 'builtin') ...[
                        const SizedBox(width: 6),
                        _BadgePill(
                            text: 'Built-in',
                            bg: p.surfaceElevated,
                            fg: p.textMuted),
                      ],
                      if (!plugin.enabled) ...[
                        const SizedBox(width: 6),
                        _BadgePill(
                            text: 'Disabled',
                            bg: p.surfaceElevated,
                            fg: p.textMuted),
                      ],
                      if (plugin.needsAuth) ...[
                        const SizedBox(width: 6),
                        _BadgePill(
                          text: 'Sign in required',
                          bg: p.warning.withAlpha(38),
                          fg: p.warning,
                        ),
                      ],
                      if (hasUi) ...[
                        const SizedBox(width: 6),
                        _BadgePill(
                          text: 'UI',
                          bg: p.accent.withAlpha(32),
                          fg: p.accent,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    plugin.description.isNotEmpty
                        ? plugin.description
                        : '${plugin.skills.length} skills · ${plugin.mcpServers.length} MCP',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded,
                  size: 17, color: p.textMuted),
              color: p.surfaceElevated,
              onSelected: (v) {
                if (v == 'details') onTap();
                if (v == 'toggle') onToggle(!plugin.enabled);
                if (v == 'ui') onOpenUi?.call();
                if (v == 'uninstall') onUninstall?.call();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'details', child: Text('Details')),
                PopupMenuItem(
                  value: 'toggle',
                  child: Text(plugin.enabled ? 'Disable' : 'Enable'),
                ),
                if (onOpenUi != null)
                  const PopupMenuItem(value: 'ui', child: Text('Open UI View')),
                if (onUninstall != null)
                  const PopupMenuItem(
                      value: 'uninstall', child: Text('Uninstall')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;

  const _BadgePill({required this.text, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 10.5, fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _PluginLogoBox extends StatelessWidget {
  final Uint8List? rasterBytes;
  final String? logoUrl;
  final String name;
  final double size;

  const _PluginLogoBox({
    this.rasterBytes,
    this.logoUrl,
    required this.name,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    if (rasterBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(rasterBytes!,
            width: size, height: size, fit: BoxFit.cover),
      );
    }
    final url = logoUrl ?? '';
    if (url.isNotEmpty && !url.toLowerCase().endsWith('.svg')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(p),
        ),
      );
    }
    return _fallback(p);
  }

  Widget _fallback(PrismPalette p) {
    final ch = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'P';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: p.borderEtched),
      ),
      alignment: Alignment.center,
      child: Text(
        ch,
        style: TextStyle(
          color: p.accent,
          fontSize: size * 0.44,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SkillListRow extends StatelessWidget {
  final StandaloneSkillInfo skill;
  final VoidCallback onTap;

  const _SkillListRow({required this.skill, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final scopeLabel = switch (skill.scope) {
      'builtin' => 'Built In',
      'global' => 'Global',
      'workspace' => 'Workspace',
      'plugin' => skill.pluginName.isNotEmpty ? skill.pluginName : 'Plugin',
      _ => skill.scope,
    };

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            Text(
              '/${skill.name}',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                scopeLabel,
                style: TextStyle(color: p.textSecondary, fontSize: 10.5),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                skill.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textMuted, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RuleListRow extends StatelessWidget {
  final StandaloneRuleInfo rule;
  final VoidCallback onTap;

  const _RuleListRow({required this.rule, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            Icon(Icons.gavel_rounded, size: 13.5, color: p.textMuted),
            const SizedBox(width: 6),
            Text(
              rule.name,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: p.surfaceElevated,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                rule.pluginName.isNotEmpty ? rule.pluginName : rule.scope,
                style: TextStyle(color: p.textSecondary, fontSize: 10.5),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                rule.path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textMuted,
                    fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Plugin Detail Page (`plugin-card.png` parity) ---

class _PluginDetailView extends StatefulWidget {
  final CoreClient client;
  final InstalledPluginInfo? installed;
  final MarketplacePlugin? marketplace;
  final List<McpAppTool> mcpApps;
  final bool busy;
  final VoidCallback onBack;
  final ValueChanged<String> onInstall;
  final ValueChanged<InstalledPluginInfo> onUninstall;
  final void Function(InstalledPluginInfo, bool) onToggle;
  final VoidCallback onRefreshAll;
  final VoidCallback onMarkAcpNeedsReload;
  final ValueChanged<String> onUsePrompt;
  final ValueChanged<McpAppTool> onOpenMcpAppInSidePanel;
  final ValueChanged<McpAppTool> onOpenMcpAppGlobal;
  final void Function(InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view)
      onOpenSidecar;
  final ValueChanged<String> onOpenUrl;

  const _PluginDetailView({
    required this.client,
    this.installed,
    this.marketplace,
    required this.mcpApps,
    required this.busy,
    required this.onBack,
    required this.onInstall,
    required this.onUninstall,
    required this.onToggle,
    required this.onRefreshAll,
    required this.onMarkAcpNeedsReload,
    required this.onUsePrompt,
    required this.onOpenMcpAppInSidePanel,
    required this.onOpenMcpAppGlobal,
    required this.onOpenSidecar,
    required this.onOpenUrl,
  });

  @override
  State<_PluginDetailView> createState() => _PluginDetailViewState();
}

class _PluginDetailViewState extends State<_PluginDetailView> {
  int _subTab = 0; // Overview, Skills, MCP, Agents, Rules, Hooks, UI
  final Map<String, TextEditingController> _envCtrls = {};

  @override
  void dispose() {
    for (final c in _envCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final inst = widget.installed;
    final mp = widget.marketplace;
    final title = inst?.displayName ?? mp?.name ?? 'Plugin';
    final desc = (inst?.description.isNotEmpty ?? false)
        ? inst!.description
        : (mp?.description ?? '');
    final prompts = inst?.suggestedPrompts ?? const <String>[];
    final pluginUiApps = inst == null
        ? const <McpAppTool>[]
        : widget.mcpApps.where((a) => a.pluginDir == inst.dir).toList();

    final tabs = <String>[
      'Overview',
      'Skills',
      'MCP',
      'Agents',
      'Rules',
      if (inst?.hasHooks == true) 'Hooks',
      if (pluginUiApps.isNotEmpty || (inst?.sidecars.isNotEmpty ?? false)) 'UI',
    ];
    final activeTabIdx = _subTab.clamp(0, tabs.length - 1);
    final activeTabName = tabs[activeTabIdx];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
          children: [
            // Breadcrumb: Customizations / <Plugin Name>
            Row(
              children: [
                InkWell(
                  onTap: widget.onBack,
                  child: Text(
                    'Customizations',
                    style: TextStyle(color: p.textMuted, fontSize: 13),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text('/', style: TextStyle(color: p.textMuted)),
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.textPrimary, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Plugin Header
            Row(
              children: [
                _PluginLogoBox(
                  rasterBytes: inst?.decodedRasterLogoBytes,
                  logoUrl: mp?.logoUrl,
                  name: title,
                  size: 46,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (inst == null && mp != null)
                  ElevatedButton(
                    onPressed:
                        widget.busy ? null : () => widget.onInstall(mp.installSpec),
                    style: ElevatedButton.styleFrom(shape: const StadiumBorder()),
                    child: const Text('Add'),
                  )
                else if (inst != null) ...[
                  Switch(
                    value: inst.enabled,
                    onChanged: (v) => widget.onToggle(inst, v),
                  ),
                  if (inst.scope != 'builtin') ...[
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: () => widget.onUninstall(inst),
                      child: const Text('Uninstall'),
                    ),
                  ],
                ],
              ],
            ),
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                desc,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 13.5,
                  height: 1.5,
                ),
              ),
            ],

            // Suggested Prompts Card
            if (prompts.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.borderEtched),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < prompts.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: p.borderEtched),
                      InkWell(
                        onTap: () => widget.onUsePrompt(prompts[i]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          child: Row(
                            children: [
                              Icon(Icons.auto_awesome_outlined,
                                  size: 15, color: p.accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  prompts[i],
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 18),

            // Sub-Tabs: Overview | Skills | MCP | Agents | Rules | Hooks | UI
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => setState(() => _subTab = i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 6),
                          decoration: BoxDecoration(
                            color: activeTabIdx == i
                                ? p.surfaceElevated
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tabs[i],
                            style: TextStyle(
                              color: activeTabIdx == i
                                  ? p.textPrimary
                                  : p.textMuted,
                              fontSize: 13,
                              fontWeight: activeTabIdx == i
                                  ? FontWeight.w500
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Tab Body
            if (activeTabName == 'Overview') ...[
              if (inst != null && inst.readme.trim().isNotEmpty)
                SelectionArea(
                  child: MarkdownBody(
                    data: inst.readme,
                    styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)),
                    onTapLink: (_, href, __) {
                      if (href != null) widget.onOpenUrl(href);
                    },
                    builders: {
                      'pre': PrismCodeBlockBuilder(
                        palette: p,
                        onCopy: (_) {},
                      ),
                    },
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      desc.isNotEmpty ? desc : '暂无 README 说明。',
                      style: TextStyle(color: p.textSecondary, fontSize: 13.5),
                    ),
                    if (mp != null && mp.guideUrl.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: () => widget.onOpenUrl(mp.guideUrl),
                        icon: const Icon(Icons.open_in_new_rounded, size: 15),
                        label: const Text('查看官方插件文档'),
                      ),
                    ],
                  ],
                ),
            ] else if (activeTabName == 'Skills') ...[
              if (inst == null || inst.skills.isEmpty)
                Text('暂无 Skills', style: TextStyle(color: p.textMuted))
              else
                for (final sk in inst.skills)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('/${sk.name}',
                        style: TextStyle(color: p.textPrimary, fontSize: 13.5)),
                    subtitle: Text(sk.description,
                        style: TextStyle(color: p.textMuted, fontSize: 12)),
                    trailing: sk.disableSlashCommand
                        ? null
                        : TextButton(
                            onPressed: () => widget.onUsePrompt('/${sk.name} '),
                            child: const Text('Use'),
                          ),
                  ),
            ] else if (activeTabName == 'MCP') ...[
              if (inst == null || inst.mcpServers.isEmpty)
                Text('暂无 MCP 服务器', style: TextStyle(color: p.textMuted))
              else
                for (final srv in inst.mcpServers)
                  _PluginMcpCard(
                    client: widget.client,
                    pluginPath: inst.path,
                    server: srv,
                    envCtrls: _envCtrls,
                    onSaved: () {
                      widget.onMarkAcpNeedsReload();
                      widget.onRefreshAll();
                    },
                  ),
            ] else if (activeTabName == 'Agents') ...[
              if (inst == null || inst.agents.isEmpty)
                Text('暂无自定义 Agents', style: TextStyle(color: p.textMuted))
              else
                for (final ag in inst.agents)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ag.name,
                        style: TextStyle(color: p.textPrimary, fontSize: 13.5)),
                    subtitle: Text(ag.description,
                        style: TextStyle(color: p.textMuted, fontSize: 12)),
                  ),
            ] else if (activeTabName == 'Rules') ...[
              if (inst == null || inst.rules.isEmpty)
                Text('暂无 Rules', style: TextStyle(color: p.textMuted))
              else
                for (final rl in inst.rules)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(rl.name,
                        style: TextStyle(color: p.textPrimary, fontSize: 13.5)),
                    subtitle: Text(rl.path,
                        style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            color: p.textMuted,
                            fontSize: 11)),
                  ),
            ] else if (activeTabName == 'Hooks') ...[
              Text(
                '该插件包含 hooks.json 生命周期钩子，插件启用时由 Antigravity 自动执行。',
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
            ] else if (activeTabName == 'UI') ...[
              for (final app in pluginUiApps)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.widgets_outlined, color: p.accent),
                    title: Text(app.title.isNotEmpty ? app.title : app.toolName),
                    subtitle: Text(app.resourceUri,
                        style: const TextStyle(
                            fontFamily: 'JetBrainsMono', fontSize: 11)),
                    trailing: Wrap(
                      spacing: 6,
                      children: [
                        if (app.hasAuxPane)
                          OutlinedButton(
                            onPressed: () =>
                                widget.onOpenMcpAppInSidePanel(app),
                            child: const Text('Side Panel'),
                          ),
                        if (app.hasGlobal)
                          ElevatedButton(
                            onPressed: () => widget.onOpenMcpAppGlobal(app),
                            child: const Text('Full Page'),
                          ),
                      ],
                    ),
                  ),
                ),
              if (inst != null)
                for (final sc in inst.sidecars)
                  for (final v in sc.views)
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.bolt_rounded, color: p.accent),
                        title: Text(v.title.isNotEmpty ? v.title : sc.displayName),
                        subtitle: Text(sc.description,
                            style: TextStyle(color: p.textMuted, fontSize: 12)),
                        trailing: ElevatedButton(
                          onPressed: () => widget.onOpenSidecar(inst, sc, v),
                          child: const Text('Open'),
                        ),
                      ),
                    ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PluginMcpCard extends StatefulWidget {
  final CoreClient client;
  final String pluginPath;
  final PluginMcpServerInfo server;
  final Map<String, TextEditingController> envCtrls;
  final VoidCallback onSaved;

  const _PluginMcpCard({
    required this.client,
    required this.pluginPath,
    required this.server,
    required this.envCtrls,
    required this.onSaved,
  });

  @override
  State<_PluginMcpCard> createState() => _PluginMcpCardState();
}

class _PluginMcpCardState extends State<_PluginMcpCard> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final srv = widget.server;
    final keys = {...srv.envKeys, ...srv.missingEnvKeys}.toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.borderEtched),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dns_outlined, size: 16, color: p.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  srv.serverName,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await widget.client.restartMcpAppServer(srv.serverName);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已重启 ${srv.serverName}')),
                    );
                  }
                },
                icon: const Icon(Icons.restart_alt_rounded, size: 15),
                label: const Text('Restart', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            srv.url.isNotEmpty
                ? srv.url
                : '${srv.command} ${srv.args.join(' ')}',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              color: p.textMuted,
              fontSize: 11.5,
            ),
          ),
          if (keys.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Credentials / Environment Variables',
              style: TextStyle(
                color: p.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            for (final k in keys) ...[
              TextField(
                controller: widget.envCtrls.putIfAbsent(
                  '${srv.key}:$k',
                  () => TextEditingController(),
                ),
                decoration: InputDecoration(
                  labelText: k,
                  hintText: srv.missingEnvKeys.contains(k)
                      ? 'Required'
                      : 'Leave empty to keep existing',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final env = <String, String>{};
                        for (final k in keys) {
                          final val =
                              widget.envCtrls['${srv.key}:$k']?.text.trim() ??
                                  '';
                          if (val.isNotEmpty) env[k] = val;
                        }
                        if (env.isEmpty) return;
                        setState(() => _saving = true);
                        try {
                          await widget.client.updatePluginEnv(
                            pluginPath: widget.pluginPath,
                            serverKey: srv.key,
                            env: env,
                          );
                          await widget.client
                              .restartMcpAppServer(srv.serverName);
                          widget.onSaved();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已保存凭据并重启 MCP 服务')),
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('保存失败: $e')),
                            );
                          }
                        } finally {
                          if (mounted) setState(() => _saving = false);
                        }
                      },
                child: const Text('Save Credentials'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
