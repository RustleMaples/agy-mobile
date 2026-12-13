// Adapted from DSH Go `approval_card.dart` onto `PendingPermission` + `AgyController`.

import 'package:flutter/material.dart';

import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../../models/chat_models.dart';
import '../../../state/agy_controller.dart';
import '../../common/fluid_bits.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import 'chat_card.dart';

/// 审批卡:外壳与标题行使用 [ChatCard] 的「警示」语气,标题清晰询问授权,
/// 拒绝用描边键、允许用填充主色键,其它备选权限平铺为等宽安全按钮。
class ApprovalCard extends StatefulWidget {
  const ApprovalCard({
    super.key,
    required this.permission,
  });

  final PendingPermission permission;

  @override
  State<ApprovalCard> createState() => _ApprovalCardState();
}

class _ApprovalCardState extends State<ApprovalCard> {
  String? _busyOptionId;

  Future<void> _respond(String optionId) async {
    if (_busyOptionId != null) return;
    Feel.tap();
    setState(() => _busyOptionId = optionId);
    AgyScope.read(context).respondPermission(widget.permission.rpcId, optionId);
  }

  ({String optionId, String name, String kind}) _parseOpt(dynamic raw, int idx) {
    if (raw is Map) {
      return (
        optionId: (raw['option_id'] ?? raw['optionId'] ?? 'opt_$idx').toString(),
        name: (raw['name'] ?? raw['label'] ?? '允许').toString(),
        kind: (raw['kind'] ?? 'allow_once').toString(),
      );
    }
    try {
      final opt = raw as dynamic;
      return (
        optionId: (opt.optionId ?? 'opt_$idx').toString(),
        name: (opt.name ?? '允许').toString(),
        kind: (opt.kind ?? 'allow_once').toString(),
      );
    } catch (_) {
      return (optionId: 'opt_$idx', name: raw.toString(), kind: 'allow_once');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    const button = Size(0, 44);

    final parsedOpts = <({String optionId, String name, String kind})>[
      for (var i = 0; i < widget.permission.options.length; i++)
        _parseOpt(widget.permission.options[i], i),
    ];

    final rejects = parsedOpts.where((o) => o.kind.contains('reject')).toList();
    final allows = parsedOpts.where((o) => !o.kind.contains('reject')).toList();
    final primaryReject = rejects.isNotEmpty ? rejects.first : null;
    final primaryAllow = allows.isNotEmpty
        ? allows.firstWhere((o) => o.kind == 'allow_once', orElse: () => allows.first)
        : null;
    final extraOptions = parsedOpts
        .where((o) => o.optionId != primaryReject?.optionId && o.optionId != primaryAllow?.optionId)
        .toList();

    return ChatCard(
      icon: AppIcons.approval,
      title: l10n.commonWaitingApproval,
      tone: ChatCardTone.attention,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(ChatCard.inset, 0, ChatCard.inset, ChatCard.inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CommandWell(text: widget.permission.title),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busyOptionId == null
                          ? () => _respond(primaryReject?.optionId ?? 'reject_once')
                          : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: button,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: BorderSide(color: colors.outline.withValues(alpha: 0.5)),
                      ),
                      child: _BusySwap(
                        busy: _busyOptionId == (primaryReject?.optionId ?? 'reject_once'),
                        child: Text(primaryReject?.name ?? l10n.chatDecline),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busyOptionId == null
                          ? () => _respond(primaryAllow?.optionId ?? 'allow_once')
                          : null,
                      style: FilledButton.styleFrom(
                        minimumSize: button,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: _BusySwap(
                        busy: _busyOptionId == (primaryAllow?.optionId ?? 'allow_once'),
                        color: colors.onPrimary,
                        child: Text(primaryAllow?.name ?? l10n.chatAllowOnce),
                      ),
                    ),
                  ),
                ],
              ),
              for (final opt in extraOptions)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Center(
                    child: TextButton(
                      onPressed: _busyOptionId == null ? () => _respond(opt.optionId) : null,
                      style: TextButton.styleFrom(
                        foregroundColor: dsh.textTertiary,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        textStyle: theme.textTheme.labelMedium?.copyWith(fontSize: 13),
                      ),
                      child: Text(opt.name),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CommandWell extends StatelessWidget {
  const _CommandWell({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    final guardedWallpaper = DshSurfaces.maybeOf(context)?.wallpaperGuarded ?? false;
    final style = AppType.monoSmall(color: colors.onSurface);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: guardedWallpaper ? colors.onSurface.withValues(alpha: dark ? 0.08 : 0.05) : dsh.codeWellBg,
        shape: Squircle.border(
          AppShape.sm,
          side: BorderSide(
            color: guardedWallpaper ? colors.onSurface.withValues(alpha: dark ? 0.12 : 0.10) : dsh.codeWellBorder,
            width: 0.5,
          ),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 148),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: SizedBox(
            width: double.infinity,
            child: SelectableText(text, style: style),
          ),
        ),
      ),
    );
  }
}

class _BusySwap extends StatelessWidget {
  const _BusySwap({required this.busy, required this.child, this.color});

  final bool busy;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.quick),
      child: busy
          ? AppMotion.fluid(context)
              ? QuietArc(key: const ValueKey('busy'), size: 16, color: color ?? Theme.of(context).colorScheme.primary)
              : SizedBox.square(
                  key: const ValueKey('busy'),
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: color),
                )
          : KeyedSubtree(key: const ValueKey('idle'), child: child),
    );
  }
}
