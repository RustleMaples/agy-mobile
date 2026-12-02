import 'package:flutter/material.dart';
import '../core_client.dart';
import '../theme/prism_theme.dart';

class _ElementSpec {
  final String symbol;
  final String family;
  final Color color;
  const _ElementSpec(this.symbol, this.family, this.color);
}

_ElementSpec _classifyModel(ModelInfo m, PrismPalette p) {
  final s = '${m.id} ${m.name}'.toLowerCase();
  if (s.contains('neon')) return const _ElementSpec('Ne', 'Gemini 4', Color(0xFF38BDF8));
  if (s.contains('carbon')) return const _ElementSpec('C', 'Gemini 4', Color(0xFF60A5FA));
  if (s.contains('argon')) return const _ElementSpec('Ar', 'Gemini 4', Color(0xFF818CF8));
  if (s.contains('hydrogen')) return const _ElementSpec('H', 'Gemini 4', Color(0xFF2DD4BF));
  if (s.contains('orchestrator')) return const _ElementSpec('Or', 'Agent', Color(0xFFA78BFA));
  if (s.contains('flash')) return const _ElementSpec('Fl', 'Fast', Color(0xFFFBBF24));
  if (s.contains('claude') || s.contains('sonnet') || s.contains('opus')) {
    return const _ElementSpec('Cl', 'Claude', Color(0xFFFB923C));
  }
  if (s.contains('gpt')) return const _ElementSpec('Gp', 'GPT-OSS', Color(0xFF34D399));
  if (s.contains('gemini') || s.contains('pro')) {
    return _ElementSpec('Gm', 'Gemini', p.accent);
  }
  final words = m.name.trim().split(RegExp(r'\s+'));
  final sym = words.isNotEmpty && words.first.isNotEmpty
      ? words.first.substring(0, words.first.length >= 2 ? 2 : 1)
      : 'Md';
  return _ElementSpec(sym, 'Model', p.accentSecondary);
}

Future<void> showPeriodicModelPicker({
  required BuildContext context,
  required SessionMeta meta,
  required ValueChanged<String> onSelectModel,
  required ValueChanged<String> onSelectMode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PeriodicModelSheet(
      meta: meta,
      onSelectModel: onSelectModel,
      onSelectMode: onSelectMode,
    ),
  );
}

class _PeriodicModelSheet extends StatelessWidget {
  final SessionMeta meta;
  final ValueChanged<String> onSelectModel;
  final ValueChanged<String> onSelectMode;

  const _PeriodicModelSheet({
    required this.meta,
    required this.onSelectModel,
    required this.onSelectMode,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 900 ? 4 : (width >= 600 ? 3 : 2);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.82,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: p.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: Row(
                children: [
                  Icon(Icons.grid_view_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Text(
                    'Periodic Model Matrix',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (meta.tierName.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: p.accent.withAlpha(28),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.accent.withAlpha(80)),
                      ),
                      child: Text(
                        meta.tierName,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (meta.modes.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'REASONING / MODE',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: meta.modes.map((mode) {
                          final selected = mode.id == meta.currentMode;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(mode.name),
                              selected: selected,
                              onSelected: (_) {
                                Navigator.pop(context);
                                onSelectMode(mode.id);
                              },
                              selectedColor: p.accent.withAlpha(42),
                              backgroundColor: p.surfaceElevated,
                              side: BorderSide(
                                color: selected ? p.accent : p.border,
                              ),
                              labelStyle: TextStyle(
                                color: selected ? p.accent : p.textPrimary,
                                fontSize: 12,
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Flexible(
              child: meta.models.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'Start an ACP session first to load available models.',
                          style: TextStyle(color: p.textSecondary, fontSize: 13),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      shrinkWrap: true,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.55,
                      ),
                      itemCount: meta.models.length,
                      itemBuilder: (ctx, idx) {
                        final m = meta.models[idx];
                        final spec = _classifyModel(m, p);
                        final isSelected = m.id == meta.currentModel;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            Navigator.pop(context);
                            onSelectModel(m.id);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? spec.color.withAlpha(32)
                                  : p.surfaceElevated,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected ? spec.color : p.border,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: spec.color.withAlpha(36),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        spec.symbol,
                                        style: TextStyle(
                                          color: spec.color,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        spec.family,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: p.textSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 16,
                                        color: spec.color,
                                      ),
                                  ],
                                ),
                                const Spacer(),
                                Text(
                                  m.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
