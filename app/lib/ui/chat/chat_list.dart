// Adapted from DSH Go `chat_list.dart` onto `AgyController` + `ChatMessage`.
// Preserves DSH Go's reading column geometry, per-message selection boundaries,
// top/bottom glass insets, older-history pill, and floating chrome jump-to-bottom FAB.

import 'package:flutter/material.dart';

import '../../feel/feel.dart';
import '../../models/chat_models.dart';
import '../../state/agy_controller.dart';
import '../common/fluid_bits.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import 'composer_toast.dart' show composerToastGap;
import 'widgets/assistant_message.dart';
import 'widgets/attachments.dart';
import 'widgets/user_bubble.dart';

class ChatList extends StatelessWidget {
  const ChatList({
    super.key,
    required this.topInset,
    required this.bottomInset,
    required this.onScrolledUnder,
    required this.onOpenUsage,
  });

  final double topInset;
  final double bottomInset;
  final ValueNotifier<double> onScrolledUnder;
  final VoidCallback onOpenUsage;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final (maxProseWidth, vPad) = ctrl.densityMetrics();
    final msgs = ctrl.messages;
    final hiddenCount = ctrl.hiddenHistoryCount ?? 0;

    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical) {
          final next = (n.metrics.pixels / 24.0).clamp(0.0, 1.0);
          if ((next - onScrolledUnder.value).abs() > 0.01) {
            onScrolledUnder.value = next;
          }
        }
        return false;
      },
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxProseWidth),
          child: ListView.builder(
            controller: ctrl.scrollCtrl,
            padding: EdgeInsets.fromLTRB(
              AppSpace.gutter,
              topInset + 8,
              AppSpace.gutter,
              bottomInset + 20,
            ),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: msgs.length + (hiddenCount > 0 ? 1 : 0),
            itemBuilder: (context, index) {
              if (hiddenCount > 0 && index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Center(
                    child: GlassSurface(
                      tier: GlassTier.chrome,
                      stadium: true,
                      onTap: () {
                        Feel.tap();
                        ctrl.revealMoreHistory();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        child: Text(
                          '加载更早消息（还有 $hiddenCount 条）',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: Theme.of(context).colorScheme.primary),
                        ),
                      ),
                    ),
                  ),
                );
              }

              final msgIdx = hiddenCount > 0 ? index - 1 : index;
              final m = msgs[msgIdx];
              final isLast = msgIdx == msgs.length - 1;

              if (m.role == 'user') {
                final att = (m.images.isNotEmpty || m.fileAttachments.isNotEmpty)
                    ? SentAttachments(images: m.images, files: m.fileAttachments)
                    : null;
                return Padding(
                  key: ValueKey('msg-${m.id}'),
                  padding: EdgeInsets.only(bottom: isLast ? vPad : AppSpace.betweenTurns * 0.65),
                  child: UserBubble(
                    text: m.text,
                    attachments: att,
                    onEdit: ctrl.isStreaming ? null : () => ctrl.editAndResend(msgIdx),
                    onQuote: (q) => ctrl.setQuote(q),
                  ),
                );
              }

              return Padding(
                key: ValueKey('msg-${m.id}'),
                padding: EdgeInsets.only(bottom: isLast ? vPad : AppSpace.betweenTurns),
                child: AssistantMessage(
                  message: m,
                  showActions: !m.isStreaming,
                  onQuote: (q) => ctrl.setQuote(q),
                  onOpenUsage: onOpenUsage,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Floating frosted glass circle jump-to-bottom button above the composer.
class ChatJumpToBottomButton extends StatelessWidget {
  const ChatJumpToBottomButton({
    super.key,
    required this.visible,
    required this.bottomOffset,
    required this.onTap,
  });

  final bool visible;
  final double bottomOffset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final themeStyle = DshThemeStyle.of(context);
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottomOffset + composerToastGap,
      child: IgnorePointer(
        ignoring: !visible,
        child: Center(
          child: AnimatedScale(
            scale: visible ? 1.0 : 0.8,
            duration: AppMotion.of(context, AppMotion.quick),
            curve: AppMotion.std,
            child: AnimatedOpacity(
              opacity: visible ? 1.0 : 0.0,
              duration: AppMotion.of(context, AppMotion.quick),
              child: SizedBox.square(
                dimension: 38,
                child: GlassSurface(
                  tier: GlassTier.chrome,
                  style: themeStyle.headerGlass(colors),
                  circle: true,
                  onTap: () {
                    Feel.tick();
                    onTap();
                  },
                  child: Center(
                    child: Icon(AppIcons.scrollToBottom, size: 18, color: colors.onSurface),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
