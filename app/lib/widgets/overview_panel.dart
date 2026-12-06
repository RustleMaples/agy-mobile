import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../models/plugin_models.dart';
import '../theme/prism_theme.dart';

class OverviewSectionPrefs {
  final bool showArtifacts;
  final bool showSteps;
  final bool showModifiedFiles;
  final bool showBackgroundTasks;
  final bool showUploads;

  const OverviewSectionPrefs({
    this.showArtifacts = true,
    this.showSteps = true,
    this.showModifiedFiles = false,
    this.showBackgroundTasks = true,
    this.showUploads = false,
  });

  OverviewSectionPrefs copyWith({
    bool? showArtifacts,
    bool? showSteps,
    bool? showModifiedFiles,
    bool? showBackgroundTasks,
    bool? showUploads,
  }) {
    return OverviewSectionPrefs(
      showArtifacts: showArtifacts ?? this.showArtifacts,
      showSteps: showSteps ?? this.showSteps,
      showModifiedFiles: showModifiedFiles ?? this.showModifiedFiles,
      showBackgroundTasks: showBackgroundTasks ?? this.showBackgroundTasks,
      showUploads: showUploads ?? this.showUploads,
    );
  }
}

class OverviewPanel extends StatefulWidget {
  final bool isSheet;
  final GitReviewData? gitReview;
  final List<ArtifactItem> artifacts;
  final List<PlanStep> plan;
  final List<ActiveScheduleTimer> activeTimers;
  final List<String> uploadedFiles;
  final List<McpAppTool> auxPaneApps;
  final List<({InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view})>
      auxPaneSidecars;
  final OverviewSectionPrefs sectionPrefs;
  final ValueChanged<OverviewSectionPrefs> onSectionPrefsChanged;
  final VoidCallback onOpenReview;
  final VoidCallback onOpenFiles;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenCustomizations;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final ValueChanged<McpAppTool> onOpenMcpApp;
  final void Function(InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view)
      onOpenSidecar;
  final ValueChanged<String> onCancelTimer;

  const OverviewPanel({
    super.key,
    this.isSheet = false,
    required this.gitReview,
    required this.artifacts,
    required this.plan,
    required this.activeTimers,
    required this.uploadedFiles,
    required this.auxPaneApps,
    required this.auxPaneSidecars,
    required this.sectionPrefs,
    required this.onSectionPrefsChanged,
    required this.onOpenReview,
    required this.onOpenFiles,
    required this.onOpenTerminal,
    required this.onOpenCustomizations,
    required this.onOpenArtifact,
    required this.onOpenMcpApp,
    required this.onOpenSidecar,
    required this.onCancelTimer,
  });

  @override
  State<OverviewPanel> createState() => _OverviewPanelState();
}

class _OverviewPanelState extends State<OverviewPanel> {
  bool _pluginsExpanded = false;
  final Set<String> _collapsedSections = {};
  final Set<String> _seeAllSections = {};

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final git = widget.gitReview;
    final hasDiff = git != null &&
        git.isGitRepo &&
        (git.totalAdded > 0 || git.totalDeleted > 0 || git.files.isNotEmpty);

