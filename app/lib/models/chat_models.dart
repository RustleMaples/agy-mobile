import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core_client.dart';

class ToolCallItem {
  final String id;
  String title;
  String status;
  String? kind;
  String? rawInputPreview;
  String? rawOutputPreview;

  ToolCallItem({
    required this.id,
    required this.title,
    required this.status,
    this.kind,
    this.rawInputPreview,
    this.rawOutputPreview,
  });

  String get categoryLabel {
    final k = (kind ?? '').toLowerCase();
    final t = title.toLowerCase();
    if (k.contains('bash') ||
        k.contains('exec') ||
        k.contains('command') ||
        t.contains('command') ||
        t.contains('run') ||
        t.contains('shell')) {
      return '终端';
    }
    if (k.contains('read') ||
        k.contains('view') ||
        t.contains('read') ||
        t.contains('view') ||
        t.contains('list')) {
      return '读取';
    }
    if (k.contains('edit') ||
        k.contains('write') ||
        t.contains('edit') ||
        t.contains('write') ||
        t.contains('replace')) {
      return '编辑';
    }
    if (t.contains('schedule') || t.contains('timer') || t.contains('cron')) {
      return '定时';
    }
    if (k.contains('search') ||
        k.contains('grep') ||
        k.contains('find') ||
        t.contains('search') ||
        t.contains('grep') ||
        t.contains('find')) {
      return '搜索';
    }
    return '工具';
  }

  String get statusLabel {
    if (isCompleted) return '已完成';
    if (isFailed) return '已失败';
    return '运行中';
  }

  IconData get icon {
    switch (categoryLabel) {
      case '终端':
        return Icons.terminal_rounded;
      case '读取':
        return Icons.description_outlined;
      case '编辑':
        return Icons.edit_note_rounded;
      case '定时':
        return Icons.timer_outlined;
      case '搜索':
        return Icons.manage_search_rounded;
      default:
        return Icons.build_circle_outlined;
    }
  }

  bool get isCompleted {
    final s = status.toLowerCase();
    return s == 'completed' || s == 'done' || s == 'success';
  }

  bool get isFailed {
    final s = status.toLowerCase();
    return s == 'failed' || s == 'error' || s == 'cancelled';
  }
}

/// Extracts a concise, human-readable single-line preview from a tool call's
/// JSON/text input (falling back to output), avoiding raw JSON noise.
String? extractToolPreviewLine(ToolCallItem t) {
  final raw = (t.rawInputPreview != null && t.rawInputPreview!.trim().isNotEmpty)
      ? t.rawInputPreview!.trim()
      : (t.rawOutputPreview?.trim() ?? '');
  if (raw.isEmpty) return null;

  // 1. Prefer structured JSON parsing when possible so escaped quotes/newlines stay clean.
  if (raw.startsWith('{')) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        for (final key in const [
          'toolSummary',
          'Description',
          'description',
          'Path',
          'path',
          'TargetFile',
          'DirectoryPath',
          'SearchPath',
          'CommandLine',
          'command',
          'query',
          'Query',
          'url',
          'Prompt',
          'prompt',
          'Action',
        ]) {
          final v = decoded[key];
          if (v is String && v.trim().isNotEmpty) {
            final clean = v.trim().replaceAll(RegExp(r'\s+'), ' ');
            return clean.length > 88 ? '${clean.substring(0, 88)}…' : clean;
          }
        }
      }
    } catch (_) {
      // Partial/truncated preview JSON: fall through to smart regex extraction.
    }
  }

  // 2. Regex fallback supporting escaped characters inside quoted JSON strings.
  final keyMatch = RegExp(
    r'"(?:toolSummary|Path|path|TargetFile|CommandLine|command|query|Query|Prompt|prompt|url|DirectoryPath|SearchPath|Action)"\s*:\s*"((?:\\.|[^"\\]){1,160})',
  ).firstMatch(raw);
  if (keyMatch != null) {
    final val = keyMatch
        .group(1)!
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', r'\')
        .replaceAll(r'\n', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (val.isNotEmpty && val != r'\') {
      return val.length > 88 ? '${val.substring(0, 88)}…' : val;
    }
  }

  // 3. Fallback line scan: skip bare JSON punctuation, keys like `"Edits": [`, or lone `\`.
  for (final rawLine in raw.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty ||
        line == '{' ||
        line == '}' ||
        line == '[' ||
        line == ']' ||
        line == '},' ||
        line == '],' ||
        line == r'\' ||
        RegExp(r'^"[^"]+"\s*:\s*[\[{]?$').hasMatch(line)) {
      continue;
    }
    final cleaned = line
        .replaceAll(RegExp(r'\\+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty || cleaned == '{' || cleaned == '}') continue;
    return cleaned.length > 88 ? '${cleaned.substring(0, 88)}…' : cleaned;
  }
  return null;
}

String extractToolCompactTarget(ToolCallItem t) {
  final raw = extractToolPreviewLine(t);
  if (raw == null || raw.isEmpty) {
    final title = t.title.trim();
    return title.replaceAll(RegExp(r'\\+$'), '').trim();
  }
  if ((raw.startsWith('/') || raw.startsWith('~/')) && !raw.contains(' ')) {
    final parts = raw.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.length >= 3) {
      return parts.sublist(parts.length - 2).join('/');
    }
    if (parts.isNotEmpty) return parts.last;
  }
  return raw;
}

