// Adapted from DSH Go `model_sheet.dart` onto `AgyController` + `ModelInfo` /
// `groupModels` with Google Gemini / Orchestrator / Claude family grouping,
// capability badges, thinking-effort SegmentedPill, and execution modes.

import 'package:flutter/material.dart';

import '../../core_client.dart';
import '../../feel/feel.dart';
import '../../models/chat_models.dart';
import '../../state/agy_controller.dart';
import '../common/app_sheet.dart';
import '../common/list_page_row.dart';
import '../common/segmented_pill.dart';
import '../common/smooth_size.dart';
import '../common/text_scramble.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

String _formatModelShortName(String name, String id) {
  final raw = (name.isNotEmpty ? name : id).trim();
  if (raw.isEmpty) return '选择模型';
  return raw
      .replaceAll(RegExp(r'\s*\((Low|Medium|High|XHigh|Max)\)\s*$', caseSensitive: false), '')
      .replaceFirst(RegExp(r'^models/'), '')
      .trim();
}

String? _extractEffort(String id) {
  final m = RegExp(r'-(low|medium|high|xhigh|max)$').firstMatch(id.toLowerCase());
  return m?.group(1);
}

enum _ModelGroupKind {
  orchestrator('智能编排 · Orchestrator'),
  geminiPro('Google Gemini Pro / Ultra / Thinking'),
  geminiFlash('Google Gemini Flash / Lite'),
  claude('Anthropic Claude'),
  other('其他模型');

  const _ModelGroupKind(this.title);
  final String title;
}

_ModelGroupKind _classifyFamily(ModelFamily f) {
  final hay = '${f.baseId} ${f.displayName}'.toLowerCase();
  if (hay.contains('orchestrat') || hay.contains('auto') || hay.contains('antigravity')) {
    return _ModelGroupKind.orchestrator;
  }
  if (hay.contains('gemini')) {
    if (hay.contains('flash') || hay.contains('lite')) {
      return _ModelGroupKind.geminiFlash;
    }
    return _ModelGroupKind.geminiPro;
  }
  if (hay.contains('claude')) {
    return _ModelGroupKind.claude;
  }
  return _ModelGroupKind.other;
}

List<String> _googleTagsFor(ModelFamily f) {
  final hay = '${f.baseId} ${f.displayName}'.toLowerCase();
  final tags = <String>[];
  if (hay.contains('orchestrat')) tags.add('智能编排');
  if (hay.contains('gemini')) {
    tags.add('1M 上下文');
    if (hay.contains('think') || hay.contains('pro') || hay.contains('ultra')) {
      tags.add('深度推理');
    }
    if (hay.contains('flash') || hay.contains('lite')) {
      tags.add('极速响应');
    }
  } else {
    if (hay.contains('think') || hay.contains('opus') || hay.contains('sonnet')) {
      tags.add('推理增强');
    }
  }
  if (hay.contains('vision') || hay.contains('gemini') || hay.contains('claude')) {
    tags.add('多模态');
  }
  return tags;
}

/// Top-right frosted glass ModelChip matching DSH Go `ChatHeader` height 44.
class ModelChip extends StatelessWidget {
  const ModelChip({
    super.key,
    required this.onTap,
    this.grouped = true,
  });

  final VoidCallback onTap;
  final bool grouped;

  static const _padStart = 12.0;
  static const _padEnd = 8.0;
  static const _chevron = 16.0;
  static const compactWidth = _padStart + _chevron + _padEnd;

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeId = ctrl.meta.currentModel;
    final matched = ctrl.meta.models.where((m) => m.id == activeId).firstOrNull;
    final shortName = _formatModelShortName(matched?.name ?? '', activeId);
    final effort = _extractEffort(activeId);
    final effortText = effort != null ? (kEffortShortLabels[effort] ?? effort) : null;
    final text = effortText != null ? '$shortName · $effortText' : shortName;
    final style = theme.textTheme.labelLarge?.copyWith(fontSize: 13.5, fontWeight: FontWeight.w500);

