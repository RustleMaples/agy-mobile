// Adapted from DSH Go `attachments.dart` onto Antigravity `PendingAttachment`,
// `ChatAttachmentBadge`, and `AttachedAppContext`.

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../feel/feel.dart';
import '../../../l10n/l10n.dart';
import '../../../models/chat_models.dart';
import '../../../models/plugin_models.dart';
import '../../../widgets/chat_widgets.dart' show showImageLightbox;
import '../../common/pressable.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

/// + 附件键(带可选长按扩展)。
class AttachButton extends StatefulWidget {
  const AttachButton({super.key, required this.onPressed, this.onExpand});

  final VoidCallback? onPressed;
  final VoidCallback? onExpand;

  @override
  State<AttachButton> createState() => _AttachButtonState();
}

class _AttachButtonState extends State<AttachButton> {
  bool _armed = false;

  void _cancel() {
    if (_armed) setState(() => _armed = false);
  }

  @override
  void didUpdateWidget(AttachButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onExpand == null) _armed = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final expand = widget.onExpand;
    final canAttach = widget.onPressed != null;
    final enabled = canAttach || expand != null;
    final keyShape = DshThemeStyle.of(context).keyShape;
    final fill = _armed ? scheme.primaryContainer : scheme.onSurface.withValues(alpha: 0.06);
    final key = InkResponse(
      onTap: widget.onPressed == null
          ? null
          : () {
              Feel.tick();
              widget.onPressed!();
            },
      radius: 20,
      child: Container(
        width: 36,
        height: 36,
        decoration: keyShape == null
            ? BoxDecoration(color: fill, shape: BoxShape.circle)
            : ShapeDecoration(color: fill, shape: keyShape),
        child: Icon(
          _armed ? AppIcons.scrollToTop : AppIcons.add,
          size: 22,
          color: _armed ? scheme.onPrimaryContainer : scheme.onSurface.withValues(alpha: canAttach ? 1 : 0.38),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: l10n.chatAddAttachment,
      onLongPress: expand,
      onLongPressHint: expand == null ? null : l10n.viewAppFullscreen,
      child: Tooltip(
        message: l10n.chatAddAttachment,
        triggerMode: expand == null ? null : TooltipTriggerMode.manual,
        child: Pressable(
          enabled: enabled,
          behavior: HitTestBehavior.translucent,
          child: expand == null
              ? key
              : GestureDetector(
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onLongPressStart: (_) {
                    Feel.tick();
                    setState(() => _armed = true);
                  },
                  onLongPressMoveUpdate: (details) {
                    if (details.offsetFromOrigin.distance > 32) _cancel();
                  },
                  onLongPressCancel: _cancel,
                  onLongPressEnd: (_) {
                    if (!_armed) return;
                    _cancel();
                    expand();
                  },
                  child: key,
                ),
        ),
      ),
    );
  }
}

const _overhang = 8.0;

class _Removable extends StatelessWidget {
  const _Removable({required this.child, required this.onRemove, required this.label});

  final Widget child;
  final VoidCallback onRemove;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: _overhang, right: _overhang),
          child: child,
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Semantics(
            container: true,
            button: true,
            label: label,
            child: GestureDetector(
              onTap: onRemove,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: 0.72),
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 1.5),
                  ),
                  child: Icon(AppIcons.close, size: 13, color: scheme.surface),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Picked-but-unsent attachments and MCP app contexts in a horizontal tray above composer text.
class ComposerTray extends StatelessWidget {
  const ComposerTray({
    super.key,
    required this.attachments,
    required this.appContexts,
    required this.onRemoveAttachment,
    required this.onRemoveAppContext,
  });

  final List<PendingAttachment> attachments;
  final List<AttachedAppContext> appContexts;
  final ValueChanged<int> onRemoveAttachment;
  final ValueChanged<int> onRemoveAppContext;

  static const height = 56 + _overhang;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final total = attachments.length + appContexts.length;
    if (total == 0) return const SizedBox.shrink();

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: total,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          if (i < attachments.length) {
            final a = attachments[i];
            final tile = (a.isImage && a.previewBytes != null)
                ? _Thumb(
                    size: const Size.square(56),
                    bytes: a.previewBytes!,
                    onTap: () => showImageLightbox(context, a.previewBytes!),
                  )
                : FileCard(
                    name: a.name,
                    bytes: a.sizeBytes,
                    height: 56,
                    tinted: true,
                  );
            return _Removable(
              label: l10n.chatRemoveAttachment(a.name),
              onRemove: () => onRemoveAttachment(i),
              child: tile,
            );
          }

          final ctxIdx = i - attachments.length;
          final c = appContexts[ctxIdx];
          return _Removable(
            label: '移除 ${c.sourceLabel}',
            onRemove: () => onRemoveAppContext(ctxIdx),
            child: _ContextTile(label: c.sourceLabel, preview: c.text),
          );
        },
      ),
    );
  }
}

class _ContextTile extends StatelessWidget {
  const _ContextTile({required this.label, required this.preview});

