// Adapted from DSH Go `home_shell.dart` onto `AgyController` + `AgyScope`.
// Preserves continuous finger-tracking `DrawerDragRecognizer`, `_SideParallax`,
// `_DrawerOverlay`, `AdaptiveScaffold` 3-column layout, and Antigravity surface routing.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../feel/feel.dart';
import '../../models/plugin_models.dart';
import '../../pages/customizations_page.dart';
import '../../state/agy_controller.dart';
import '../../widgets/command_palette.dart';
import '../../widgets/mcp_app_webview.dart';
import '../../widgets/timer_widgets.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_screen.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'adaptive/adaptive_layout.dart';
import 'adaptive/adaptive_rail.dart';
import 'adaptive/adaptive_scaffold.dart';
import 'detail_panel.dart';
import 'drawer_drag.dart';
import 'page_frame.dart' show GlassIconButton;
import 'sessions_drawer.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  late final AnimationController _drawer = AnimationController(
    vsync: this,
    duration: AppMotion.emphasized,
  );
  final ValueNotifier<bool> _drawerOpen = ValueNotifier<bool>(false);
  AdaptiveLayout _layout = const AdaptiveLayout.compact();

  @override
  void initState() {
    super.initState();
    _drawer.addListener(() => _drawerOpen.value = _drawer.value > 0);
  }

  @override
  void dispose() {
    _drawer.dispose();
    _drawerOpen.dispose();
    super.dispose();
  }

  double _drawerWidth(BuildContext context) => math.min(
        AdaptiveMetrics.sidebarWidth + MediaQuery.paddingOf(context).left,
        MediaQuery.sizeOf(context).width - 56,
      );

  void _slideOpen(AnimationController side) {
    FocusManager.instance.primaryFocus?.unfocus();
    side.animateTo(
      1,
      curve: AppMotion.glide,
      duration: AppMotion.of(context, AppMotion.emphasized),
    );
  }

  void _slideClosed(AnimationController side) {
    FocusManager.instance.primaryFocus?.unfocus();
    side.animateBack(
      0,
      curve: AppMotion.glide,
      duration: AppMotion.of(context, AppMotion.standard),
    );
  }

  void _openDrawer() => _slideOpen(_drawer);
  void _closeDrawer() => _slideClosed(_drawer);

  void _onMenu(AgyController ctrl) {
    switch (_layout.menuAction) {
      case MenuAction.overlay:
        _openDrawer();
      case MenuAction.expand:
        ctrl.setSidebarOpen(true);
      case MenuAction.collapse:
        ctrl.setSidebarOpen(false);
    }
  }

  void _onDragStart(AnimationController side) {
    side.stop();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _onDragDelta(AnimationController side, double width, double opening) {
    if (width <= 0) return;
    side.value = (side.value + opening / width).clamp(0.0, 1.0);
  }

  void _onDragEnd(AnimationController side, double width, double velocity) {
    if (velocity.abs() >= kMinFlingVelocity && width > 0) {
      final target = velocity > 0 ? 1.0 : 0.0;
      if (AppMotion.reduced(context)) {
        side.value = target;
        return;
      }
      final spring = AppMotion.settle(
        AppMotion.flingSpring,
        side.value,
        target,
        velocity / width,
        landing: false,
      );
      if (velocity > 0) {
        side.animateWith(spring);
      } else {
        side.animateBackWith(spring);
      }
      return;
    }
    if (side.value >= 0.5) {
      _slideOpen(side);
    } else {
      _slideClosed(side);
    }
  }

  Map<Type, GestureRecognizerFactory> get _drawerGestures {
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return {
      DrawerDragRecognizer: GestureRecognizerFactoryWithHandlers<DrawerDragRecognizer>(
        () => DrawerDragRecognizer(
          isOpen: () => _drawer.value > 0,
          onStart: () => _onDragStart(_drawer),
          onDelta: (dx) => _onDragDelta(_drawer, _drawerWidth(context), dx),
          onEnd: (velocity) => _onDragEnd(_drawer, _drawerWidth(context), velocity),
          debugOwner: this,
        ),
        (recognizer) => recognizer.gestureSettings = settings,
      ),
    };
  }

  void _openSettings(BuildContext context) {
    Feel.tap();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
    Future<void>.delayed(AppMotion.slow, () {
      if (mounted) _drawer.value = 0;
    });
  }

  void _openCommandPalette(BuildContext context, AgyController ctrl) {
    Feel.tap();
    showCommandPalette(
      context: context,
      client: ctrl.client,
      workspace: ctrl.workspace,
      sessions: ctrl.sessions,
      plugins: ctrl.customizations.plugins,
      skills: ctrl.customizations.skills,
      onNewConversation: () => ctrl.newConversation(),
      onOpenCustomizations: ({int tab = 0, String? pluginId}) {
        ctrl.setActiveSurface(
          MainSurfaceKind.customizations,
          customizationsTab: tab,
          targetPluginId: pluginId,
        );
      },
      onOpenReview: ctrl.openReviewInSidePanel,
      onOpenFiles: ctrl.openFilesInSidePanel,
      onOpenTerminal: ctrl.openTerminalInSidePanel,
      onOpenSettings: () => _openSettings(context),
      onSelectSession: (s) => ctrl.loadConversation(s),
      onOpenFile: (path) => ctrl.openFileInSidePanel(path),
      onRunSkill: (name) => ctrl.insertSlashCommand('/$name'),
    );
  }

  Widget _buildActiveSurface(BuildContext context, AgyController ctrl) {
    switch (ctrl.activeSurface) {
      case MainSurfaceKind.customizations:
        return _SubSurfaceScaffold(
          title: '插件、Skill 与 MCP',
          onBack: () => ctrl.setActiveSurface(MainSurfaceKind.chat),
          onOpenMenu: _layout.menuAction == MenuAction.overlay ? () => _onMenu(ctrl) : null,
          child: CustomizationsPage(
            client: ctrl.client,
            workspace: ctrl.workspace,
            data: ctrl.customizations,
            marketplace: ctrl.marketplace,
            mcpApps: ctrl.mcpApps,
            loadingCustomizations: ctrl.loadingCustomizations,
            loadingMarketplace: ctrl.loadingMarketplace,
            sessionActive: ctrl.status.sessionActive,
            pendingAcpReload: ctrl.pendingAcpReload,
            initialTab: ctrl.customizationsInitialTab,
            initialTargetPluginId: ctrl.customizationsTargetPlugin,
            onRefreshAll: ctrl.refreshCustomizationsAndApps,
            onReloadAcpSession: ctrl.reloadAcpSession,
            onMarkAcpNeedsReload: ctrl.markAcpNeedsReload,
            onUsePromptInChat: (prompt) {
              ctrl.setActiveSurface(MainSurfaceKind.chat);
              ctrl.promptCtrl.text = prompt;
              ctrl.promptCtrl.selection = TextSelection.fromPosition(
                TextPosition(offset: prompt.length),
              );
              ctrl.promptFocus.requestFocus();
            },
            onOpenMcpAppInSidePanel: (app) {
              ctrl.setActiveSurface(MainSurfaceKind.chat);
              ctrl.openMcpAppInSidePanel(app);
            },
            onOpenMcpAppGlobal: (app) {
              ctrl.setActiveSurface(MainSurfaceKind.globalPlugin, globalPlugin: app);
            },
            onOpenSidecar: (pl, sc, v) {
              ctrl.setActiveSurface(MainSurfaceKind.chat);
              ctrl.openSidecarInSidePanel(pl, sc, v);
            },
            onOpenUrl: ctrl.openBrowserInSidePanel,
          ),
        );
      case MainSurfaceKind.automations:
        return _SubSurfaceScaffold(
          title: '定时自动化与任务',
          onBack: () => ctrl.setActiveSurface(MainSurfaceKind.chat),
          onOpenMenu: _layout.menuAction == MenuAction.overlay ? () => _onMenu(ctrl) : null,
          child: ScheduledTasksPanel(
            timers: ctrl.activeTimers,
            onCancelTimer: ctrl.cancelTimer,
            onCreateLocalTimer: ctrl.createLocalTimer,
          ),
        );
      case MainSurfaceKind.globalPlugin:
        final app = ctrl.activeGlobalPlugin;
        if (app != null) {
          return _SubSurfaceScaffold(
            title: app.labelFor('global'),
            onBack: () => ctrl.setActiveSurface(MainSurfaceKind.chat),
            onOpenMenu: _layout.menuAction == MenuAction.overlay ? () => _onMenu(ctrl) : null,
            child: McpAppWebView(
              client: ctrl.client,
              tool: app,
              mode: McpAppSurfaceMode.global,
              onOpenUrl: ctrl.openBrowserInSidePanel,
            ),
          );
        }
        return ChatScreen(
          onOpenDrawer: () => _onMenu(ctrl),
          onOpenSettings: () => _openSettings(context),
          onOpenCommandPalette: () => _openCommandPalette(context, ctrl),
        );
      case MainSurfaceKind.chat:
        return ChatScreen(
          onOpenDrawer: () => _onMenu(ctrl),
          onOpenSettings: () => _openSettings(context),
          onOpenCommandPalette: () => _openCommandPalette(context, ctrl),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final width = _drawerWidth(context);
    final hasSession = ctrl.status.sessionActive ||
        ctrl.meta.sessionId.isNotEmpty ||
        ctrl.messages.isNotEmpty ||
        ctrl.sideTabs.isNotEmpty;
    final layout = _layout = AdaptiveLayout.resolve(
      window: MediaQuery.sizeOf(context),
      padding: MediaQuery.paddingOf(context),
      hasSession: hasSession,
      sidebarOpen: ctrl.sidebarOpen,
      panelOpen: ctrl.panelOpen,
    );
    final sidebar = layout.left == LeftPane.sidebar;
    final showOverlaySidePanel = layout.detail != DetailPresentation.panel && ctrl.sidePanelOpen;

    return ListenableBuilder(
      listenable: _drawerOpen,
      builder: (context, child) => PopScope(
        canPop: !_drawerOpen.value &&
            !showOverlaySidePanel &&
            ctrl.activeSurface == MainSurfaceKind.chat,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_drawerOpen.value) {
            _closeDrawer();
          } else if (showOverlaySidePanel) {
            ctrl.closeSidePanel();
          } else if (ctrl.activeSurface != MainSurfaceKind.chat) {
            ctrl.setActiveSurface(MainSurfaceKind.chat);
          }
        },
        child: child!,
      ),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: dshSystemOverlay(Theme.of(context).brightness),
        child: Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            children: [
              ListenableBuilder(
                listenable: _drawerOpen,
                builder: (context, child) => ExcludeSemantics(
                  excluding: _drawerOpen.value,
                  child: child!,
                ),
                child: _SideParallax(
                  drawer: _drawer,
                  drawerWidth: width,
                  child: AdaptiveScaffold(
                    layout: layout,
                    animate: ctrl.layoutLoaded,
                    body: RawGestureDetector(
                      behavior: HitTestBehavior.translucent,
                      gestures: sidebar ? const {} : _drawerGestures,
                      child: _buildActiveSurface(context, ctrl),
                    ),
                    sidebar: SessionsDrawer(
                      key: const ValueKey('persistent-sidebar'),
                      isPersistentSidebar: true,
                      onClose: () {},
                      onOpenSettings: () => _openSettings(context),
                      onOpenCommandPalette: () => _openCommandPalette(context, ctrl),
                    ),
                    rail: AdaptiveRail(
                      onMenu: () => _onMenu(ctrl),
                      menuTooltip: AdaptiveChrome.menuTooltipFor(layout),
                      onSearch: () => _openCommandPalette(context, ctrl),
                      onPlugins: () => ctrl.setActiveSurface(MainSurfaceKind.customizations, customizationsTab: 1),
                      onUsage: () => openAgyDetail(context, tab: AgyDetailTab.usage),
                      onSettings: () => _openSettings(context),
                    ),
                    panel: (layout.panelAvailable && hasSession)
                        ? const AgyDetailPanel(isPanel: true)
                        : null,
                  ),
                ),
              ),
              if (showOverlaySidePanel)
                Positioned.fill(
                  child: Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: AgyDetailPanel(
                      isPanel: false,
                      onClose: ctrl.closeSidePanel,
                    ),
                  ),
                ),
              Positioned.fill(
                child: RawGestureDetector(
                  behavior: HitTestBehavior.deferToChild,
                  gestures: _drawerGestures,
                  child: _DrawerOverlay(
                    animation: _drawer,
                    width: width,
                    drawer: SessionsDrawer(
                      onClose: _closeDrawer,
                      onOpenSettings: () => _openSettings(context),
                      onOpenCommandPalette: () => _openCommandPalette(context, ctrl),
                    ),
                    onClose: _closeDrawer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubSurfaceScaffold extends StatelessWidget {
  const _SubSurfaceScaffold({
    required this.title,
    required this.onBack,
    this.onOpenMenu,
    required this.child,
  });

  final String title;
  final VoidCallback onBack;
  final VoidCallback? onOpenMenu;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(12, top + 6, 12, 6),
          child: Row(
            children: [
              GlassIconButton(
                icon: AppIcons.back,
                tooltip: '返回对话',
                onPressed: () {
                  Feel.tap();
                  onBack();
                },
              ),
              if (onOpenMenu != null) ...[
                const SizedBox(width: 8),
                GlassIconButton(
                  icon: AppIcons.menu,
                  tooltip: '菜单',
                  onPressed: () {
                    Feel.tap();
                    onOpenMenu!();
                  },
                ),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
        ),
        Divider(
          height: 1,
          thickness: 0.5,
          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _SideParallax extends StatelessWidget {
  const _SideParallax({
    required this.drawer,
    required this.drawerWidth,
    required this.child,
  });

  final Animation<double> drawer;
  final double drawerWidth;
  final Widget child;

  static const _share = 0.14;
  static const _still = AlwaysStoppedAnimation<double>(0);

  @override
  Widget build(BuildContext context) {
    final fluid = AppMotion.fluid(context);
    return AnimatedBuilder(
      animation: fluid ? drawer : _still,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: fluid ? Offset(_share * drawer.value * drawerWidth, 0) : Offset.zero,
        child: child,
      ),
    );
  }
}

class _DrawerOverlay extends StatelessWidget {
  const _DrawerOverlay({
    required this.animation,
    required this.width,
    required this.drawer,
    required this.onClose,
  });

  final Animation<double> animation;
  final double width;
  final Widget drawer;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scrim = DshSurfaces.of(context).scrim;
    return AnimatedBuilder(
      animation: animation,
      child: RepaintBoundary(child: drawer),
      builder: (context, drawerChild) {
        final progress = animation.value;
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                ignoring: progress == 0,
                child: GestureDetector(
                  onTap: onClose,
                  child: ColoredBox(color: scrim.withValues(alpha: scrim.a * progress)),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: width,
              child: Visibility(
                visible: progress > 0,
                maintainState: true,
                child: Transform.translate(
                  offset: Offset((progress - 1) * (width + 24), 0),
                  child: drawerChild!,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