    return GlassSurface(
      tier: GlassTier.chrome,
      style: DshThemeStyle.of(context).headerGlass(colors),
      stadium: true,
      grouped: grouped,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, maxWidth: 210),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(_padStart, 0, _padEnd, 0),
          child: SmoothSize(
            duration: AppMotion.of(context, AppMotion.standard),
            curve: AppMotion.std,
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: AppMotion.textScramble(context)
                      ? TextScramble(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)
                      : Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                ),
                const SizedBox(width: 2),
                Icon(AppIcons.expand, size: _chevron, color: colors.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showModelSheet(BuildContext context) {
  return showAppSheet<void>(
    context,
    isScrollControlled: true,
    builder: (sheet) => const _ModelSheetBody(),
  );
}

class _ModelSheetBody extends StatefulWidget {
  const _ModelSheetBody();

  @override
  State<_ModelSheetBody> createState() => _ModelSheetBodyState();
}

class _ModelSheetBodyState extends State<_ModelSheetBody> {
  bool _requestedOrch = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_requestedOrch) {
      _requestedOrch = true;
      AgyScope.maybeRead(context)?.loadOrchestratorConfig();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = AgyScope.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final families = groupModels(ctrl.meta.models);
    final currentId = ctrl.meta.currentModel;

    final byGroup = <_ModelGroupKind, List<ModelFamily>>{};
    for (final f in families) {
      byGroup.putIfAbsent(_classifyFamily(f), () => []).add(f);
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.82),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader('模型与推理强度'),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (families.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          '暂无可用模型（ACP 会话连接后自动同步）',
                          style: theme.textTheme.bodyMedium?.copyWith(color: dsh.textTertiary),
                        ),
                      ),
                    )
                  else
                    for (final kind in _ModelGroupKind.values)
                      if (byGroup[kind]?.isNotEmpty ?? false) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                          child: Text(
                            kind.title,
                            style: AppType.eyebrow(color: dsh.textTertiary),
                          ),
                        ),
                        for (final fam in byGroup[kind]!)
                          _FamilyCard(
                            family: fam,
                            currentId: currentId,
                            onSelectId: (id) {
                              Feel.tap();
                              ctrl.selectModel(id);
                              if (kind == _ModelGroupKind.orchestrator) {
                                final lower = '${fam.baseId} ${fam.displayName} $id'.toLowerCase();
                                final plannerId = lower.contains('carbon')
                                    ? 'gemini-4-carbon'
                                    : 'gemini-4-neon';
                                final cur = ctrl.orchestratorConfig;
                                if (cur.planner.model != plannerId) {
                                  ctrl.updateOrchestratorConfig(
                                    OrchestratorConfig(
                                      planner: OrchestratorSlot(
                                        model: plannerId,
                                        effort: cur.planner.effort,
                                      ),
                                      executor: cur.executor,
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        if (kind == _ModelGroupKind.orchestrator)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: _OrchestratorExecutorCard(
                              config: ctrl.orchestratorConfig,
                              onChanged: (next) {
                                Feel.tick();
                                ctrl.updateOrchestratorConfig(next);
                              },
                            ),
                          ),
                      ],
                  if (ctrl.meta.modes.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                      child: Text('执行模式', style: AppType.eyebrow(color: dsh.textTertiary)),
                    ),
                    SheetGroup(
                      children: [
                        for (final ModeInfo mode in ctrl.meta.modes)
                          ListPageRow(
                            title: mode.name,
                            subtitle: mode.description.isNotEmpty ? mode.description : mode.id,
                            trailing: mode.id == ctrl.meta.currentMode
                                ? Icon(AppIcons.selected, size: 20, color: colors.primary)
                                : const SizedBox.square(dimension: 20),
                            onTap: () {
                              Feel.tap();
                              ctrl.selectMode(mode.id);
                              Navigator.pop(context);
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrchestratorExecutorCard extends StatelessWidget {
  const _OrchestratorExecutorCard({
    required this.config,
    required this.onChanged,
  });

  final OrchestratorConfig config;
  final ValueChanged<OrchestratorConfig> onChanged;

  static const _executors = [
    ('gemini-4-helium', 'Helium'),
    ('gemini-4-hydrogen', 'Hydrogen'),
    ('gemini-4-neon', 'Neon'),
    ('claude-sonnet-5.5', 'Sonnet 5.5'),
  ];

  static const _efforts = ['low', 'medium', 'high', 'xhigh'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final surfaces = DshSurfaces.of(context);
    final slot = config.executor;
    final hasOption = _executors.any((o) => o.$1 == slot.model);
    final effectiveEffort = _efforts.contains(slot.effort) ? slot.effort : 'medium';

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: ShapeDecoration(
        color: surfaces.card.fill,
        shape: Squircle.border(
          AppShape.md,
          side: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.35),
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '执行端 (Executor)',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              Text(
                '搭配上方规划端',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  color: dsh.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (id, name) in _executors)
                ChoiceChip(
                  label: Text(name),
                  selected: slot.model == id,
                  onSelected: (_) => onChanged(
                    OrchestratorConfig(
                      planner: config.planner,
                      executor: OrchestratorSlot(model: id, effort: slot.effort),
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              if (!hasOption)
                ChoiceChip(
                  label: Text(slot.model),
                  selected: true,
                  onSelected: (_) {},
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedPill<String>(
            height: 30,
            selected: effectiveEffort,
            segments: [
              for (final e in _efforts) PillSegment(e, kEffortShortLabels[e] ?? e),
            ],
            onChanged: (e) => onChanged(
              OrchestratorConfig(
                planner: config.planner,
                executor: OrchestratorSlot(model: slot.model, effort: e),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FamilyCard extends StatelessWidget {
  const _FamilyCard({
    required this.family,
    required this.currentId,
    required this.onSelectId,
  });

  final ModelFamily family;
  final String currentId;
  final ValueChanged<String> onSelectId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final surfaces = DshSurfaces.of(context);
    final selectedVariant = family.variants.where((v) => v.$2 == currentId).firstOrNull;
    final isSelected = selectedVariant != null;
    final tags = _googleTagsFor(family);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isSelected
            ? colors.primary.withValues(alpha: theme.brightness == Brightness.dark ? 0.16 : 0.08)
            : surfaces.card.fill,
        shape: Squircle.border(
          AppShape.md,
          side: BorderSide(
            color: isSelected
                ? colors.primary.withValues(alpha: 0.45)
                : colors.outlineVariant.withValues(alpha: 0.35),
            width: isSelected ? 1.2 : 0.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelectId(selectedVariant?.$2 ?? family.variants.first.$2),
          customBorder: Squircle.border(AppShape.md),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      AppIcons.model,
                      size: 18,
                      color: isSelected ? colors.primary : dsh.textTertiary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        family.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected ? colors.primary : colors.onSurface,
                        ),
                      ),
                    ),
                    if (isSelected) Icon(AppIcons.selected, size: 18, color: colors.primary),
                  ],
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in tags)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: ShapeDecoration(
                            color: colors.onSurface.withValues(alpha: 0.06),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            tag,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (family.variants.length > 1) ...[
                  const SizedBox(height: 10),
                  SegmentedPill<String>(
                    height: 32,
                    selected: selectedVariant?.$2 ?? family.variants.first.$2,
                    segments: [
                      for (final v in family.variants)
                        PillSegment(v.$2, kEffortShortLabels[v.$1] ?? v.$1),
                    ],
                    onChanged: onSelectId,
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
