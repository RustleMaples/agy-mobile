// Adaptive detail / workspace / telemetry panel (`概览` / `工作区` / `用量`).

import 'package:flutter/material.dart';

import '../../feel/feel.dart';
import '../../state/agy_controller.dart';
import '../../widgets/overview_panel.dart';
import '../../widgets/side_panel.dart';
import '../chat/usage_sheet.dart';
import '../common/segmented_pill.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'adaptive/detail_panel_keys.dart';
import 'adaptive/open_detail.dart';

/// Opens 对话详情 using adaptive presentation (side panel on wide tablets,
/// two-height bottom sheet on medium windows, pushed page on narrow phones).
void openAgyDetail(
  BuildContext context, {
  AgyDetailTab? tab,
  bool toggle = false,
}) {
  openAdaptiveDetail(
    context,
    tab: tab,
    toggle: toggle,
    page: (_) => Scaffold(
      body: AgyDetailPanel(
        isPanel: false,
        onClose: () => Navigator.of(context).maybePop(),
      ),
    ),
    sheet: (_) => const AgyDetailPanel(
      isPanel: false,
      isSheet: true,
    ),
  );
}

class AgyDetailPanel extends StatelessWidget {
  const AgyDetailPanel({
    super.key,
    required this.isPanel,
    this.isSheet = false,
    this.onClose,
  });

  final bool isPanel;
  final bool isSheet;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);

    final topInset = isSheet ? 0.0 : MediaQuery.paddingOf(context).top;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(12, topInset + 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: SegmentedPill<AgyDetailTab>(
              segments: const [
                PillSegment(AgyDetailTab.overview, '概览'),
                PillSegment(AgyDetailTab.workspace, '工作区'),
                PillSegment(AgyDetailTab.usage, '用量'),
              ],
              selected: ctrl.detailTab,
              onChanged: (t) {
                Feel.tick();
                ctrl.setDetailTab(t);
              },
            ),
          ),
          const SizedBox(width: 8),
          if (isPanel)
            const DetailPanelCollapseKey()
          else if (!isSheet)
            IconButton(
              icon: Icon(AppIcons.close, size: 20, color: dsh.textTertiary),
              tooltip: '关闭',
              onPressed: () {
                Feel.tap();
                if (onClose != null) {
                  onClose!();
                } else {
                  Navigator.of(context).maybePop();
                }
              },
            ),
        ],
      ),
    );

    final uploads = <String>[];
    for (final m in ctrl.messages.where((m) => m.role == 'user')) {
      for (final f in m.fileAttachments) {
        if (!uploads.contains(f.name)) uploads.add(f.name);
      }
    }

    void closeOverlay() {
      if (!isPanel && onClose != null) {
        onClose!();
      }
    }

    final Widget body = switch (ctrl.detailTab) {
      AgyDetailTab.overview => OverviewPanel(
          isSheet: isSheet,
          gitReview: ctrl.gitReview,
          artifacts: ctrl.artifacts,
          plan: ctrl.plan,
          activeTimers: ctrl.activeTimers,
          uploadedFiles: uploads,
          auxPaneApps: ctrl.auxApps,
          auxPaneSidecars: ctrl.collectAuxPaneSidecars(),
          sectionPrefs: ctrl.overviewPrefs,
          onSectionPrefsChanged: ctrl.saveOverviewPrefs,
          onOpenReview: ctrl.openReviewInSidePanel,
          onOpenFiles: ctrl.openFilesInSidePanel,
          onOpenTerminal: ctrl.openTerminalInSidePanel,
          onOpenCustomizations: () {
            closeOverlay();
            ctrl.setActiveSurface(MainSurfaceKind.customizations, customizationsTab: 1);
          },
          onOpenArtifact: ctrl.openArtifactInSidePanel,
          onOpenMcpApp: ctrl.openMcpAppInSidePanel,
          onOpenSidecar: ctrl.openSidecarInSidePanel,
          onCancelTimer: ctrl.cancelTimer,
        ),
      AgyDetailTab.workspace => ctrl.sideTabs.isEmpty
          ? _EmptyWorkspaceLauncher(
              onReview: ctrl.openReviewInSidePanel,
              onFiles: ctrl.openFilesInSidePanel,
              onTerminal: ctrl.openTerminalInSidePanel,
            )
          : SidePanel(
              client: ctrl.client,
              workspace: ctrl.workspace,
              sessionId: ctrl.meta.sessionId.isNotEmpty ? ctrl.meta.sessionId : null,
              tabs: ctrl.sideTabs,
              activeIndex: ctrl.sideTabIndex,
              maximized: ctrl.sidePanelMaximized,
              isFullScreenPhone: !isPanel,
              artifacts: ctrl.artifacts,
              auxPaneApps: ctrl.auxApps,
              auxPaneSidecars: ctrl.collectAuxPaneSidecars(),
              onSelectTab: ctrl.selectSideTab,
              onCloseTab: ctrl.closeSideTab,
              onPromotePreviewTab: ctrl.promotePreviewSideTab,
              onAddNewTab: ctrl.addNewSideTab,
              onToggleMaximize: ctrl.toggleSidePanelMaximized,
              onClosePanel: onClose ?? ctrl.closeSidePanel,
              onReplaceTab: ctrl.replaceActiveSideTab,
              onOpenFile: (path) => ctrl.openFileInSidePanel(path),
              onOpenArtifact: ctrl.openArtifactInSidePanel,
              onOpenMcpApp: ctrl.openMcpAppInSidePanel,
              onOpenSidecar: ctrl.openSidecarInSidePanel,
              onSendMessage: (txt, {bool startNew = false}) async {
                if (startNew) await ctrl.newConversation();
                await ctrl.sendPrompt(txt);
              },
              onUpdateModelContext: ctrl.updateModelContext,
              onQuoteText: ctrl.setQuote,
              onOpenUrl: ctrl.openBrowserInSidePanel,
            ),
      AgyDetailTab.usage => const UsageBody(scrollable: true),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: isPanel
            ? Border(
                left: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.45), width: 0.5),
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Divider(height: 1, thickness: 0.5, color: colors.outlineVariant.withValues(alpha: 0.45)),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _EmptyWorkspaceLauncher extends StatelessWidget {
  const _EmptyWorkspaceLauncher({
    required this.onReview,
    required this.onFiles,
    required this.onTerminal,
  });

  final VoidCallback onReview;
  final VoidCallback onFiles;
  final VoidCallback onTerminal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(AppIcons.workspaceGroup, size: 32, color: dsh.textTertiary),
            const SizedBox(height: 10),
            Text('工作区面板空闲', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              '打开 Git Diff 审查、文件树或内置终端',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: onReview,
                  icon: const Icon(AppIcons.diff, size: 18),
                  label: const Text('Diff 审查'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onFiles,
                  icon: const Icon(AppIcons.folderOpen, size: 18),
                  label: const Text('文件树'),
                ),
                FilledButton.tonalIcon(
                  onPressed: onTerminal,
                  icon: const Icon(AppIcons.terminal, size: 18),
                  label: const Text('终端'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
