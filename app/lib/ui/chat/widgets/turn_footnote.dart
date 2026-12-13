// Quiet per-turn footnote adapted from DSH Go `turn_footnote.dart`
// to display Antigravity duration, cache hit rate %, output speed tok/s, and tokens.

import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../models/chat_models.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';

/// Compact token count formatter (`12.4k`, `1.2M`, `840`).
String formatTokens(int tokens) {
  if (tokens >= 1000000) {
    return '${(tokens / 1000000).toStringAsFixed(1)}M';
  }
  if (tokens >= 1000) {
    return '${(tokens / 1000).toStringAsFixed(tokens >= 100000 ? 0 : 1)}k';
  }
  return '$tokens';
}

/// 一轮结束后的**回合脚注**:`12.4 秒 · 缓存命中 86.2% · 74.5 tok/s · 3.2k tokens ›`。
///
/// 放不下时依次省掉较次要的指标；时长/核心指标优先保留。点开用量与遥测详情面板。
class TurnFootnote extends StatelessWidget {
  const TurnFootnote({
    super.key,
    required this.message,
    this.onTap,
  });

  final ChatMessage message;
  final VoidCallback? onTap;

  /// 从全到简的几种写法(第一种放得下就用它)。
  static List<String> variants(ChatMessage msg) {
    final dur = msg.turnDuration;
    final String? time = dur == null
        ? (msg.isStreaming ? appL10n.commonInProgress : null)
        : (dur.inMilliseconds < 1000
            ? '${dur.inMilliseconds}ms'
            : '${(dur.inMilliseconds / 1000.0).toStringAsFixed(1)}s');
    final steps = msg.toolCalls.isNotEmpty ? '${msg.toolCalls.length} 步' : null;
    final cache = msg.cacheHitRate != null
        ? '缓存命中 ${(msg.cacheHitRate! * 100).clamp(0.0, 100.0).toStringAsFixed(1)}%'
        : null;
    final speed = msg.outputTokPerSec != null && msg.outputTokPerSec! > 0
        ? '${msg.outputTokPerSec!.toStringAsFixed(1)} tok/s'
        : null;
    final tokens = msg.outputTokens != null && msg.outputTokens! > 0
        ? '${formatTokens(msg.outputTokens!)} tok'
        : null;

    String join(List<String?> parts) => parts.whereType<String>().join(' · ');

    final list = <String>[
      join([time, steps, cache, speed, tokens]),
      join([time, cache, speed, tokens]),
      join([time, cache, speed]),
      join([cache, speed]),
      join([time, speed ?? cache]),
      if (time != null) time else if (speed != null) speed else if (cache != null) cache,
    ].where((s) => s.isNotEmpty).toList();

    return list.isEmpty ? <String>[formatRelativeTime(msg.timestamp.toIso8601String())] : list;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final style = AppType.tabular(
      theme.textTheme.labelSmall!.copyWith(
        fontSize: 12,
        color: dsh.textTertiary,
        height: 1.3,
      ),
    );
    final options = variants(message);
    return Semantics(
      button: onTap != null,
      label: options.first,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        customBorder: Squircle.border(AppShape.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final room = constraints.maxWidth - 16;
                final text = options.firstWhere(
                  (o) => _width(context, o, style) <= room,
                  orElse: () => options.last,
                );
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        text,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: style,
                      ),
                    ),
                    Icon(AppIcons.disclosure, size: 16, color: dsh.textTertiary),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  static double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
