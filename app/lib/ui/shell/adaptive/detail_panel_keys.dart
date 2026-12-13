// The two keys that fold and unfold 对话详情 beside the chat.

import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../state/agy_controller.dart';
import '../../common/smooth_size.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import '../page_frame.dart' show GlassIconButton;
import 'adaptive_layout.dart';
import 'adaptive_scaffold.dart';

/// The glyph of both keys: a frame with a column on its right.
const detailPanelIcon = AppIcons.sidebar;

/// The chat header's corner key: unfolds 对话详情 again. Draws nothing on
/// phones, without a conversation, or while the panel shows. Goes last in
/// the header row, after the new-chat key.
class DetailPanelKey extends StatelessWidget {
  const DetailPanelKey({super.key, this.gap = AdaptiveMetrics.gap});

  /// Space before the key (the header's gap between pieces).
  final double gap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shows = AdaptiveChrome.maybeOf(context)?.showsPanelKey ?? false;
    return SmoothSize(
      duration: AppMotion.of(context, AppMotion.quick),
      curve: AppMotion.std,
      alignment: Alignment.centerRight,
      child: shows
          ? Padding(
              padding: EdgeInsets.only(left: gap),
              child: GlassIconButton(
                key: const ValueKey('chat-panel-key'),
                icon: detailPanelIcon,
                tooltip: l10n.shellChatDetails,
                onPressed: () => AgyScope.read(context).setPanelOpen(true),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// The panel's own key, at the end of its bar: folds it away.
class DetailPanelCollapseKey extends StatelessWidget {
  const DetailPanelCollapseKey({super.key});

  @override
  Widget build(BuildContext context) => GlassIconButton(
        key: const ValueKey('panel-collapse'),
        icon: detailPanelIcon,
        tooltip: context.l10n.shellCollapseDetails,
        onPressed: () => AgyScope.read(context).setPanelOpen(false),
      );
}
