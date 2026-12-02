import 'package:flutter/material.dart';
import '../core_client.dart';
import '../theme/prism_theme.dart';

class ContextVialButton extends StatelessWidget {
  final int? usedTokens;
  final int? maxTokens;
  final VoidCallback onTap;

  const ContextVialButton({
    super.key,
    required this.usedTokens,
    required this.maxTokens,
    required this.onTap,
  });

  double get _ratio {
    if (usedTokens == null || maxTokens == null || maxTokens! <= 0) return 0.0;
    return (usedTokens! / maxTokens!).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final r = _ratio;
    final fillColor = r >= 0.85
        ? p.danger
        : (r >= 0.60 ? p.warning : p.success);
    final pctText = (usedTokens != null && maxTokens != null && maxTokens! > 0)
        ? '${(r * 100).round()}%'
        : '--';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: p.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 18,
              decoration: BoxDecoration(
                color: p.bg,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: p.border),
              ),
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: r <= 0 ? 0.08 : r,
                child: Container(
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              pctText,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showContextQuotaPopover({
  required BuildContext context,
  required int? usedTokens,
  required int? maxTokens,
  required String tierName,
  required List<QuotaItem> quotaItems,
  required bool quotaLoading,
  required VoidCallback onRefreshQuota,
  required VoidCallback onCompact,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final p = PrismPalette.of(ctx);
      final ratio = (usedTokens != null && maxTokens != null && maxTokens! > 0)
          ? (usedTokens / maxTokens).clamp(0.0, 1.0)
          : 0.0;
      final fillColor = ratio >= 0.85
          ? p.danger
          : (ratio >= 0.60 ? p.warning : p.success);

      return Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.78,
        ),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border(top: BorderSide(color: p.border)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Icon(Icons.science_outlined, size: 18, color: p.accent),
                    const SizedBox(width: 8),
                    Text(
                      'Context & Quota Vial',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (tierName.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: p.accent.withAlpha(26),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tierName,
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Context Window',
                            style: TextStyle(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            (usedTokens != null && maxTokens != null)
                                ? '${_fmtTokens(usedTokens)} / ${_fmtTokens(maxTokens)}'
                                : 'No usage reported yet',
                            style: TextStyle(color: p.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          backgroundColor: p.bg,
                          valueColor: AlwaysStoppedAnimation<Color>(fillColor),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            onCompact();
                          },
                          icon: const Icon(Icons.compress_rounded, size: 16),
                          label: const Text('Run /compact'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.accent,
                            side: BorderSide(color: p.border),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      'ACCOUNT QUOTA',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: quotaLoading
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              onRefreshQuota();
                            },
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: Text(quotaLoading ? 'Loading...' : 'Refresh'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                if (quotaItems.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      'Tap Refresh to query live 5-hour & weekly quota via `agy -p /usage`.',
                      style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                    ),
                  )
                else
                  ...quotaItems.map((q) {
                    final pct = (q.percent ?? 0.0).clamp(0.0, 1.0);
                    final barColor = pct <= 0.15
                        ? p.danger
                        : (pct <= 0.35 ? p.warning : p.accent);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${q.group} · ${q.limitName}',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                q.remaining,
                                style: TextStyle(
                                  color: barColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: pct,
                              minHeight: 6,
                              backgroundColor: p.bg,
                              valueColor: AlwaysStoppedAnimation<Color>(barColor),
                            ),
                          ),
                          if (q.resetAt.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Resets: ${q.resetAt}',
                              style: TextStyle(color: p.textSecondary, fontSize: 11),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      );
    },
  );
}

String _fmtTokens(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