bool isToolCodeSummary(ToolCallItem t) {
  final cat = t.categoryLabel;
  if (cat != '终端' && cat != '读取' && cat != '编辑' && cat != '搜索') {
    return false;
  }
  return extractToolPreviewLine(t) != null;
}

class ChatAttachmentBadge {
  final String name;
  final String mimeType;
  final String? path;
  final int? sizeBytes;
  final bool isBinary;
  final bool saveFailed;

  const ChatAttachmentBadge({
    required this.name,
    this.mimeType = 'application/octet-stream',
    this.path,
    this.sizeBytes,
    this.isBinary = true,
    this.saveFailed = false,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'mime_type': mimeType,
        if (path != null) 'path': path,
        if (sizeBytes != null) 'size_bytes': sizeBytes,
        'is_binary': isBinary,
        'save_failed': saveFailed,
      };

  factory ChatAttachmentBadge.fromJson(Map<String, dynamic> j) => ChatAttachmentBadge(
        name: (j['name'] ?? '附件').toString(),
        mimeType: (j['mime_type'] ?? 'application/octet-stream').toString(),
        path: j['path']?.toString(),
        sizeBytes: (j['size_bytes'] is num) ? (j['size_bytes'] as num).toInt() : null,
        isBinary: j['is_binary'] != false,
        saveFailed: j['save_failed'] == true,
      );
}

({String cleanText, List<ChatAttachmentBadge> parsedAttachments}) parseUserMessageAttachments(
  String raw,
) {
  if (raw.trim().isEmpty) {
    return (cleanText: '', parsedAttachments: const []);
  }
  final parsed = <ChatAttachmentBadge>[];
  var work = raw;

  final binSavedWithName = RegExp(
    r'\[Attached binary file:\s*(.+?)\s*\(([^)]+)\)\s*saved at:\s*([^\s\]]+)(?:\s*—\s*use read_file to inspect it)?\]\n?',
  );
  work = work.replaceAllMapped(binSavedWithName, (m) {
    final name = m.group(1)!.trim();
    final mime = m.group(2)!.trim();
    final path = m.group(3)!.trim();
    parsed.add(ChatAttachmentBadge(
      name: name,
      mimeType: mime,
      path: path,
      isBinary: true,
    ));
    return '';
  });

  final binSavedLegacy = RegExp(
    r'\[Attached binary file\s*\(([^)]+)\)\s*saved at:\s*([^\s\]]+)(?:\s*—\s*use read_file to inspect it)?\]\n?',
  );
  work = work.replaceAllMapped(binSavedLegacy, (m) {
    final mime = m.group(1)!.trim();
    final path = m.group(2)!.trim();
    final name = path.split('/').where((s) => s.isNotEmpty).lastOrNull ?? 'binary';
    parsed.add(ChatAttachmentBadge(
      name: name,
      mimeType: mime,
      path: path,
      isBinary: true,
    ));
    return '';
  });

  final binFailed = RegExp(
    r'\[Attached binary file:\s*(.+?)\s*\(([^)]+)\),\s*failed to save to disk(?::[^\]]*)?\]\n?',
  );
  work = work.replaceAllMapped(binFailed, (m) {
    final name = m.group(1)!.trim();
    final mime = m.group(2)!.trim();
    parsed.add(ChatAttachmentBadge(
      name: name,
      mimeType: mime,
      isBinary: true,
      saveFailed: true,
    ));
    return '';
  });

  final textWrapped = RegExp(
    r'\[Attached file:\s*(.+?)\s*\(([^)]+)\)\]\n[\s\S]*?\n\[End attached file\]\n?',
  );
  work = work.replaceAllMapped(textWrapped, (m) {
    final name = m.group(1)!.trim();
    final mime = m.group(2)!.trim();
    parsed.add(ChatAttachmentBadge(
      name: name,
      mimeType: mime,
      isBinary: false,
    ));
    return '';
  });

  // Fallback for legacy single-file prompts without [End attached file]
  final textLegacyHeader = RegExp(r'^\[Attached file:\s*(.+?)\s*\(([^)]+)\)\]\n');
  final legacyMatch = textLegacyHeader.firstMatch(work);
  if (legacyMatch != null) {
    final name = legacyMatch.group(1)!.trim();
    final mime = legacyMatch.group(2)!.trim();
    parsed.add(ChatAttachmentBadge(
      name: name,
      mimeType: mime,
      isBinary: false,
    ));
  }

  return (cleanText: work.trim(), parsedAttachments: parsed);
}

enum MessageSegmentKind { thought, tool, text }

class MessageSegment {
  final MessageSegmentKind kind;
  String text;
  final String? toolId;

