import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core_client.dart';
import '../models/chat_models.dart';
import '../theme/prism_theme.dart';
import 'm3e_widgets.dart';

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
  // Check Orchestrator BEFORE element names (Neon/Carbon/Argon) so Orchestrator
  // doesn't steal element keycap 10 Ne / 6 C / 18 Ar.
  if (s.contains('orchestrator')) {
    return const PeriodicElementSpec(
      atomicNumber: '0',
      symbol: 'Or',
      family: '双核编排',
      color: Color(0xFF8B5CF6),
    );
  }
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
  if (s.contains('flash')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Fl',
      symbol: 'Fl',
      family: '极速模型',
      color: Color(0xFFF2B84B),
    );
  }
  if (s.contains('opus')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Op',
      symbol: 'Op',
      family: 'Claude Opus',
      color: Color(0xFFD97757),
    );
  }
  if (s.contains('sonnet')) {
    return const PeriodicElementSpec(
      atomicNumber: 'Sn',
      symbol: 'Sn',
      family: 'Claude Sonnet',
      color: Color(0xFF10B981),
    );
  }
  if (s.contains('claude') || s.contains('haiku')) {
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
        color: spec.color.withAlpha(30),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: spec.color.withAlpha(115), width: 1),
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

class _PeriodicSlot {
  final int z;
  final String numLabel;
  final String symbol;
  final String enName;
  final String zhName;
  final int row; // 1..7
  final int col; // 1..18

  const _PeriodicSlot(
    this.z,
    this.symbol,
    this.enName,
    this.zhName,
    this.row,
    this.col, [
    String? label,
  ]) : numLabel = label ?? '$z';
}

/// Exact 90-slot 18x7 main periodic table layout from `vendor/periodic-picker/model-catalog.js`.
const List<_PeriodicSlot> _kPeriodicSlots90 = [
  _PeriodicSlot(1, 'H', 'Hydrogen', '氢', 1, 1),
  _PeriodicSlot(2, 'He', 'Helium', '氦', 1, 18),
  _PeriodicSlot(3, 'Li', 'Lithium', '锂', 2, 1),
  _PeriodicSlot(4, 'Be', 'Beryllium', '铍', 2, 2),
  _PeriodicSlot(5, 'B', 'Boron', '硼', 2, 13),
  _PeriodicSlot(6, 'C', 'Carbon', '碳', 2, 14),
  _PeriodicSlot(7, 'N', 'Nitrogen', '氮', 2, 15),
  _PeriodicSlot(8, 'O', 'Oxygen', '氧', 2, 16),
  _PeriodicSlot(9, 'F', 'Fluorine', '氟', 2, 17),
  _PeriodicSlot(10, 'Ne', 'Neon', '氖', 2, 18),
  _PeriodicSlot(11, 'Na', 'Sodium', '钠', 3, 1),
  _PeriodicSlot(12, 'Mg', 'Magnesium', '镁', 3, 2),
  _PeriodicSlot(13, 'Al', 'Aluminium', '铝', 3, 13),
  _PeriodicSlot(14, 'Si', 'Silicon', '硅', 3, 14),
  _PeriodicSlot(15, 'P', 'Phosphorus', '磷', 3, 15),
  _PeriodicSlot(16, 'S', 'Sulfur', '硫', 3, 16),
  _PeriodicSlot(17, 'Cl', 'Chlorine', '氯', 3, 17),
  _PeriodicSlot(18, 'Ar', 'Argon', '氩', 3, 18),
  _PeriodicSlot(19, 'K', 'Potassium', '钾', 4, 1),
  _PeriodicSlot(20, 'Ca', 'Calcium', '钙', 4, 2),
  _PeriodicSlot(21, 'Sc', 'Scandium', '钪', 4, 3),
  _PeriodicSlot(22, 'Ti', 'Titanium', '钛', 4, 4),
  _PeriodicSlot(23, 'V', 'Vanadium', '钒', 4, 5),
  _PeriodicSlot(24, 'Cr', 'Chromium', '铬', 4, 6),
  _PeriodicSlot(25, 'Mn', 'Manganese', '锰', 4, 7),
  _PeriodicSlot(26, 'Fe', 'Iron', '铁', 4, 8),
  _PeriodicSlot(27, 'Co', 'Cobalt', '钴', 4, 9),
  _PeriodicSlot(28, 'Ni', 'Nickel', '镍', 4, 10),
  _PeriodicSlot(29, 'Cu', 'Copper', '铜', 4, 11),
  _PeriodicSlot(30, 'Zn', 'Zinc', '锌', 4, 12),
  _PeriodicSlot(31, 'Ga', 'Gallium', '镓', 4, 13),
  _PeriodicSlot(32, 'Ge', 'Germanium', '锗', 4, 14),
  _PeriodicSlot(33, 'As', 'Arsenic', '砷', 4, 15),
  _PeriodicSlot(34, 'Se', 'Selenium', '硒', 4, 16),
  _PeriodicSlot(35, 'Br', 'Bromine', '溴', 4, 17),
  _PeriodicSlot(36, 'Kr', 'Krypton', '氪', 4, 18),
  _PeriodicSlot(37, 'Rb', 'Rubidium', '铷', 5, 1),
  _PeriodicSlot(38, 'Sr', 'Strontium', '锶', 5, 2),
  _PeriodicSlot(39, 'Y', 'Yttrium', '钇', 5, 3),
  _PeriodicSlot(40, 'Zr', 'Zirconium', '锆', 5, 4),
  _PeriodicSlot(41, 'Nb', 'Niobium', '铌', 5, 5),
  _PeriodicSlot(42, 'Mo', 'Molybdenum', '钼', 5, 6),
  _PeriodicSlot(43, 'Tc', 'Technetium', '锝', 5, 7),
  _PeriodicSlot(44, 'Ru', 'Ruthenium', '钌', 5, 8),
  _PeriodicSlot(45, 'Rh', 'Rhodium', '铑', 5, 9),
  _PeriodicSlot(46, 'Pd', 'Palladium', '钯', 5, 10),
  _PeriodicSlot(47, 'Ag', 'Silver', '银', 5, 11),
  _PeriodicSlot(48, 'Cd', 'Cadmium', '镉', 5, 12),
  _PeriodicSlot(49, 'In', 'Indium', '铟', 5, 13),
  _PeriodicSlot(50, 'Sn', 'Tin', '锡', 5, 14),
  _PeriodicSlot(51, 'Sb', 'Antimony', '锑', 5, 15),
  _PeriodicSlot(52, 'Te', 'Tellurium', '碲', 5, 16),
  _PeriodicSlot(53, 'I', 'Iodine', '碘', 5, 17),
  _PeriodicSlot(54, 'Xe', 'Xenon', '氙', 5, 18),
  _PeriodicSlot(55, 'Cs', 'Caesium', '铯', 6, 1),
  _PeriodicSlot(56, 'Ba', 'Barium', '钡', 6, 2),
  _PeriodicSlot(57, 'La', 'Lanthanum', '镧', 6, 3, '57-71'),
  _PeriodicSlot(72, 'Hf', 'Hafnium', '铪', 6, 4),
  _PeriodicSlot(73, 'Ta', 'Tantalum', '钽', 6, 5),
  _PeriodicSlot(74, 'W', 'Tungsten', '钨', 6, 6),
  _PeriodicSlot(75, 'Re', 'Rhenium', '铼', 6, 7),
  _PeriodicSlot(76, 'Os', 'Osmium', '锇', 6, 8),
  _PeriodicSlot(77, 'Ir', 'Iridium', '铱', 6, 9),
  _PeriodicSlot(78, 'Pt', 'Platinum', '铂', 6, 10),
  _PeriodicSlot(79, 'Au', 'Gold', '金', 6, 11),
  _PeriodicSlot(80, 'Hg', 'Mercury', '汞', 6, 12),
  _PeriodicSlot(81, 'Tl', 'Thallium', '铊', 6, 13),
  _PeriodicSlot(82, 'Pb', 'Lead', '铅', 6, 14),
  _PeriodicSlot(83, 'Bi', 'Bismuth', '铋', 6, 15),
  _PeriodicSlot(84, 'Po', 'Polonium', '钋', 6, 16),
  _PeriodicSlot(85, 'At', 'Astatine', '砹', 6, 17),
  _PeriodicSlot(86, 'Rn', 'Radon', '氡', 6, 18),
  _PeriodicSlot(87, 'Fr', 'Francium', '钫', 7, 1),
  _PeriodicSlot(88, 'Ra', 'Radium', '镭', 7, 2),
  _PeriodicSlot(89, 'Ac', 'Actinium', '锕', 7, 3, '89-103'),
  _PeriodicSlot(104, 'Rf', 'Rutherfordium', '𬬻', 7, 4),
  _PeriodicSlot(105, 'Db', 'Dubnium', '𬭊', 7, 5),
  _PeriodicSlot(106, 'Sg', 'Seaborgium', '𬭳', 7, 6),
  _PeriodicSlot(107, 'Bh', 'Bohrium', '𬭛', 7, 7),
  _PeriodicSlot(108, 'Hs', 'Hassium', '𬭶', 7, 8),
  _PeriodicSlot(109, 'Mt', 'Meitnerium', '鿏', 7, 9),
  _PeriodicSlot(110, 'Ds', 'Darmstadtium', '𫟼', 7, 10),
  _PeriodicSlot(111, 'Rg', 'Roentgenium', '𬬭', 7, 11),
  _PeriodicSlot(112, 'Cn', 'Copernicium', '鎶', 7, 12),
  _PeriodicSlot(113, 'Nh', 'Nihonium', '鉨', 7, 13),
  _PeriodicSlot(114, 'Fl', 'Flerovium', '𫓧', 7, 14),
  _PeriodicSlot(115, 'Mc', 'Moscovium', '镆', 7, 15),
  _PeriodicSlot(116, 'Lv', 'Livermorium', '𫟷', 7, 16),
  _PeriodicSlot(117, 'Ts', 'Tennessine', '鿬', 7, 17),
  _PeriodicSlot(118, 'Og', 'Oganesson', '鿫', 7, 18),
];