  final String label;
  final String preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final badge = dsh.identity[1 % dsh.identity.length];
    final onBadge = dsh.onIdentity[1 % dsh.onIdentity.length];
    return Container(
      height: 56,
      constraints: const BoxConstraints(minWidth: 140, maxWidth: 220),
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      decoration: ShapeDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
        shape: Squircle.border(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: ShapeDecoration(color: badge, shape: Squircle.border(8)),
            child: Icon(AppIcons.plugin, size: 20, color: onBadge),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge),
                Text(
                  preview.replaceAll('\n', ' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sent attachments displayed above a `UserBubble`.
class SentAttachments extends StatelessWidget {
  const SentAttachments({
    super.key,
    required this.images,
    required this.files,
  });

  final List<Uint8List> images;
  final List<ChatAttachmentBadge> files;

  bool get isEmpty => images.isEmpty && files.isEmpty;

  @override
  Widget build(BuildContext context) {
    if (isEmpty) return const SizedBox.shrink();
    final single = images.length == 1;
    final children = <Widget>[
      for (final bytes in images)
        _Thumb(
          size: single ? null : const Size.square(88),
          bytes: bytes,
          onTap: () => showImageLightbox(context, bytes),
        ),
      for (final f in files)
        FileCard(name: f.name, bytes: f.sizeBytes),
    ];
    return Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 6, children: children);
  }
}

const _singleMax = 208.0;

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.bytes,
    this.size,
    this.onTap,
  });

  final Uint8List bytes;
  final Size? size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final decodeWidth = ((size?.width ?? _singleMax) * dpr).round();
    Widget picture = Image.memory(
      bytes,
      cacheWidth: decodeWidth,
      fit: size == null ? BoxFit.contain : BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => ColoredBox(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
        child: const Center(child: Icon(AppIcons.imageBroken, size: 22)),
      ),
    );
    if (size != null) {
      picture = SizedBox.fromSize(size: size, child: picture);
    } else {
      picture = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _singleMax, maxHeight: _singleMax),
        child: picture,
      );
    }
    return Semantics(
      image: true,
      button: onTap != null,
      label: l10n.chatImage,
      child: Pressable(
        enabled: onTap != null,
        behavior: HitTestBehavior.translucent,
        child: GestureDetector(
          onTap: onTap,
          child: Squircle.clip(radius: AppShape.md, child: picture),
        ),
      ),
    );
  }
}

/// A file attachment card: type badge, filename, "EXT · 1.2 KB".
class FileCard extends StatelessWidget {
  const FileCard({
    super.key,
    required this.name,
    this.bytes,
    this.height = 56,
    this.tinted = false,
  });

  final String name;
  final int? bytes;
  final double height;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = DshSurfaces.of(context);
    final dsh = DshColors.of(context);
    final ext = _extension(name);
    final (icon, tint) = _iconFor(ext);
    final badge = dsh.identity[tint % dsh.identity.length];
    final onBadge = dsh.onIdentity[tint % dsh.onIdentity.length];
    final meta = [if (ext != null) ext.toUpperCase(), if (bytes != null) formatBytes(bytes!)].join(' · ');

    return Container(
      height: height,
      constraints: const BoxConstraints(minWidth: 140, maxWidth: 220),
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      decoration: ShapeDecoration(
        color: tinted ? theme.colorScheme.onSurface.withValues(alpha: 0.05) : surfaces.userBubble,
        shape: Squircle.border(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: height - 16,
            height: height - 16,
            decoration: ShapeDecoration(color: badge, shape: Squircle.border(8)),
            child: Icon(icon, size: 20, color: onBadge),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge),
                if (meta.isNotEmpty)
                  Text(
                    meta,
                    maxLines: 1,
                    style: AppType.tabular(
                      theme.textTheme.labelSmall!.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String? _extension(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return null;
    final ext = name.substring(dot + 1);
    return ext.length > 6 ? null : ext.toLowerCase();
  }

  static (IconData, int) _iconFor(String? ext) => switch (ext) {
    'pdf' => (AppIcons.pdf, 1),
    'doc' || 'docx' || 'odt' || 'rtf' => (AppIcons.document, 0),
    'xls' || 'xlsx' || 'csv' || 'tsv' || 'ods' => (AppIcons.spreadsheet, 3),
    'ppt' || 'pptx' || 'key' => (AppIcons.slides, 2),
    'zip' || 'tar' || 'gz' || 'tgz' || 'xz' || '7z' || 'rar' => (AppIcons.zip, 5),
    'md' || 'txt' || 'log' => (AppIcons.plainText, 0),
    'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'heic' || 'bmp' || 'svg' => (AppIcons.image, 2),
    'mp3' || 'wav' || 'm4a' || 'flac' || 'ogg' => (AppIcons.audio, 4),
    'mp4' || 'mov' || 'mkv' || 'webm' => (AppIcons.video, 4),
    'py' || 'js' || 'ts' || 'dart' || 'json' || 'yaml' || 'yml' || 'c' || 'cpp' || 'h' || 'go' || 'rs' || 'html' || 'css' || 'sql' || 'toml' || 'xml' => (AppIcons.code, 3),
    _ => (AppIcons.file, 5),
  };
}
