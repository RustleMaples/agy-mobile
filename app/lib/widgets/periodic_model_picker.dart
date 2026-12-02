import 'package:flutter/material.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';

class PeriodicElementSpec {
  final String atomicNumber;
  final String symbol;
  final String family;
  final Color color;

  const PeriodicElementSpec({
    required this.atomicNumber,
    required this.symbol,
    required this.family,
    required this.color,
  });
}

PeriodicElementSpec classifyModelElement(
  String id,
  String name,
  PrismPalette p,
) {
  final s = '$id $name'.toLowerCase();
  if (s.contains('hydrogen')) {
    return const PeriodicElementSpec(
      atomicNumber: '1',
      symbol: 'H',
      family: 'Hydrogen',
      color: Color(0xFF38BDF8),
    );
  }
  if (s.contains('carbon')) {
    return const PeriodicElementSpec(
      atomicNumber: '6',
      symbol: 'C',
      family: 'Carbon',
      color: Color(0xFF4F8BFF),
    );
  }
  if (s.contains('neon')) {
    return const PeriodicElementSpec(
      atomicNumber: '10',
      symbol: 'Ne',
      family: 'Neon',
      color: Color(0xFFF0784C),
    );
  }
  if (s.contains('argon')) {
    return const PeriodicElementSpec(
      atomicNumber: '18',
      symbol: 'Ar',
      family: 'Argon',
      color: Color(0xFF9370F8),
    );
  }
  if (s.contains('orchestrator')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Or',
      symbol: 'Or',
      family: '双阶段规划',
      color: Color(0xFFA78BFA),
    );
  }
  if (s.contains('flash')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Fl',
      symbol: 'Fl',
      family: '极速模型',
      color: Color(0xFFF2B84B),
    );
  }
  if (s.contains('claude') || s.contains('sonnet') || s.contains('opus')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Cl',
      symbol: 'Cl',
      family: 'Claude',
      color: Color(0xFFE08A5B),
    );
  }
  if (s.contains('gpt')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Gp',
      symbol: 'Gp',
      family: 'GPT-OSS',
      color: Color(0xFF34D399),
    );
  }
  if (s.contains('gemini') || s.contains('pro')) {
    return PeriodicElementSpec(
      atomicNumber: 'Gm',
      symbol: 'Gm',
      family: 'Gemini',
      color: p.accent,
    );
  }
  final words = name.trim().split(RegExp(r'\s+'));
  final sym = words.isNotEmpty && words.first.isNotEmpty
      ? words.first.substring(0, words.first.length >= 2 ? 2 : 1)
      : 'Md';
  return PeriodicElementSpec(
    atomicNumber: 'M',
    symbol: sym,
    family: '模型',
    color: p.accentSecondary,
  );
}

/// Obsidian Prism miniature Periodic Keycap (`10 Ne`) used inside the composer pill.
class MiniPeriodicKeycap extends StatelessWidget {
  final String modelId;
  final String modelName;

