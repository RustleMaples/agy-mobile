import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core_client.dart';
import '../models/chat_models.dart';

class CachedUserAttachments {
  final String text;
  final List<Uint8List> images;
  final List<ChatAttachmentBadge> files;

  const CachedUserAttachments({
    required this.text,
    required this.images,
    required this.files,
  });
}

/// Persistent app-local cache of user-sent images & file badges keyed by sessionId,
/// ensuring attachments still render even if ACP session replay omits image payloads.
class AttachmentCache {
  AttachmentCache._();

  static final AttachmentCache instance = AttachmentCache._();
  static const int _maxSessions = 40;
  static const int _maxPerImageBytes = 6 * 1024 * 1024;

  String? _baseDir;

  Future<Directory?> _rootDir() async {
    _baseDir ??= await CoreClient.getAppFilesDir();
    if (_baseDir == null || _baseDir!.isEmpty) return null;
    final dir = Directory('${_baseDir!}/agy_att_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _safeSessionFile(String sid) {
    final cleaned = sid.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? 'default' : cleaned;
  }

  Future<void> recordUserMessage({
    required String sessionId,
    required String userText,
    required List<Uint8List> images,
    required List<ChatAttachmentBadge> files,
  }) async {
    if (sessionId.isEmpty || (images.isEmpty && files.isEmpty)) return;
    try {
      final root = await _rootDir();
      if (root == null) return;
      final imgDir = Directory('${root.path}/imgs');
      if (!await imgDir.exists()) {
        await imgDir.create(recursive: true);
      }

      final ts = DateTime.now().microsecondsSinceEpoch;
      final savedImgPaths = <String>[];
      for (var i = 0; i < images.length; i++) {
        final bytes = images[i];
        if (bytes.isEmpty || bytes.length > _maxPerImageBytes) continue;
        final imgFile = File('${imgDir.path}/${ts}_$i.bin');
        await imgFile.writeAsBytes(bytes, flush: false);
        savedImgPaths.add(imgFile.path);
      }

      final manifestFile = File('${root.path}/${_safeSessionFile(sessionId)}.json');
      List<dynamic> list = [];
      if (await manifestFile.exists()) {
        try {
          final decoded = jsonDecode(await manifestFile.readAsString());
          if (decoded is List) list = List<dynamic>.from(decoded);
        } catch (_) {}
      }

      list.add({
        'text': _normText(userText),
        'ts': ts,
        'imagePaths': savedImgPaths,
        'files': files.map((f) => f.toJson()).toList(),
      });
      if (list.length > 60) {
        list = list.sublist(list.length - 60);
      }
      await manifestFile.writeAsString(jsonEncode(list), flush: false);
      await _pruneOldSessions(root);
    } catch (_) {}
  }

  Future<List<CachedUserAttachments>> loadForSession(String sessionId) async {
    if (sessionId.isEmpty) return const [];
    try {
      final root = await _rootDir();
      if (root == null) return const [];
      final manifestFile = File('${root.path}/${_safeSessionFile(sessionId)}.json');
      if (!await manifestFile.exists()) return const [];
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! List) return const [];

      final out = <CachedUserAttachments>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final text = (m['text'] ?? '').toString();
        final imgs = <Uint8List>[];
        for (final path in (m['imagePaths'] as List? ?? const [])) {
          final f = File(path.toString());
          if (await f.exists()) {
            imgs.add(await f.readAsBytes());
          }
        }
        final files = (m['files'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => ChatAttachmentBadge.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        if (imgs.isNotEmpty || files.isNotEmpty) {
          out.add(CachedUserAttachments(text: text, images: imgs, files: files));
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static String normText(String s) => _normText(s);

  static String _normText(String s) =>
      s.replaceAll(RegExp(r'\s+'), ' ').trim();

  Future<void> _pruneOldSessions(Directory root) async {
    try {
      final entries = await root
          .list()
          .where((e) => e is File && e.path.endsWith('.json'))
          .cast<File>()
          .toList();
      if (entries.length <= _maxSessions) return;
      entries.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      for (final oldFile in entries.sublist(_maxSessions)) {
        try {
          final decoded = jsonDecode(await oldFile.readAsString());
          if (decoded is List) {
            for (final item in decoded) {
              if (item is Map) {
                for (final p in (item['imagePaths'] as List? ?? const [])) {
                  final f = File(p.toString());
                  if (await f.exists()) await f.delete();
                }
              }
            }
          }
        } catch (_) {}
        if (await oldFile.exists()) await oldFile.delete();
      }
    } catch (_) {}
  }
}
