// Adapted from DSH Go `slash_palette.dart` onto Antigravity `kSlashCommands`
// and `@` workspace file mentions (`WorkspaceFileEntry`).

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../models/chat_models.dart';
import '../../models/plugin_models.dart';
import '../../state/agy_controller.dart';
import '../common/smooth_size.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';

/// 输入框上方的玻璃面板:在输入 `/` 时展示斜杠指令，在输入 `@` 时展示工作区文件提及，
/// 和输入条同宽、同样 28 的圆角，浮在它上方 6。
class SlashPalette extends StatelessWidget {
  const SlashPalette({super.key});

  static const _rowHeight = 56.0;
  static const _maxRows = 5.5;
  static const radius = AppShape.xl;
  static const rowInset = 6.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final ctrl = AgyScope.of(context);

    if (!ctrl.showSlashMenu && !ctrl.showMentionMenu) {
      return const SizedBox.shrink();
    }

    Widget body;
    if (ctrl.showSlashMenu) {
      final typed = ctrl.promptCtrl.text.trim().toLowerCase();
      final matches = kSlashCommands
          .where((c) => c.command.toLowerCase().contains(typed))
          .toList();
      if (matches.isEmpty) {
        body = Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
          child: Row(
            children: [
              SizedBox(width: 32, child: Icon(AppIcons.noResults, size: 20, color: dsh.textTertiary)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.activitySlashNoMatch,
                  style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
                ),
              ),
            ],
          ),
        );
      } else {
        body = ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _rowHeight * _maxRows),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: rowInset),
            itemCount: matches.length,
            itemBuilder: (context, i) {
              final cmd = matches[i];
              return _PaletteRow(
                icon: cmd.icon,
                title: cmd.command,
                subtitle: cmd.description,
                highlighted: typed.length > 1 && i == 0,
                onTap: () => ctrl.insertSlashCommand(cmd.command),
              );
            },
          ),
        );
      }
    } else {
      final files = ctrl.mentionFiles;
      if (files.isEmpty) {
        body = Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
          child: Row(
            children: [
              SizedBox(width: 32, child: Icon(AppIcons.folderOpen, size: 20, color: dsh.textTertiary)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  ctrl.mentionQuery.isEmpty ? '输入文件名以引用工作区文件…' : '未找到匹配的文件',
                  style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
                ),
              ),
            ],
          ),
        );
      } else {
        body = ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _rowHeight * _maxRows),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: rowInset),
            itemCount: files.length,
            itemBuilder: (context, i) {
              final WorkspaceFileEntry f = files[i];
              return _PaletteRow(
                icon: f.isDir ? AppIcons.folder : AppIcons.file,
                title: '@${f.name}',
                subtitle: f.path,
                highlighted: i == 0 && ctrl.mentionQuery.isNotEmpty,
                onTap: () => ctrl.insertMention('@${f.path} '),
              );
            },
          ),
        );
      }
    }

    const shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.all(Radius.circular(radius)));
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        container: true,
        label: ctrl.showSlashMenu ? l10n.activitySlashCommands : '引用工作区文件',
        child: GlassSurface(
          tier: GlassTier.sheet,
          borderRadius: const BorderRadius.all(Radius.circular(radius)),
          child: Material(
            color: DshSurfaces.of(context).backdropTop.withValues(alpha: 0.94),
            clipBehavior: Clip.antiAlias,
            shape: shape,
            child: SmoothSize(
              duration: AppMotion.of(context, AppMotion.quick),
              curve: AppMotion.std,
              alignment: Alignment.bottomCenter,
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteRow extends StatelessWidget {
  const _PaletteRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.highlighted,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlighted;
  final VoidCallback onTap;

  static const _shape = RoundedSuperellipseBorder(
    borderRadius: BorderRadius.all(Radius.circular(SlashPalette.radius - SlashPalette.rowInset)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SlashPalette.rowInset),
      child: Material(
        color: highlighted ? colors.primary.withValues(alpha: 0.10) : Colors.transparent,
        shape: _shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: _shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: SlashPalette._rowHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Icon(icon, size: 20, color: highlighted ? colors.primary : dsh.textTertiary),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: highlighted ? colors.primary : colors.onSurface,
                          ),
                        ),
                        if (subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: dsh.textTertiary),
                          ),
                      ],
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
}