  const MiniPeriodicKeycap({
    super.key,
    required this.modelId,
    required this.modelName,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final spec = classifyModelElement(modelId, modelName, p);
    return Container(
      height: 19,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: spec.color.withAlpha(32),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: spec.color.withAlpha(110), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            spec.atomicNumber,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 8.5,
              fontWeight: FontWeight.w600,
              color: spec.color.withAlpha(210),
              height: 1,
            ),
          ),
          const SizedBox(width: 2.5),
          Text(
            spec.symbol,
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: spec.color,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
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

class _PeriodicModelSheet extends StatefulWidget {
  final SessionMeta meta;
  final ValueChanged<String> onSelectModel;
  final ValueChanged<String> onSelectMode;

  const _PeriodicModelSheet({
    required this.meta,
    required this.onSelectModel,
    required this.onSelectMode,
  });

  @override
  State<_PeriodicModelSheet> createState() => _PeriodicModelSheetState();
}

class _PeriodicModelSheetState extends State<_PeriodicModelSheet> {
  late final List<ModelFamily> _families;
  late ModelFamily _focusedFamily;
  late int _effortIndex;

  @override
  void initState() {
    super.initState();
    _families = groupModels(widget.meta.models);
    if (_families.isEmpty) {
      _focusedFamily = const ModelFamily(
        baseId: '',
        displayName: '',
        variants: [],
      );
      _effortIndex = 0;
      return;
    }
    final activeId = widget.meta.currentModel;
    _focusedFamily = _families.firstWhere(
      (f) => f.variants.any((v) => v.$2 == activeId),
      orElse: () => _families.first,
    );
    final idx = _focusedFamily.variants.indexWhere((v) => v.$2 == activeId);
    _effortIndex = idx >= 0 ? idx : 0;
  }

  String _modeLabel(ModeInfo mode) {
    final lower = mode.id.toLowerCase();
    if (lower.contains('auto')) return '自动执行 (auto)';
    if (lower.contains('plan')) return '规划模式 (plan)';
    if (lower.contains('accept')) return '仅确认编辑 (accept-edits)';
    if (lower == 'default') return '默认确认 (default)';
    return mode.name;
  }

  void _selectFamily(ModelFamily fam, {bool closeIfSame = false}) {
    if (fam.variants.length == 1) {
      Navigator.pop(context);
      widget.onSelectModel(fam.variants.first.$2);
      return;
    }
    if (closeIfSame && _focusedFamily.baseId == fam.baseId) {
      final chosenId = fam.variants[_effortIndex].$2;
      Navigator.pop(context);
      widget.onSelectModel(chosenId);
      return;
    }
    final prevEffortKey = _focusedFamily.variants.isNotEmpty
        ? _focusedFamily.variants[_effortIndex].$1
        : 'medium';
    int nextIdx = fam.variants.indexWhere((v) => v.$1 == prevEffortKey);
    if (nextIdx < 0) {
      nextIdx = fam.variants.indexWhere((v) => v.$1 == 'medium');
    }
    if (nextIdx < 0) nextIdx = 0;
    setState(() {
      _focusedFamily = fam;
      _effortIndex = nextIdx;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 900 ? 4 : (width >= 560 ? 3 : 2);
    final useFlex =
        Theme.of(context).textTheme.titleMedium?.fontFamily == 'GoogleSansFlex';

    final hasFocusedVariants = _focusedFamily.variants.isNotEmpty;
    final focusedVariant = hasFocusedVariants
        ? _focusedFamily.variants[_effortIndex]
        : null;
    final focusedSpec = classifyModelElement(
      _focusedFamily.baseId,
      _focusedFamily.displayName,
      p,
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.86,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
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
              padding: const EdgeInsets.fromLTRB(18, 2, 14, 10),
              child: Row(
                children: [
                  Icon(Icons.grid_view_rounded, size: 17, color: p.accent),
                  const SizedBox(width: 8),
                  Text(
                    '周期表模型矩阵',
                    style: flexStyle(
                      useFlex: useFlex,
                      fontSize: 15.5,
                      wght: 620,
                      rond: 70,
                      color: p.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  if (widget.meta.tierName.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: p.accent.withAlpha(24),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.accent.withAlpha(75)),
                      ),
                      child: Text(
                        widget.meta.tierName,
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, size: 18, color: p.textMuted),
                    onPressed: () => Navigator.pop(context),
                    visualDensity: VisualDensity.compact,
                    tooltip: '关闭',
                  ),
                ],
              ),
            ),
            if (_families.isNotEmpty && focusedVariant != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: focusedSpec.color.withAlpha(90)),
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
                            color: focusedSpec.color.withAlpha(32),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            '${focusedSpec.atomicNumber} ${focusedSpec.symbol}',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: focusedSpec.color,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _focusedFamily.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.pop(context);
                            widget.onSelectModel(focusedVariant.$2);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: focusedSpec.color,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            '应用模型',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_focusedFamily.variants.length > 1) ...[
                      const SizedBox(height: 9),
                      Container(
                        padding: const EdgeInsets.only(bottom: 2),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: p.borderEtched),
                          ),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: List.generate(
                              _focusedFamily.variants.length,
                              (idx) {
                                final v = _focusedFamily.variants[idx];
                                final isSelected = idx == _effortIndex;
                                final isLiveCurrent =
                                    v.$2 == widget.meta.currentModel;
                                final effLabel =
                                    kEffortFullLabels[v.$1] ?? v.$1;
                                return InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () {
                                    setState(() => _effortIndex = idx);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      10,
                                      5,
                                      10,
                                      6,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: isSelected
                                              ? focusedSpec.color
                                              : Colors.transparent,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          effLabel,
                                          style: TextStyle(
                                            color: isSelected
                                                ? p.textPrimary
                                                : p.textSecondary,
                                            fontSize: 11.5,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                        if (isLiveCurrent) ...[
                                          const SizedBox(width: 4),
                                          Container(
                                            width: 5,
                                            height: 5,
                                            decoration: BoxDecoration(
                                              color: focusedSpec.color,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            Flexible(
              child: _families.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          '请先启动 ACP 会话以加载可用模型列表。',
                          style: TextStyle(color: p.textSecondary, fontSize: 13),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                      shrinkWrap: true,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.58,
                      ),
                      itemCount: _families.length,
                      itemBuilder: (ctx, idx) {
                        final fam = _families[idx];
                        final spec = classifyModelElement(
                          fam.baseId,
                          fam.displayName,
                          p,
                        );
                        final isFocused = fam.baseId == _focusedFamily.baseId;
                        final isActiveModel = fam.variants.any(
                          (v) => v.$2 == widget.meta.currentModel,
                        );
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => _selectFamily(fam, closeIfSame: true),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.fromLTRB(10, 9, 10, 7),
                            decoration: BoxDecoration(
                              color: isFocused
                                  ? spec.color.withAlpha(30)
                                  : p.surfaceElevated,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isFocused
                                    ? spec.color
                                    : (isActiveModel
                                        ? spec.color.withAlpha(110)
                                        : p.borderEtched),
                                width: isFocused ? 1.4 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      spec.atomicNumber,
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        color: spec.color.withAlpha(200),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      spec.symbol,
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        color: spec.color,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (isActiveModel)
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 14,
                                        color: spec.color,
                                      )
                                    else if (fam.variants.length > 1)
                                      Text(
                                        '${fam.variants.length} 档',
                                        style: TextStyle(
                                          color: p.textMuted,
                                          fontSize: 10,
                                        ),
                                      ),
                                  ],
                                ),
                                const Spacer(),
                                Text(
                                  fam.displayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12,
                                    fontWeight: isFocused || isActiveModel
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    height: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Center(
                                  child: Container(
                                    width: isFocused ? 36 : 24,
                                    height: 2,
                                    decoration: BoxDecoration(
                                      color: spec.color.withAlpha(
                                        isFocused ? 230 : 165,
                                      ),
                                      borderRadius: BorderRadius.circular(1),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (widget.meta.modes.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.only(top: 10),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: p.borderEtched)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '执行权限与工作模式',
                      style: TextStyle(
                        color: p.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 7),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: widget.meta.modes.map((mode) {
                          final selected = mode.id == widget.meta.currentMode;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(_modeLabel(mode)),
                              selected: selected,
                              onSelected: (_) {
                                Navigator.pop(context);
                                widget.onSelectMode(mode.id);
                              },
                              selectedColor: p.accent.withAlpha(36),
                              backgroundColor: p.surfaceElevated,
                              side: BorderSide(
                                color: selected ? p.accent : p.borderEtched,
                              ),
                              labelStyle: TextStyle(
                                color: selected ? p.accent : p.textPrimary,
                                fontSize: 11.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
