import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

Future<void> showGoogleModelPicker({
  required BuildContext context,
  required SessionMeta meta,
  required ValueChanged<String> onSelectModel,
  required ValueChanged<String> onSelectMode,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: PrismMotion.sheetStyle(context),
    builder: (ctx) => _GoogleModelPickerSheet(
      meta: meta,
      onSelectModel: (id) {
        Navigator.pop(ctx);
        onSelectModel(id);
      },
      onSelectMode: (id) {
        Navigator.pop(ctx);
        onSelectMode(id);
      },
    ),
  );
}

class _GoogleModelPickerSheet extends StatefulWidget {
  final SessionMeta meta;
  final ValueChanged<String> onSelectModel;
  final ValueChanged<String> onSelectMode;

  const _GoogleModelPickerSheet({
    required this.meta,
    required this.onSelectModel,
    required this.onSelectMode,
  });

  @override
  State<_GoogleModelPickerSheet> createState() =>
      _GoogleModelPickerSheetState();
}

class _GoogleModelPickerSheetState extends State<_GoogleModelPickerSheet> {
  String _query = '';

  String _groupFor(ModelInfo m) {
    final s = '${m.id} ${m.name}'.toLowerCase();
    if (s.contains('orchestrator')) return 'Orchestrator';
    if (s.contains('gemini') ||
        s.contains('hydrogen') ||
        s.contains('neon') ||
        s.contains('argon') ||
        s.contains('carbon') ||
        s.contains('flash') ||
        s.contains('pro')) {
      return 'Gemini';
    }
    if (s.contains('claude') ||
        s.contains('opus') ||
        s.contains('sonnet') ||
        s.contains('haiku')) {
      return 'Claude';
    }
    return 'Other';
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final isDark = p.brightness == Brightness.dark;
    final q = _query.trim().toLowerCase();

    final filtered = widget.meta.models.where((m) {
      if (q.isEmpty) return true;
      return m.name.toLowerCase().contains(q) || m.id.toLowerCase().contains(q);
    }).toList();

    final Map<String, List<ModelInfo>> grouped = {};
    for (final g in const ['Orchestrator', 'Gemini', 'Claude', 'Other']) {
      final list = filtered.where((m) => _groupFor(m) == g).toList();
      if (list.isNotEmpty) grouped[g] = list;
    }

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: MediaQuery.of(context).size.height * 0.84,
        ),
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          decoration: BoxDecoration(
            color: isDark ? p.surface : p.bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 96 : 24),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: p.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Select Model',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.close_rounded,
                            size: 19, color: p.textMuted),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                if (widget.meta.models.length > 5)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: SizedBox(
                      height: 38,
                      child: TextField(
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(color: p.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: 'Search models…',
                          prefixIcon: Icon(Icons.search_rounded,
                              size: 17, color: p.textMuted),
                          isDense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 8),
                          filled: true,
                          fillColor: p.surfaceElevated,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide(color: p.accent, width: 1.2),
                          ),
                        ),
                      ),
                    ),
                  ),
                Flexible(
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(
                            widget.meta.models.isEmpty
                                ? '启动 ACP 后将自动加载可用模型'
                                : '没有匹配的模型',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: p.textMuted, fontSize: 13),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                          children: [
                            for (final entry in grouped.entries) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    10, 8, 10, 4),
                                child: Text(
                                  entry.key,
                                  style: TextStyle(
                                    color: p.textMuted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              for (final m in entry.value) ...[
                                _ModelRowTile(
                                  model: m,
                                  selected: m.id == widget.meta.currentModel,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    widget.onSelectModel(m.id);
                                  },
                                ),
                              ],
                            ],
                          ],
                        ),
                ),
                if (widget.meta.modes.isNotEmpty) ...[
                  Divider(height: 1, color: p.borderEtched),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Execution Mode',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.meta.modes.map((md) {
                            final active = md.id == widget.meta.currentMode;
                            return ChoiceChip(
                              label: Text(md.name,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: active ? p.accent : p.textPrimary,
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  )),
                              selected: active,
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                widget.onSelectMode(md.id);
                              },
                              selectedColor: p.selectionWash,
                              backgroundColor: p.surfaceElevated,
                              side: BorderSide(
                                color: active ? p.accent : p.borderEtched,
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModelRowTile extends StatelessWidget {
  final ModelInfo model;
  final bool selected;
  final VoidCallback onTap;

  const _ModelRowTile({
    required this.model,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? p.selectionWash : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    model.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  if (model.id != model.name) ...[
                    const SizedBox(height: 2),
                    Text(
                      model.id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        color: p.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 8),
              Icon(Icons.check_rounded, size: 18, color: p.accent),
            ],
          ],
        ),
      ),
    );
  }
}