  MessageSegment.thought(this.text)
      : kind = MessageSegmentKind.thought,
        toolId = null;
  MessageSegment.text(this.text)
      : kind = MessageSegmentKind.text,
        toolId = null;
  MessageSegment.tool(String id)
      : kind = MessageSegmentKind.tool,
        text = '',
        toolId = id;
}

class ChatMessage {
  final String id;
  final String role; // 'user' | 'agent'
  String text;
  String thought;
  final List<ToolCallItem> toolCalls;
  final List<MessageSegment> segments;
  final List<Uint8List> images;
  final List<ChatAttachmentBadge> fileAttachments;
  int imageCount;
  bool isStreaming;
  bool animateEntry;
  final DateTime timestamp;
  Duration? turnDuration;
  double? outputTokPerSec;
  double? cacheHitRate;
  int? outputTokens;
  int? cacheReadTokens;
  int? inputTokens;

  ChatMessage({
    required this.id,
    required this.role,
    this.text = '',
    this.thought = '',
    List<ToolCallItem>? toolCalls,
    List<MessageSegment>? segments,
    List<Uint8List>? images,
    List<ChatAttachmentBadge>? fileAttachments,
    this.imageCount = 0,
    this.isStreaming = false,
    this.animateEntry = false,
    DateTime? timestamp,
    this.turnDuration,
    this.outputTokPerSec,
    this.cacheHitRate,
    this.outputTokens,
    this.cacheReadTokens,
    this.inputTokens,
  })  : toolCalls = toolCalls ?? [],
        segments = segments ?? [],
        images = images ?? [],
        fileAttachments = fileAttachments ?? [],
        timestamp = timestamp ?? DateTime.now();

  void appendText(String chunk) {
    if (chunk.isEmpty) return;
    text += chunk;
    if (segments.isNotEmpty && segments.last.kind == MessageSegmentKind.text) {
      segments.last.text += chunk;
    } else {
      segments.add(MessageSegment.text(chunk));
    }
  }