const Map<int, String> _kElementCapabilities = {
  1: '轻量高速推理 · 高吞吐日常任务',
  6: '深度推理与复杂工程主力',
  10: '低延迟多模态与交互构建',
  18: '均衡推理与视觉校验',
};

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
    sheetAnimationStyle: PrismMotion.sheetStyle(context),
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
  final Map<int, ModelFamily> _elementByZ = {};
  final List<ModelFamily> _auxFamilies = [];

  ModelFamily? _focusedFamily;
  _PeriodicSlot? _inspectedBlindSlot;
  int _effortIndex = 0;
  bool _showPeriodicTable = true;

  @override
  void initState() {
    super.initState();
    _families = groupModels(widget.meta.models);
    final excludedRe = RegExp(
      r'\b(orchestrator|claude|anthropic|sonnet|opus|haiku|gpt|openai|codex|deepseek|llama|mistral|qwen|flash)\b',
      caseSensitive: false,
    );

    for (final fam in _families) {
      final hay = '${fam.baseId} ${fam.displayName}'.toLowerCase();
      int? matchedZ;
      if (!excludedRe.hasMatch(hay)) {
        for (final slot in _kPeriodicSlots90) {
          final elName = slot.enName.toLowerCase();
          if (elName.length >= 3 &&
              RegExp('\\b${RegExp.escape(elName)}\\b').hasMatch(hay)) {
            matchedZ = slot.z;
            break;
          }
        }
      }
      if (matchedZ != null && !_elementByZ.containsKey(matchedZ)) {
        _elementByZ[matchedZ] = fam;
      } else {
        _auxFamilies.add(fam);
      }
    }

    if (_families.isNotEmpty) {
      final activeId = widget.meta.currentModel;
      _focusedFamily = _families.firstWhere(
        (f) => f.variants.any((v) => v.$2 == activeId),
        orElse: () => _families.first,
      );
      final idx =
          _focusedFamily!.variants.indexWhere((v) => v.$2 == activeId);
      _effortIndex = idx >= 0 ? idx : 0;
    }
  }

  void _focusFamily(ModelFamily fam, {bool closeIfSame = false}) {
    if (fam.variants.length == 1) {
      Navigator.pop(context);
      widget.onSelectModel(fam.variants.first.$2);
      return;
    }
    if (closeIfSame && _focusedFamily?.baseId == fam.baseId && _inspectedBlindSlot == null) {
      final chosen = fam.variants[_effortIndex].$2;
      Navigator.pop(context);
      widget.onSelectModel(chosen);
      return;
    }
    final prevEffort = (_focusedFamily != null &&
            _focusedFamily!.variants.isNotEmpty &&
            _effortIndex < _focusedFamily!.variants.length)
        ? _focusedFamily!.variants[_effortIndex].$1
        : 'medium';
    int nextIdx = fam.variants.indexWhere((v) => v.$1 == prevEffort);
    if (nextIdx < 0) {
      nextIdx = fam.variants.indexWhere((v) => v.$1 == 'medium');
    }
    if (nextIdx < 0) nextIdx = 0;

    setState(() {
      _inspectedBlindSlot = null;
      _focusedFamily = fam;
      _effortIndex = nextIdx;
    });
  }

  String _familySubtitle(ModelFamily fam, PeriodicElementSpec spec) {
    final z = int.tryParse(spec.atomicNumber);
    if (z != null && _kElementCapabilities.containsKey(z)) {
      return _kElementCapabilities[z]!;
    }
    final s = '${fam.baseId} ${fam.displayName}'.toLowerCase();
    if (s.contains('orchestrator')) return '双核编排模式（规划核 + 执行核）';
    if (s.contains('opus')) return '深度代码审计、架构设计与写作';
    if (s.contains('sonnet') || s.contains('claude')) return '日常编码与快速迭代';
    if (s.contains('flash')) return '极速轻量响应 · 毫秒级返回';
    if (s.contains('gpt')) return '通用推理与开放任务';
    return '自适应推理 · 即点即用';
  }

  String _modeLabel(ModeInfo mode) {
    final lower = mode.id.toLowerCase();
    if (lower.contains('auto')) return '自动';
    if (lower.contains('plan')) return '规划';
    if (lower.contains('accept')) return '确认编辑';
    if (lower == 'default') return '默认';
    return mode.name;
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final media = MediaQuery.of(context);
    final useFlex =
        Theme.of(context).textTheme.titleMedium?.fontFamily == 'GoogleSansFlex';

    final focused = _focusedFamily;
    final focusedVariant = (focused != null &&
            focused.variants.isNotEmpty &&
            _effortIndex < focused.variants.length)
        ? focused.variants[_effortIndex]
        : null;
    final focusedSpec = focused != null
        ? classifyModelElement(focused.baseId, focused.displayName, p)
        : PeriodicElementSpec(
            atomicNumber: '--',
            symbol: '--',
            family: '未选择',
            color: p.accent,
          );

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 860,
          maxHeight: media.size.height * 0.90,
        ),
        child: Container(
          margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          decoration: islandDecoration(
            p,
            radius: 26,
            fill: p.surface,
            shadowScale: 1.25,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PrismTopFilament(
                    leftFraction: 0.12,
                    widthFraction: 0.48,
                    opacity: 0.78,
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_awesome_outlined,
                              size: 18,
                              color: p.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _showPeriodicTable
                                    ? '元素周期表模型选择器'
                                    : '模型与思考强度',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: flexStyle(
                                  useFlex: useFlex,
                                  fontSize: 16,
                                  wght: 620,
                                  rond: 70,
                                  color: p.textPrimary,
                                ),
                              ),
                            ),
                            if (widget.meta.tierName.isNotEmpty)
                              Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: p.accent.withAlpha(24),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: p.accent.withAlpha(70),
                                  ),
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
                              icon: Icon(
                                Icons.close_rounded,
                                size: 19,
                                color: p.textMuted,
                              ),
                              onPressed: () => Navigator.pop(context),
                              visualDensity: VisualDensity.compact,
                              tooltip: '关闭',
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: p.surfaceElevated,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: p.borderEtched),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _PickerViewPill(
                                  icon: Icons.grid_view_rounded,
                                  label: '元素周期表',
                                  active: _showPeriodicTable,
                                  onTap: () => setState(
                                    () => _showPeriodicTable = true,
                                  ),
                                ),
                                _PickerViewPill(
                                  icon: Icons.auto_awesome_outlined,
                                  label: '快捷卡片',
                                  active: !_showPeriodicTable,
                                  onTap: () => setState(
                                    () => _showPeriodicTable = false,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_families.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(28),
                      child: Center(
                        child: Text(
                          '请先启动 ACP 会话以获取可用模型矩阵。',
                          style: TextStyle(color: p.textSecondary, fontSize: 13),
                        ),
                      ),
                    )
                  else if (!_showPeriodicTable) ...[
                    _buildExpressiveCardsView(
                      p: p,
                      focused: focused,
                      focusedSpec: focusedSpec,
                    ),
                    if (focused != null) ...[
                      const SizedBox(height: 12),
                      _CosmicEffortCard(
                        p: p,
                        focused: focused,
                        spec: focusedSpec,
                        effortIndex: _effortIndex,
                        onEffortChanged: (idx) =>
                            setState(() => _effortIndex = idx),
                        onApply: () {
                          HapticFeedback.lightImpact();
                          final variants = focused.variants;
                          final idx = variants.isEmpty
                              ? 0
                              : _effortIndex.clamp(0, variants.length - 1);
                          Navigator.pop(context);
                          widget.onSelectModel(variants[idx].$2);
                        },
                      ),
                    ],
                  ] else ...[
                    // 18x7 Periodic Matrix Container (horizontally scrollable on narrow phones)
                    LayoutBuilder(
                      builder: (ctx, constraints) {
                        final tableW = constraints.maxWidth >= 600
                            ? constraints.maxWidth
                            : 612.0;
                        final tableWidget = _buildPeriodicGrid18x7(
                          p: p,
                          width: tableW,
                          focused: focused,
                          focusedSpec: focusedSpec,
                          focusedVariant: focusedVariant,
                        );
                        if (constraints.maxWidth >= 600) {
                          return tableWidget;
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: tableWidget,
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '左右滑动可查看完整 18 列元素周期表',
                                style: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 10),

                    // Cosmic Ionization Effort Track (obsidian-prism optics)
                    if (_inspectedBlindSlot == null && focused != null)
                      _CosmicEffortCard(
                        p: p,
                        focused: focused,
                        spec: focusedSpec,
                        effortIndex: _effortIndex,
                        onEffortChanged: (idx) =>
                            setState(() => _effortIndex = idx),
                        onApply: () {
                          HapticFeedback.lightImpact();
                          final variants = focused.variants;
                          final idx = variants.isEmpty
                              ? 0
                              : _effortIndex.clamp(0, variants.length - 1);
                          Navigator.pop(context);
                          widget.onSelectModel(variants[idx].$2);
                        },
                      ),

                    // Lanthanide-Style Docked Extension Rail (#0 ORCH / Claude 5.5 / Flash)
                    if (_auxFamilies.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.only(top: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: p.borderEtched),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 7),
                              child: Row(
                                children: [
                                  Text(
                                    '副族扩展模型 · 编排与 Claude 系列',
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _auxFamilies.map((fam) {
                                  final spec = classifyModelElement(
                                    fam.baseId,
                                    fam.displayName,
                                    p,
                                  );
                                  final isSel = _inspectedBlindSlot == null &&
                                      focused?.baseId == fam.baseId;
                                  final isLive = fam.variants.any(
                                    (v) => v.$2 == widget.meta.currentModel,
                                  );
                                  final isDark =
                                      p.brightness == Brightness.dark;

                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: SpringTap(
                                      haptic: true,
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () =>
                                          _focusFamily(fam, closeIfSame: true),
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 160),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 7,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSel
                                              ? spec.color.withAlpha(
                                                  isDark ? 45 : 28)
                                              : p.surfaceElevated,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isSel
                                                ? spec.color
                                                : (isLive
                                                    ? spec.color.withAlpha(140)
                                                    : p.borderEtched),
                                            width: isSel ? 1.4 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: spec.color.withAlpha(32),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color:
                                                      spec.color.withAlpha(120),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Text(
                                                '${spec.atomicNumber} ${spec.symbol}',
                                                style: TextStyle(
                                                  fontFamily: 'JetBrainsMono',
                                                  color: spec.color,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              fam.displayName,
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 12,
                                                fontWeight: (isSel || isLive)
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                              ),
                                            ),
                                            if (isLive) ...[
                                              const SizedBox(width: 5),
                                              Icon(
                                                Icons.check_circle_rounded,
                                                size: 13.5,
                                                color: spec.color,
                                              ),
                                            ],
                                          ],
                                        ),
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

                  // Mode Selector Row
                  if (widget.meta.modes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.only(top: 10),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: p.borderEtched)),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Text(
                              '执行模式',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ...widget.meta.modes.map((mode) {
                              final selected =
                                  mode.id == widget.meta.currentMode;
                              return Padding(
                                padding: const EdgeInsets.only(right: 7),
                                child: ChoiceChip(
                                  label: Text(_modeLabel(mode)),
                                  selected: selected,
                                  onSelected: (_) {
                                    Navigator.pop(context);
                                    widget.onSelectMode(mode.id);
                                  },
                                  visualDensity: VisualDensity.compact,
                                  selectedColor: p.accent.withAlpha(34),
                                  backgroundColor: p.surfaceElevated,
                                  side: BorderSide(
                                    color:
                                        selected ? p.accent : p.borderEtched,
                                  ),
                                  labelStyle: TextStyle(
                                    color: selected
                                        ? p.accent
                                        : p.textSecondary,
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _slotGroupColor(_PeriodicSlot slot, bool isDark) {
    if (slot.col == 18) {
      return isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED);
    }
    if (slot.col == 17) {
      return isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    }
    if (slot.col <= 2) {
      return isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
    }
    if (slot.col == 1 ||
        slot.z == 6 ||
        slot.z == 7 ||
        slot.z == 8 ||
        slot.z == 15 ||
        slot.z == 16 ||
        slot.z == 34) {
      return isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    }
    if (slot.z == 5 ||
        slot.z == 14 ||
        slot.z == 32 ||
        slot.z == 33 ||
        slot.z == 51 ||
        slot.z == 52) {
      return isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    }
    return isDark ? const Color(0xFF64748B) : const Color(0xFF475569);
  }

  Widget _buildPeriodicGrid18x7({
    required PrismPalette p,
    required double width,
    required ModelFamily? focused,
    required PeriodicElementSpec focusedSpec,
    required (String, String)? focusedVariant,
  }) {
    const double gap = 3.0;
    final double cellW = (width - gap * 17) / 18;
    final double cellH = (cellW * 0.94).clamp(26.0, 40.0);
    final double totalH = cellH * 7 + gap * 6;
    final isDark = p.brightness == Brightness.dark;

    return Container(
      width: width,
      height: totalH,
      padding: const EdgeInsets.all(2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 90 periodic element tiles positioned cleanly on the 18x7 matrix
          for (final slot in _kPeriodicSlots90)
            Positioned(
              left: (slot.col - 1) * (cellW + gap),
              top: (slot.row - 1) * (cellH + gap),
              width: cellW,
              height: cellH,
              child: _buildSlotTile(
                p: p,
                slot: slot,
                isDark: isDark,
                focused: focused,
              ),
            ),

          // Central Periodic Info Well spanning cols 3..12, rows 1..3
          Positioned(
            left: 2 * (cellW + gap) + 4,
            top: 0,
            width: 10 * (cellW + gap) - gap - 8,
            height: 3 * cellH + 2 * gap,
            child: _buildCentralWell(
              p: p,
              focused: focused,
              focusedSpec: focusedSpec,
              focusedVariant: focusedVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlotTile({
    required PrismPalette p,
    required _PeriodicSlot slot,
    required bool isDark,
    required ModelFamily? focused,
  }) {
    final fam = _elementByZ[slot.z];
    final isAvail = fam != null;

    if (!isAvail) {
      final isInspected = _inspectedBlindSlot?.z == slot.z;
      final grpColor = _slotGroupColor(slot, isDark);
      return GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _inspectedBlindSlot = slot);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: isInspected
                ? grpColor.withAlpha(isDark ? 68 : 48)
                : grpColor.withAlpha(isDark ? 20 : 24),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: isInspected
                  ? grpColor
                  : grpColor.withAlpha(isDark ? 55 : 70),
              width: isInspected ? 1.1 : 0.7,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                top: 2,
                left: 3,
                child: Text(
                  slot.numLabel,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 6.5,
                    color: p.textMuted.withAlpha(isDark ? 190 : 210),
                    height: 1,
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    slot.symbol,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isInspected ? p.textPrimary : p.textSecondary,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final spec = classifyModelElement(fam.baseId, fam.displayName, p);
    final isFocused =
        _inspectedBlindSlot == null && focused?.baseId == fam.baseId;
    final isActiveLive =
        fam.variants.any((v) => v.$2 == widget.meta.currentModel);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        _focusFamily(fam, closeIfSame: true);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: isFocused
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    spec.color,
                    Color.lerp(spec.color, Colors.black, 0.25)!,
                  ],
                )
              : null,
          color: isFocused ? null : spec.color.withAlpha(isDark ? 42 : 34),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isFocused
                ? Colors.white.withAlpha(210)
                : spec.color.withAlpha(isActiveLive ? 230 : 145),
            width: isFocused ? 1.4 : 1.0,
          ),
          boxShadow: isFocused || isActiveLive
              ? [
                  BoxShadow(
                    color: spec.color.withAlpha(isFocused ? 120 : 55),
                    blurRadius: isFocused ? 12 : 6,
                    spreadRadius: isFocused ? 0.8 : 0,
                  ),
                ]
              : null,
        ),
        child: Stack(
          children: [
            Positioned(
              top: 2,
              left: 3,
              child: Text(
                slot.numLabel,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 6.5,
                  fontWeight: FontWeight.w700,
                  color: isFocused ? Colors.white.withAlpha(220) : spec.color,
                  height: 1,
                ),
              ),
            ),
            if (isActiveLive)
              Positioned(
                top: 2.5,
                right: 2.5,
                child: Container(
                  width: 4.5,
                  height: 4.5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFocused ? Colors.white : spec.color,
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  slot.symbol,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isFocused ? Colors.white : spec.color,
                    height: 1,
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.only(bottom: 2),
                width: 13,
                height: 1.8,
                decoration: BoxDecoration(
                  color: isFocused
                      ? Colors.white.withAlpha(215)
                      : spec.color.withAlpha(200),
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCentralWell({
    required PrismPalette p,
    required ModelFamily? focused,
    required PeriodicElementSpec focusedSpec,
    required (String, String)? focusedVariant,
  }) {
    Widget content;
    if (_inspectedBlindSlot != null) {
      final b = _inspectedBlindSlot!;
      content = Column(
        key: ValueKey('blind_${b.z}'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${b.numLabel} ${b.symbol} · ${b.zhName} ${b.enName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '门捷列夫周期表参考元素（点击高亮发光晶体切换模型）',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textMuted, fontSize: 10.5),
          ),
        ],
      );
    } else if (focused == null || focusedVariant == null) {
      content = Center(
        key: const ValueKey('empty_well'),
        child: Text(
          '点击周期表中的高亮晶体节点',
          style: TextStyle(color: p.textMuted, fontSize: 12),
        ),
      );
    } else {
      content = Column(
        key: ValueKey('fam_${focused.baseId}'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: focusedSpec.color.withAlpha(30),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: focusedSpec.color.withAlpha(110),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '${focusedSpec.atomicNumber} ${focusedSpec.symbol}',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: focusedSpec.color,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  focused.displayName,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            _familySubtitle(focused, focusedSpec),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textMuted, fontSize: 10.5),
          ),
          const SizedBox(height: 7),
          if (focused.variants.length > 1)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: p.borderEtched)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(focused.variants.length, (i) {
                    final v = focused.variants[i];
                    final sel = i == _effortIndex;
                    final label = kEffortShortLabels[v.$1] ?? v.$1;
                    return InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _effortIndex = i);
                      },
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(9, 2, 9, 4),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color:
                                  sel ? focusedSpec.color : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: sel ? p.textPrimary : p.textMuted,
                            fontSize: 11,
                            fontWeight: sel ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            )
          else
            Text(
              '自适应推理 · 点击应用',
              style: TextStyle(color: p.placeholder, fontSize: 10),
            ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.surfaceElevated.withAlpha(180),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.borderEtched),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 190),
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: child,
        ),
        child: content,
      ),
    );
  }

  Widget _buildExpressiveCardsView({
    required PrismPalette p,
    required ModelFamily? focused,
    required PeriodicElementSpec focusedSpec,
  }) {
    final claudeFams = <ModelFamily>[];
    final geminiFams = <ModelFamily>[];
    final otherFams = <ModelFamily>[];
    final zValues = _elementByZ.values.map((e) => e.baseId).toSet();

    for (final fam in _families) {
      final s = '${fam.baseId} ${fam.displayName}'.toLowerCase();
      if (s.contains('claude') ||
          s.contains('opus') ||
          s.contains('sonnet') ||
          s.contains('haiku')) {
        claudeFams.add(fam);
      } else if (s.contains('gemini') || zValues.contains(fam.baseId)) {
        geminiFams.add(fam);
      } else {
        otherFams.add(fam);
      }
    }

    final sections = <(String, List<ModelFamily>)>[
      if (geminiFams.isNotEmpty) ('Gemini & 光学元素系列', geminiFams),
      if (claudeFams.isNotEmpty) ('Claude 理性与代码系列', claudeFams),
      if (otherFams.isNotEmpty) ('编排器与扩展模型', otherFams),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var si = 0; si < sections.length; si++) ...[
          if (si > 0) const SizedBox(height: 12),
          Text(
            sections[si].$1,
            style: TextStyle(
              color: p.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          LayoutBuilder(
            builder: (ctx, constraints) {
              final twoCols = constraints.maxWidth >= 460;
              final itemW = twoCols
                  ? (constraints.maxWidth - 8) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: sections[si].$2.map((fam) {
                  final spec = classifyModelElement(
                    fam.baseId,
                    fam.displayName,
                    p,
                  );
                  final isFocused = focused?.baseId == fam.baseId;
                  final isLive = fam.variants.any(
                    (v) => v.$2 == widget.meta.currentModel,
                  );

                  return SizedBox(
                    width: itemW,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _focusFamily(fam, closeIfSame: false),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isFocused
                              ? spec.color.withAlpha(24)
                              : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isFocused
                                ? spec.color
                                : (isLive
                                    ? spec.color.withAlpha(130)
                                    : p.borderEtched),
                            width: isFocused ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            MiniPeriodicKeycap(
                              modelId: fam.baseId,
                              modelName: fam.displayName,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    fam.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _familySubtitle(fam, spec),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (fam.variants.length > 1)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: p.surface,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: p.borderEtched),
                                ),
                                child: Text(
                                  '${fam.variants.length} 档',
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    color: p.textSecondary,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            if (isLive) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.check_circle_rounded,
                                size: 16,
                                color: spec.color,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _CosmicParticle {
  final int id;
  final double yFrac;
  final double phase;
  final double brightness;
  final double speedMult;
  final bool isMeteorCandidate;

  const _CosmicParticle({
    required this.id,
    required this.yFrac,
    required this.phase,
    required this.brightness,
    required this.speedMult,
    required this.isMeteorCandidate,
  });
}

double _starHash01(int index, int salt) {
  final value = ((index + 1) * salt * 2654435761) & 0xFFFFFFFF;
  return ((value >> 8) % 1000) / 1000.0;
}

final List<_CosmicParticle> _kCosmicParticles = (() {
  const count = 22;
  const goldenRatio = 0.6180339887498949;
  const slots = [
    10, 21, 1, 8, 19, 6, 17, 4, 15, 2, 13, 20, 0, 11, 18, 9, 16, 7, 14, 5, 12,
    3,
  ];
  final phases = List<double>.generate(
    count,
    (i) => ((i + 1) * goldenRatio) % 1.0,
  );
  final byPhase = List<int>.generate(count, (i) => i)
    ..sort((a, b) => phases[a].compareTo(phases[b]));
  final yById = List<double>.filled(count, 0.5);
  for (var r = 0; r < count; r++) {
    yById[byPhase[r]] = (8.0 + (slots[r] / (count - 1)) * 84.0) / 100.0;
  }
  return List<_CosmicParticle>.generate(count, (i) {
    final brightness = 0.5 + 0.5 * _starHash01(i, 61);
    final speedMult = 0.92 + 0.16 * _starHash01(i, 29);
    return _CosmicParticle(
      id: i,
      yFrac: yById[i],
      phase: phases[i],
      brightness: brightness,
      speedMult: speedMult,
      isMeteorCandidate: (i % 3 == 0) || brightness > 0.78,
    );
  });
})();

class _TickNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Authentic Obsidian Prism Cosmic Ionization Effort Track (with stars & shooting
/// meteors scaling by tier, Claude Ultracode matrix, and Liquid-Silver Auto bar).
class _CosmicEffortCard extends StatefulWidget {
  final PrismPalette p;
  final ModelFamily focused;
  final PeriodicElementSpec spec;
  final int effortIndex;
  final ValueChanged<int> onEffortChanged;
  final VoidCallback onApply;

  const _CosmicEffortCard({
    required this.p,
    required this.focused,
    required this.spec,
    required this.effortIndex,
    required this.onEffortChanged,
    required this.onApply,
  });

  @override
  State<_CosmicEffortCard> createState() => _CosmicEffortCardState();
}

class _CosmicEffortCardState extends State<_CosmicEffortCard>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _TickNotifier _repaint = _TickNotifier();

  Duration _lastElapsed = Duration.zero;
  double _flowTime = 0.0;
  double _sweepPhase = 0.0;
  double _visualFrac = 0.0;
  double _targetFrac = 0.0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _targetFrac = _computeTargetFrac();
    _visualFrac = _targetFrac;
    _ticker = createTicker(_onTick)..start();
  }

  double _computeTargetFrac() {
    final n = widget.focused.variants.length;
    if (n <= 1) return 0.5;
    final safeIdx = widget.effortIndex.clamp(0, n - 1);
    return (safeIdx / (n - 1)).clamp(0.0, 1.0);
  }

  bool get _isClaude {
    final hay =
        '${widget.focused.baseId} ${widget.focused.displayName}'.toLowerCase();
    return hay.contains('claude') ||
        hay.contains('opus') ||
        hay.contains('sonnet') ||
        hay.contains('haiku');
  }

  bool get _isOffKey {
    final variants = widget.focused.variants;
    if (variants.isEmpty) return false;
    final idx = widget.effortIndex.clamp(0, variants.length - 1);
    final k = variants[idx].$1.toLowerCase().trim();
    return k == 'off' || k == 'none' || k == 'disabled';
  }

  double _currentEnergy() {
    if (widget.focused.variants.length <= 1) return 0.35;
    if (_isOffKey) return 0.0;
    return (0.22 + 0.78 * _visualFrac).clamp(0.0, 1.0);
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastElapsed).inMicroseconds / 1000000.0)
        .clamp(0.0, 0.05);
    _lastElapsed = elapsed;

    if (!_dragging && (_visualFrac - _targetFrac).abs() > 0.0008) {
      _visualFrac +=
          (_targetFrac - _visualFrac) * (1.0 - math.exp(-18.0 * dt));
    } else if (!_dragging) {
      _visualFrac = _targetFrac;
    }

    final energy = _currentEnergy();
    final n = widget.focused.variants.length;
    if (n <= 1) {
      _sweepPhase = (_sweepPhase + dt * 0.38) % 1.0;
      _flowTime += dt * 0.45;
    } else if (_isClaude) {
      final claudeSpeed = _isOffKey ? 0.0 : (0.25 + 0.95 * energy);
      _flowTime += dt * claudeSpeed;
    } else {
      final speed = _isOffKey ? 0.0 : (0.36 + 1.85 * energy * energy);
      _flowTime += dt * speed;
      _sweepPhase = (_sweepPhase + dt * (0.24 + 0.65 * energy)) % 1.0;
    }

    _repaint.notify();
  }

  @override
  void didUpdateWidget(covariant _CosmicEffortCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _targetFrac = _computeTargetFrac();
    if (oldWidget.focused.baseId != widget.focused.baseId &&
        widget.focused.variants.length <= 1) {
      _visualFrac = 0.5;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _handlePointer(double dx, double trackWidth, {required bool commit}) {
    final variants = widget.focused.variants;
    if (variants.length <= 1) return;
    const double pad = 15.0;
    final usableW = math.max(1.0, trackWidth - pad * 2);
    final rawFrac = ((dx - pad) / usableW).clamp(0.0, 1.0);
    final idx =
        (rawFrac * (variants.length - 1)).round().clamp(0, variants.length - 1);
    _visualFrac = _dragging ? rawFrac : (idx / (variants.length - 1));
    _targetFrac = (idx / (variants.length - 1)).clamp(0.0, 1.0);
    if (idx != widget.effortIndex || commit) {
      if (idx != widget.effortIndex) {
        HapticFeedback.selectionClick();
        widget.onEffortChanged(idx);
      }
    }
  }

  Color _valueColor(int idx, int count, PrismPalette p) {
    if (_isOffKey) return p.textMuted;
    if (count <= 1) return p.textSecondary;
    final frac = (idx / (count - 1)).clamp(0.0, 1.0);
    if (_isClaude) {
      return Color.lerp(
        const Color(0xFF94A3B8),
        const Color(0xFFC4B5FD),
        frac,
      )!;
    }
    if (frac <= 0.5) {
      return Color.lerp(
        const Color(0xFF4D93F8),
        const Color(0xFF9333EA),
        frac * 2.0,
      )!;
    }
    return Color.lerp(
      const Color(0xFF9333EA),
      const Color(0xFFC084FC),
      (frac - 0.5) * 2.0,
    )!;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final variants = widget.focused.variants;
    final isSingle = variants.length <= 1;
    final safeIdx = isSingle ? 0 : widget.effortIndex.clamp(0, variants.length - 1);
    final currentKey = variants.isEmpty ? 'default' : variants[safeIdx].$1;
    final effFull = isSingle
        ? (currentKey == 'default'
            ? '自动 / 自适应 Auto'
            : (kEffortFullLabels[currentKey] ?? currentKey))
        : (kEffortFullLabels[currentKey] ?? currentKey);

    final isMax = !isSingle && safeIdx == variants.length - 1 && !_isOffKey;
    final isClaude = _isClaude;
    final valColor = _valueColor(safeIdx, variants.length, p);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
      decoration: BoxDecoration(
        color: isMax
            ? (isClaude
                ? const Color(0x188B5CF6)
                : const Color(0x148B5CF6))
            : p.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMax
              ? const Color(0xFF8B5CF6).withAlpha(140)
              : p.borderEtched,
        ),
        boxShadow: isMax
            ? [
                BoxShadow(
                  color: const Color(0xFF8B5CF6).withAlpha(55),
                  blurRadius: 14,
                  spreadRadius: 0,
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '推理等级',
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.25),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: Text(
                  effFull,
                  key: ValueKey(effFull),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: valColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: widget.onApply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.spec.color,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  '应用模型',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          LayoutBuilder(
            builder: (ctx, c) {
              final trackW = c.maxWidth;
              final tierEnergy = isSingle
                  ? 0.0
                  : (_isOffKey
                      ? 0.0
                      : (0.22 + 0.78 * (safeIdx / (variants.length - 1))));
              final glowColor = isClaude
                  ? const Color(0xFFA78BFA)
                  : const Color(0xFFA855F7);

              return GestureDetector(
                onTapDown: isSingle
                    ? null
                    : (d) {
                        _dragging = false;
                        _handlePointer(d.localPosition.dx, trackW, commit: true);
                      },
                onHorizontalDragStart: isSingle
                    ? null
                    : (d) {
                        _dragging = true;
                        _handlePointer(
                          d.localPosition.dx,
                          trackW,
                          commit: false,
                        );
                      },
                onHorizontalDragUpdate: isSingle
                    ? null
                    : (d) => _handlePointer(
                          d.localPosition.dx,
                          trackW,
                          commit: false,
                        ),
                onHorizontalDragEnd: isSingle
                    ? null
                    : (_) {
                        _dragging = false;
                        _targetFrac = _computeTargetFrac();
                      },
                onHorizontalDragCancel: isSingle
                    ? null
                    : () {
                        _dragging = false;
                        _targetFrac = _computeTargetFrac();
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 30,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: tierEnergy > 0
                        ? [
                            BoxShadow(
                              color: glowColor.withAlpha(
                                (tierEnergy * 125).round().clamp(0, 255),
                              ),
                              blurRadius: 4 + tierEnergy * 14,
                            ),
                          ]
                        : null,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _CosmicTrackPainter(
                          repaint: _repaint,
                          palette: p,
                          isSingle: isSingle,
                          isClaude: isClaude,
                          isOff: _isOffKey,
                          variantCount: variants.length,
                          getVisualFrac: () => _visualFrac,
                          getFlowTime: () => _flowTime,
                          getSweepPhase: () => _sweepPhase,
                          getEnergy: _currentEnergy,
                        ),
                      ),
                      if (isSingle)
                        IgnorePointer(
                          child: Center(
                            child: Text(
                              'AUTO · 自适应推理',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                color: p.brightness == Brightness.dark
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (!isSingle) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(variants.length, (i) {
                final sel = i == safeIdx;
                final label =
                    kEffortShortLabels[variants[i].$1] ?? variants[i].$1;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onEffortChanged(i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: sel ? p.textPrimary : p.textMuted,
                        fontSize: 10.5,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }
}

class _CosmicTrackPainter extends CustomPainter {
  final PrismPalette palette;
  final bool isSingle;
  final bool isClaude;
  final bool isOff;
  final int variantCount;
  final double Function() getVisualFrac;
  final double Function() getFlowTime;
  final double Function() getSweepPhase;
  final double Function() getEnergy;

  _CosmicTrackPainter({
    required Listenable repaint,
    required this.palette,
    required this.isSingle,
    required this.isClaude,
    required this.isOff,
    required this.variantCount,
    required this.getVisualFrac,
    required this.getFlowTime,
    required this.getSweepPhase,
    required this.getEnergy,
  }) : super(repaint: repaint);

  double _cellHash(int col, int row) {
    var h = (col * 374761393 + row * 668265263 + 1274126177) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    h = (h ^ (h >> 16)) & 0xFFFFFFFF;
    return (h % 10000) / 10000.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final isDark = palette.brightness == Brightness.dark;
    final trackRect = Offset.zero & size;
    final trackRRect =
        RRect.fromRectAndRadius(trackRect, Radius.circular(h / 2));
    final flowTime = getFlowTime();
    final sweepPhase = getSweepPhase();

    if (isSingle) {
      // Liquid-Silver / Metallic Auto Track
      canvas.save();
      canvas.clipRRect(trackRRect);
      canvas.drawRect(
        trackRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [
                    Color(0xFF28303D),
                    Color(0xFF475569),
                    Color(0xFF64748B),
                    Color(0xFF334155),
                  ]
                : const [
                    Color(0xFFCBD5E1),
                    Color(0xFFE2E8F0),
                    Color(0xFFF8FAFC),
                    Color(0xFFCBD5E1),
                  ],
          ).createShader(trackRect),
      );
      final sweepX = -w * 0.4 + w * 1.8 * sweepPhase;
      final sheenRect = Rect.fromLTWH(sweepX - w * 0.25, 0, w * 0.5, h);
      canvas.drawRect(
        sheenRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              Colors.white.withAlpha(isDark ? 72 : 175),
              Colors.transparent,
            ],
          ).createShader(sheenRect),
      );
      canvas.restore();
      canvas.drawRRect(
        trackRRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = isDark
              ? const Color(0x40E2E8F0)
              : const Color(0x40475569),
      );
      return;
    }

    final visualFrac = getVisualFrac();
    final energy = getEnergy();

    // Recessed track trough
    canvas.drawRRect(
      trackRRect,
      Paint()
        ..color = isDark
            ? const Color(0x30808091)
            : const Color(0x2464748B),
    );

    const double pad = 15.0;
    final usableW = math.max(1.0, w - pad * 2);
    final knobX = pad + usableW * visualFrac;
    final fillW = (knobX + h * 0.42).clamp(h, w);
    final fillRect = Rect.fromLTWH(0, 0, fillW, h);

    canvas.save();
    canvas.clipRRect(trackRRect);

    // Dynamic Filled Chamber (clipped left-to-right up to knob edge)
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(fillRect, Radius.circular(h / 2)));

    if (isClaude) {
      // Claude Ultracode 6-row Pixel-Dither Matrix
      final endColor = Color.lerp(
        isDark ? const Color(0x557454AA) : const Color(0x668E76C0),
        isDark ? const Color(0xFF7454AA) : const Color(0xFF8E76C0),
        energy,
      )!;
      canvas.drawRect(
        fillRect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              isDark ? const Color(0x28704EA2) : const Color(0x368E76C0),
              endColor,
            ],
          ).createShader(fillRect),
      );

      if (!isOff && energy > 0.01) {
        final cell = h / 6.0;
        final cols = (fillW / cell).ceil();
        final cellSize = cell * 0.72;
        final keepRatio = 0.28 + 0.72 * energy;
        final basePaint = Paint();
        final glowPaint = Paint();

        for (var col = 0; col < cols; col++) {
          final x = col * cell;
          final t = (x / math.max(1.0, fillW)).clamp(0.0, 1.0);
          for (var row = 0; row < 6; row++) {
            final h01 = _cellHash(col, row);
            if (h01 > keepRatio) continue;
            final wave = 0.5 +
                0.5 *
                    math.sin(
                      flowTime * 5.2 + col * 0.62 + row * 1.18 + h01 * 4.0,
                    );
            final fade = (0.15 + 0.85 * t) * (0.45 + 0.55 * energy);
            final a = (fade * (0.35 + 0.65 * wave)).clamp(0.0, 1.0);
            basePaint.color = (isDark
                    ? const Color(0xFFD0C0F6)
                    : const Color(0xFFF3EEFF))
                .withAlpha((a * 165).round());
            final rect =
                Rect.fromLTWH(x + 0.5, row * cell + 0.5, cellSize, cellSize);
            canvas.drawRect(rect, basePaint);
            if (wave > 0.72) {
              glowPaint.color = const Color(0xFFEBDFFF)
                  .withAlpha(((wave - 0.72) * 3.5 * a * 200).round().clamp(0, 255));
              canvas.drawRect(rect.deflate(cellSize * 0.16), glowPaint);
            }
          }
        }
      }
    } else {
      // Cosmic Ionization Fill + Sweep + Stars & Shooting Meteors
      final endBaseColor = visualFrac <= 0.5
          ? Color.lerp(
              const Color(0xFF4D93F8),
              const Color(0xFF9333EA),
              visualFrac * 2.0,
            )!
          : Color.lerp(
              const Color(0xFF9333EA),
              const Color(0xFF4C1D95),
              (visualFrac - 0.5) * 2.0,
            )!;
      canvas.drawRect(
        fillRect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFF4D93F8),
              if (visualFrac > 0.5) const Color(0xFF9333EA),
              endBaseColor,
            ],
            stops: visualFrac > 0.5 ? const [0.0, 0.5, 1.0] : const [0.0, 1.0],
          ).createShader(fillRect),
      );

      if (energy > 0.02) {
        final energyAlpha = (energy * 230).round().clamp(0, 255);
        canvas.drawRect(
          fillRect,
          Paint()
            ..shader = LinearGradient(
              colors: [
                const Color(0xFF3B1178).withAlpha(energyAlpha),
                const Color(0xFF6D28D9).withAlpha(energyAlpha),
                const Color(0xFF9333EA).withAlpha(energyAlpha),
                const Color(0xFFC084FC).withAlpha(energyAlpha),
              ],
              stops: const [0.0, 0.30, 0.62, 1.0],
            ).createShader(fillRect),
        );

        // Continuous diagonal energy sheen (ces-energy__sweep)
        final sweepX = fillW * (1.2 - 1.5 * sweepPhase);
        final sweepRect = Rect.fromLTWH(sweepX - 38, 0, 76, h);
        canvas.drawRect(
          sweepRect,
          Paint()
            ..shader = LinearGradient(
              begin: const Alignment(-1.0, -0.3),
              end: const Alignment(1.0, 0.3),
              colors: [
                Colors.transparent,
                Colors.white.withAlpha((28 + 54 * energy).round()),
                Colors.transparent,
              ],
            ).createShader(sweepRect),
        );

        // 22 Deterministic Stars & Shooting Meteors scaling in count, speed & tail
        final visibleCount = (energy * _kCosmicParticles.length).round().clamp(4, 22);
        final meteorPaint = Paint()..strokeCap = StrokeCap.round;
        final haloPaint = Paint();
        final corePaint = Paint();

        for (var i = 0; i < visibleCount; i++) {
          final pt = _kCosmicParticles[i];
          final u = (pt.phase + flowTime * 0.42 * pt.speedMult) % 1.0;
          final x = fillW * (1.0 - u);
          final y = h * pt.yFrac;

          final edgeAlpha =
              u < 0.08 ? (u / 0.08) : (u > 0.90 ? ((1.0 - u) / 0.10) : 1.0);
          final twinkle =
              0.72 + 0.28 * math.sin(flowTime * 5.4 + i * 1.73);
          final alpha = (edgeAlpha *
                  pt.brightness *
                  twinkle *
                  (0.62 + 0.38 * energy))
              .clamp(0.0, 1.0);
          if (alpha <= 0.02) continue;

          if (energy > 0.30 && pt.isMeteorCandidate) {
            final tailLen = (3.5 + 22.0 * energy * energy) * pt.brightness;
            final tailEnd = Offset(x + tailLen, y - tailLen * 0.10);
            meteorPaint.strokeWidth = 1.2 + 0.8 * energy;
            meteorPaint.shader = LinearGradient(
              colors: [
                const Color(0xFFF5F3FF).withAlpha((alpha * 235).round()),
                const Color(0xFFD8B4FE).withAlpha((alpha * 145).round()),
                Colors.transparent,
              ],
              stops: const [0.0, 0.38, 1.0],
            ).createShader(Rect.fromPoints(Offset(x, y), tailEnd));
            canvas.drawLine(Offset(x, y), tailEnd, meteorPaint);
          }

          final haloR = (1.5 + 1.9 * energy) * pt.brightness;
          haloPaint.color = const Color(0xFFD8B4FE)
              .withAlpha((alpha * 125).round().clamp(0, 255));
          canvas.drawCircle(Offset(x, y), haloR, haloPaint);

          final coreR = (0.85 + 0.65 * energy) * pt.brightness;
          corePaint.color = const Color(0xFFF5F3FF)
              .withAlpha((alpha * 255).round().clamp(0, 255));
          canvas.drawCircle(Offset(x, y), coreR, corePaint);

          if (energy > 0.62 && pt.brightness > 0.80) {
            final ray = 2.6 + 1.6 * energy;
            final rayPaint = Paint()
              ..color = Colors.white.withAlpha((alpha * 175).round())
              ..strokeWidth = 0.8;
            canvas.drawLine(Offset(x - ray, y), Offset(x + ray, y), rayPaint);
            canvas.drawLine(Offset(x, y - ray), Offset(x, y + ray), rayPaint);
          }
        }
      }
    }

    canvas.restore(); // end fillW clip

    // Detent tick marks
    if (variantCount > 1) {
      for (var i = 0; i < variantCount; i++) {
        final tp = (i / (variantCount - 1)).clamp(0.0, 1.0);
        final tx = pad + usableW * tp;
        final reached = visualFrac + 0.01 >= tp;
        canvas.drawCircle(
          Offset(tx, h / 2),
          1.7,
          Paint()
            ..color = Colors.white.withAlpha(reached ? 195 : 75),
        );
      }
    }

    // Track inner rim highlight
    canvas.restore(); // end trackRRect clip
    canvas.drawRRect(
      trackRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = isDark
            ? Colors.white.withAlpha(24)
            : Colors.black.withAlpha(18),
    );

    // Knob (Rectangular notched grip for Claude, glowing circular orb for Cosmic)
    if (isClaude) {
      final knobRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(knobX, h / 2), width: 21, height: 26),
        const Radius.circular(7),
      );
      canvas.drawRRect(
        knobRect.shift(const Offset(0, 1)),
        Paint()..color = Colors.black.withAlpha(75),
      );
      canvas.drawRRect(knobRect, Paint()..color = Colors.white);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(knobX, h / 2), width: 2, height: 10),
          const Radius.circular(1),
        ),
        Paint()..color = const Color(0x4A000000),
      );
    } else {
      final center = Offset(knobX, h / 2);
      if (energy > 0) {
        canvas.drawCircle(
          center,
          13.5,
          Paint()
            ..color = Colors.white.withAlpha((energy * 110).round().clamp(0, 255)),
        );
      }
      canvas.drawCircle(
        center.translate(0, 1),
        11.8,
        Paint()..color = Colors.black.withAlpha(68),
      );
      canvas.drawCircle(center, 11.8, Paint()..color = Colors.white);
      canvas.drawCircle(
        center,
        11.8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x1E000000),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CosmicTrackPainter oldDelegate) =>
      oldDelegate.palette != palette ||
      oldDelegate.isSingle != isSingle ||
      oldDelegate.isClaude != isClaude ||
      oldDelegate.isOff != isOff ||
      oldDelegate.variantCount != variantCount;
}

class _PickerViewPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _PickerViewPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active ? p.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: active ? Colors.white : p.textSecondary,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : p.textSecondary,
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
