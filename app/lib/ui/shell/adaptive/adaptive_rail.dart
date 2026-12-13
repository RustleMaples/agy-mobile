// The folded conversation list of a wide window: a
// column of round keys, like DSH Web's 56px sidebar rail.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../state/agy_controller.dart';
import '../../common/status_dot.dart';
import '../../theme/app_icons.dart';
import '../page_frame.dart' show GlassIconButton;
import 'adaptive_layout.dart';

/// The rail: ≡ (the whole list) and search on top, level with the chat
/// header's keys; plugins, quota/status and settings at the bottom, level with
/// the composer's lower edge.
class AdaptiveRail extends StatelessWidget {
  const AdaptiveRail({
    super.key,
    required this.onMenu,
    required this.menuTooltip,
    required this.onSearch,
    required this.onPlugins,
    required this.onUsage,
    required this.onSettings,
  });

  final VoidCallback onMenu;
  final String menuTooltip;
  final VoidCallback onSearch;
  final VoidCallback onPlugins;
  final VoidCallback onUsage;
  final VoidCallback onSettings;

  /// Top of the first key: centred on the chat header's bar.
  static double topOf(BuildContext context) =>
      MediaQuery.paddingOf(context).top +
      (56.0 - AdaptiveMetrics.key) / 2;

  /// Gap under the last key: the composer's (8 above the gesture bar, or the
  /// screen edge, plus its own 8).
  static double bottomOf(BuildContext context) =>
      math.max(MediaQuery.paddingOf(context).bottom, 8.0) + 8.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ctrl = AgyScope.of(context);
    final st = ctrl.status;
    final tone = !st.rootfsInstalled || !st.agyInstalled
        ? StatusTone.warn
        : st.sessionActive
            ? (ctrl.isStreaming ? StatusTone.busy : StatusTone.ok)
            : StatusTone.busy;
    final tip = !st.rootfsInstalled || !st.agyInstalled
        ? '需初始化环境'
        : st.sessionActive
            ? (ctrl.compactQuotaSummary() != null
                ? '订阅配额 ${ctrl.compactQuotaSummary()}'
                : '本机引擎已就绪')
            : '正在连接引擎…';
    const gap = SizedBox(height: AdaptiveMetrics.gap);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        MediaQuery.paddingOf(context).left + AdaptiveMetrics.edge,
        topOf(context),
        AdaptiveMetrics.edge,
        bottomOf(context),
      ),
      child: BackdropGroup(
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassIconButton(
                    key: const ValueKey('rail-menu'),
                    icon: AppIcons.menu,
                    tooltip: menuTooltip,
                    onPressed: onMenu,
                  ),
                  gap,
                  GlassIconButton(
                    key: const ValueKey('rail-search'),
                    icon: AppIcons.search,
                    tooltip: l10n.shellSearchChats,
                    onPressed: onSearch,
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassIconButton(
                    key: const ValueKey('rail-plugins'),
                    icon: AppIcons.plugin,
                    tooltip: '插件与自定义',
                    onPressed: onPlugins,
                  ),
                  gap,
                  GlassIconButton(
                    key: const ValueKey('rail-usage'),
                    icon: AppIcons.chart,
                    tooltip: tip,
                    onPressed: onUsage,
                    badge: StatusDot(tone: tone, size: 7),
                  ),
                  gap,
                  GlassIconButton(
                    key: const ValueKey('rail-settings'),
                    icon: AppIcons.settings,
                    tooltip: l10n.commonSettings,
                    onPressed: onSettings,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