  void appendThought(String chunk) {
    if (chunk.isEmpty) return;
    thought += chunk;
    if (segments.isNotEmpty && segments.last.kind == MessageSegmentKind.thought) {
      segments.last.text += chunk;
    } else {
      segments.add(MessageSegment.thought(chunk));
    }
  }

  void addToolSegment(String toolId) {
    segments.add(MessageSegment.tool(toolId));
  }
}

class PendingPermission {
  final dynamic rpcId;
  final String title;
  final List<dynamic> options;

  const PendingPermission({
    required this.rpcId,
    required this.title,
    required this.options,
  });
}

class PendingAttachment {
  final String name;
  final String mimeType;
  final String base64Data;
  final bool isImage;
  final bool isBinary;
  final int sizeBytes;
  final Uint8List? previewBytes;
  final String? sourcePath;

  const PendingAttachment({
    required this.name,
    required this.mimeType,
    required this.base64Data,
    required this.isImage,
    required this.isBinary,
    required this.sizeBytes,
    this.previewBytes,
    this.sourcePath,
  });
}

class ActiveScheduleTimer {
  final String id; // toolCallId for AGY tool timer, or local unique id
  final bool isAgyTool;
  String? taskId;
  String prompt;
  int? durationSeconds;
  String? cronExpression;
  final DateTime createdAt;
  DateTime? fireAt;
  bool triggered;
  Timer? localTimer;

  ActiveScheduleTimer({
    required this.id,
    this.isAgyTool = false,
    this.taskId,
    required this.prompt,
    this.durationSeconds,
    this.cronExpression,
    required this.createdAt,
    this.fireAt,
    this.triggered = false,
    this.localTimer,
  });

  bool get isCron => cronExpression != null && cronExpression!.isNotEmpty;