    final prefs = widget.sectionPrefs;
    final showArtifacts = prefs.showArtifacts && widget.artifacts.isNotEmpty;
    final showSteps = prefs.showSteps && widget.plan.isNotEmpty;
    final showTasks =
        prefs.showBackgroundTasks && widget.activeTimers.isNotEmpty;
    final showModFiles =
        prefs.showModifiedFiles && git != null && git.files.isNotEmpty;
    final showUploads = prefs.showUploads && widget.uploadedFiles.isNotEmpty;
    final hasAnySection =
        showArtifacts || showSteps || showTasks || showModFiles || showUploads;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: Overview + Customize Sections (⋮)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Overview',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Customize Sections',
                icon: Icon(Icons.more_vert_rounded,
                    size: 16, color: p.textMuted),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                color: p.surfaceElevated,
                onSelected: (key) {
                  switch (key) {
                    case 'artifacts':
                      widget.onSectionPrefsChanged(
                        prefs.copyWith(showArtifacts: !prefs.showArtifacts),
                      );
                      break;
                    case 'steps':
                      widget.onSectionPrefsChanged(
                        prefs.copyWith(showSteps: !prefs.showSteps),
                      );
                      break;
                    case 'tasks':
                      widget.onSectionPrefsChanged(
                        prefs.copyWith(
                          showBackgroundTasks: !prefs.showBackgroundTasks,
                        ),
                      );
                      break;
                    case 'modified':
                      widget.onSectionPrefsChanged(
                        prefs.copyWith(
                          showModifiedFiles: !prefs.showModifiedFiles,
                        ),
                      );
                      break;
                    case 'uploads':
                      widget.onSectionPrefsChanged(
                        prefs.copyWith(showUploads: !prefs.showUploads),
                      );
                      break;
                  }
                },
                itemBuilder: (_) => [
                  _sectionMenuItem(p, 'artifacts', 'Artifacts', prefs.showArtifacts),
                  _sectionMenuItem(p, 'steps', 'Steps', prefs.showSteps),
                  _sectionMenuItem(
                      p, 'tasks', 'Background Tasks', prefs.showBackgroundTasks),
                  _sectionMenuItem(
                      p, 'modified', 'Modified Files', prefs.showModifiedFiles),
                  _sectionMenuItem(p, 'uploads', 'Uploads', prefs.showUploads),
                ],
              ),
            ],
          ),
        ),

        // 4 Top Launcher Rows
        _LauncherRow(
          icon: Icons.difference_outlined,
          label: 'Review',
          trailing: hasDiff
              ? Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10.5,
                    ),
                    children: [
                      TextSpan(
                        text: '+${git.totalAdded}',
                        style: TextStyle(color: p.success),
                      ),
                      TextSpan(
                        text: ' -${git.totalDeleted}',
                        style: TextStyle(color: p.danger),
                      ),
                    ],
                  ),
                )
              : null,
          onTap: widget.onOpenReview,
        ),
        _LauncherRow(
          icon: Icons.description_outlined,
          label: 'Files',
          onTap: widget.onOpenFiles,
        ),
        _LauncherRow(
          icon: Icons.terminal_rounded,
          label: 'Terminal',
          onTap: widget.onOpenTerminal,
        ),
        _LauncherRow(
          icon: Icons.extension_outlined,
          label: 'Plugins',
          trailing: Icon(
            _pluginsExpanded
                ? Icons.keyboard_arrow_down_rounded
                : Icons.chevron_right_rounded,
            size: 16,
            color: p.textMuted,
          ),
          onTap: () => setState(() => _pluginsExpanded = !_pluginsExpanded),
        ),

        if (_pluginsExpanded)
          Container(
            margin: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: p.borderEtched),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final app in widget.auxPaneApps)
                  _SubRow(
                    icon: Icons.widgets_outlined,
                    label: app.labelFor('aux_pane'),
                    onTap: () => widget.onOpenMcpApp(app),
                  ),
                for (final sc in widget.auxPaneSidecars)
                  _SubRow(
                    icon: Icons.bolt_rounded,
                    label: sc.view.title.isNotEmpty
                        ? sc.view.title
                        : sc.sidecar.displayName,
                    onTap: () => widget.onOpenSidecar(
                        sc.plugin, sc.sidecar, sc.view),
                  ),
                if (widget.auxPaneApps.isEmpty && widget.auxPaneSidecars.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    child: Text(
                      'No side-pane plugins active',
                      style: TextStyle(color: p.textMuted, fontSize: 11),
                    ),
                  ),
                Divider(height: 1, color: p.borderEtched),
                _SubRow(
                  icon: Icons.storefront_outlined,
                  label: 'Open Customizations',
                  onTap: widget.onOpenCustomizations,
                ),
              ],
            ),
          ),

        if (hasAnySection) ...[
          Divider(height: 1, color: p.borderEtched),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: widget.isSheet ? 340 : 280,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showArtifacts)
                    _buildSection(
                      p: p,
                      id: 'artifacts',
                      title: 'Artifacts',
                      count: widget.artifacts.length,
                      items: widget.artifacts
                          .map((a) => _SectionEntryWidget(
                                icon: a.filename
                                        .toLowerCase()
                                        .contains('walkthrough')
                                    ? Icons.menu_book_outlined
                                    : Icons.article_outlined,
                                label: a.title,
                                onTap: () => widget.onOpenArtifact(a),
                              ))
                          .toList(),
                    ),
                  if (showSteps)
                    _buildSection(
                      p: p,
                      id: 'steps',
                      title: 'Steps',
                      count: widget.plan.length,
                      items: widget.plan
                          .map((s) => _SectionEntryWidget(
                                icon: s.status == 'done'
                                    ? Icons.check_circle_outline_rounded
                                    : (s.status == 'in_progress'
                                        ? Icons.timelapse_rounded
                                        : Icons.radio_button_unchecked_rounded),
                                iconColor: s.status == 'done'
                                    ? p.success
                                    : (s.status == 'in_progress'
                                        ? p.accent
                                        : p.textMuted),
                                label: s.content,
                              ))
                          .toList(),
                    ),
                  if (showTasks)
                    _buildSection(
                      p: p,
                      id: 'tasks',
                      title: 'Background Tasks',
                      count: widget.activeTimers.length,
                      items: widget.activeTimers
                          .map((t) => _SectionEntryWidget(
                                icon: Icons.schedule_rounded,
                                label: t.prompt,
                                trailing: GestureDetector(
                                  onTap: () => widget.onCancelTimer(t.id),
                                  child: Icon(Icons.close_rounded,
                                      size: 13, color: p.textMuted),
                                ),
                              ))
                          .toList(),
                    ),
                  if (showModFiles)
                    _buildSection(
                      p: p,
                      id: 'modified',
                      title: 'Modified Files',
                      count: git.files.length,
                      items: git.files
                          .map((f) => _SectionEntryWidget(
                                icon: Icons.edit_document,
                                label: f.path,
                                onTap: widget.onOpenReview,
                              ))
                          .toList(),
                    ),
                  if (showUploads)
                    _buildSection(
                      p: p,
                      id: 'uploads',
                      title: 'Uploads',
                      count: widget.uploadedFiles.length,
                      items: widget.uploadedFiles
                          .map((name) => _SectionEntryWidget(
                                icon: Icons.attach_file_rounded,
                                label: name,
                              ))
                          .toList(),
                    ),
                ],
              ),
            ),
          ),
        ] else
          const SizedBox(height: 4),
      ],
    );

    if (widget.isSheet) {
      return Container(
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          border: Border.all(color: p.border),
        ),
        child: SafeArea(top: false, child: content),
      );
    }

    return Container(
      width: 244,
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(
              p.brightness == Brightness.dark ? 96 : 24,
            ),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }

  PopupMenuItem<String> _sectionMenuItem(
    PrismPalette p,
    String value,
    String label,
    bool checked,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 18,
            child: checked
                ? Icon(Icons.check_rounded, size: 15, color: p.accent)
                : null,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: p.textPrimary, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required PrismPalette p,
    required String id,
    required String title,
    required int count,
    required List<Widget> items,
  }) {
    final collapsed = _collapsedSections.contains(id);
    final showAll = _seeAllSections.contains(id);
    final visible = showAll ? items : items.take(4).toList();
    final hasMore = !showAll && items.length > 4;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() {
            if (collapsed) {
              _collapsedSections.remove(id);
            } else {
              _collapsedSections.add(id);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textMuted,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!collapsed) ...[
          ...visible,
          if (hasMore)
            InkWell(
              onTap: () => setState(() => _seeAllSections.add(id)),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Text(
                  'See all (${items.length})',
                  style: TextStyle(color: p.accent, fontSize: 11.5),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _LauncherRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget? trailing;
  final VoidCallback onTap;

  const _LauncherRow({
    required this.icon,
    required this.label,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
        child: Row(
          children: [
            Icon(icon, size: 15, color: p.textSecondary),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

class _SubRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _SubRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
        child: Row(
          children: [
            Icon(icon, size: 14, color: p.accent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textPrimary, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionEntryWidget extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SectionEntryWidget({
    required this.icon,
    this.iconColor,
    required this.label,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 14, color: iconColor ?? p.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.textPrimary, fontSize: 12),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 6),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