  Duration get remaining {
    if (fireAt == null) return Duration.zero;
    final diff = fireAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  double? get progress {
    if (durationSeconds == null || durationSeconds! <= 0 || fireAt == null) {
      return null;
    }
    final elapsed = DateTime.now().difference(createdAt).inMilliseconds;
    return (elapsed / (durationSeconds! * 1000)).clamp(0.0, 1.0);
  }
}

String formatCountdown(Duration d) {
  final totalSec = d.inSeconds.clamp(0, 86400 * 30);
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String summarizeTools(List<ToolCallItem> tools) {
  int read = 0, edit = 0, exec = 0, search = 0, sched = 0, other = 0;
  for (final t in tools) {
    switch (t.categoryLabel) {
      case '读取':
        read++;
        break;
      case '编辑':
        edit++;
        break;
      case '终端':
        exec++;
        break;
      case '搜索':
        search++;
        break;
      case '定时':
        sched++;
        break;
      default:
        other++;
        break;
    }
  }
  final parts = <String>[];
  if (read > 0) parts.add('$read 次读取');
  if (edit > 0) parts.add('$edit 次修改');
  if (exec > 0) parts.add('$exec 次命令');
  if (search > 0) parts.add('$search 次搜索');
  if (sched > 0) parts.add('$sched 次定时');
  if (other > 0) parts.add('$other 次工具');
  return parts.isEmpty ? '已调用 ${tools.length} 项工具' : parts.join(' · ');
}

class SlashCommandItem {
  final String command;
  final String description;
  final IconData icon;
  final bool isLocal;

  const SlashCommandItem({
    required this.command,
    required this.description,
    required this.icon,
    this.isLocal = false,
  });
}

const List<SlashCommandItem> kSlashCommands = [
  SlashCommandItem(
    command: '/new',
    description: '开启一段全新对话',
    icon: Icons.add_comment_outlined,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/compact',
    description: '压缩当前对话上下文',
    icon: Icons.compress_rounded,
  ),
  SlashCommandItem(
    command: '/usage',
    description: '查看配额与上下文使用情况',
    icon: Icons.data_usage_rounded,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/models',
    description: '打开周期表模型与推理强度选择器',
    icon: Icons.grid_view_rounded,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/plan',
    description: '切换至规划 (Plan) 模式',
    icon: Icons.checklist_rounded,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/schedule',
    description: '创建定时任务（如 /schedule 5m 检查构建）',
    icon: Icons.timer_outlined,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/clear',
    description: '清空当前屏幕消息列表',
    icon: Icons.cleaning_services_outlined,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/help',
    description: '查看全部可用斜杠命令',
    icon: Icons.help_outline_rounded,
    isLocal: true,
  ),
];

const List<String> kEffortOrder = ['low', 'medium', 'high', 'xhigh', 'max'];

const Map<String, String> kEffortShortLabels = {
  'low': '低',
  'medium': '中',
  'high': '高',
  'xhigh': '极高',
  'max': '最大',
  'default': '默认',
};

const Map<String, String> kEffortFullLabels = {
  'low': '低 Low',
  'medium': '中 Medium',
  'high': '高 High',
  'xhigh': '极高 XHigh',
  'max': '最大 Max',
  'default': '默认',
};

class ModelFamily {
  final String baseId;
  final String displayName;
  final List<(String, String)> variants;

  const ModelFamily({
    required this.baseId,
    required this.displayName,
    required this.variants,
  });
}

/// Groups ACP model IDs ending in `-(low|medium|high|xhigh|max)` into families
/// so the 2D Periodic Picker can show clean element cards + an effort slider bar.
List<ModelFamily> groupModels(List<ModelInfo> models) {
  final Map<String, List<(String, String)>> byBase = {};
  final Map<String, String> baseNames = {};
  final effortSuffix = RegExp(r'-(low|medium|high|xhigh|max)$');
  final nameParen = RegExp(
    r'\s*\((Low|Medium|High|XHigh|Max)\)\s*$',
    caseSensitive: false,
  );

  for (final m in models) {
    final match = effortSuffix.firstMatch(m.id);
    final effort = match != null ? match.group(1)! : 'default';
    final baseId = match != null ? m.id.substring(0, match.start) : m.id;
    final cleanName = m.name.replaceFirst(nameParen, '').trim();
    byBase.putIfAbsent(baseId, () => []).add((effort, m.id));
    baseNames.putIfAbsent(baseId, () => cleanName.isEmpty ? baseId : cleanName);
  }

  final families = <ModelFamily>[];
  for (final entry in byBase.entries) {
    final variants = List<(String, String)>.from(entry.value);
    variants.sort((a, b) {
      final ia = kEffortOrder.indexOf(a.$1);
      final ib = kEffortOrder.indexOf(b.$1);
      return (ia == -1 ? 99 : ia).compareTo(ib == -1 ? 99 : ib);
    });
    families.add(ModelFamily(
      baseId: entry.key,
      displayName: baseNames[entry.key]!,
      variants: variants,
    ));
  }
  return families;
}

String formatQuotaResetTime(String iso) {
  if (iso.trim().isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final now = DateTime.now();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final diff = dt.difference(now);
    if (diff.inMinutes > 0) {
      if (diff.inDays >= 1) {
        final days = diff.inDays;
        final hrs = diff.inHours % 24;
        final rel = hrs > 0 ? '$days天$hrs小时后' : '$days天后';
        return '$m-$d $h:$min 重置 ($rel)';
      }
      final hrs = diff.inHours;
      final mins = diff.inMinutes % 60;
      final rel = hrs > 0 ? '$hrs小时$mins分后' : '$mins分钟后';
      return '$m-$d $h:$min 重置 ($rel)';
    }
    return '$m-$d $h:$min 重置';
  } catch (_) {
    return iso;
  }
}

String formatRelativeTime(String iso) {
  if (iso.trim().isEmpty) return '';
  try {
    final dt = DateTime.parse(iso).toLocal();
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    if (isToday) return '今天 $h:$min';
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$m-$d $h:$min';
  } catch (_) {
    return '';
  }
}

String formatElapsedShort(Duration d) {
  if (d.inMinutes >= 1) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m}m${s.toString().padLeft(2, '0')}s';
  }
  return '${d.inSeconds}s';
}
