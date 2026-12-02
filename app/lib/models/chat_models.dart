import 'dart:async';
import 'package:flutter/material.dart';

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
    if (k.contains('bash') || k.contains('exec') || t.contains('command') || t.contains('run')) {
      return 'Shell';
    }
    if (k.contains('read') || t.contains('read') || t.contains('view')) {
      return 'Read';
    }
    if (k.contains('edit') || k.contains('write') || t.contains('edit') || t.contains('write')) {
      return 'Edit';
    }
    if (k.contains('search') || t.contains('search') || t.contains('grep')) {
      return 'Search';
    }
    return 'Tool';
  }

  IconData get icon {
    switch (categoryLabel) {
      case 'Shell':
        return Icons.terminal_rounded;
      case 'Read':
        return Icons.description_outlined;
      case 'Edit':
        return Icons.edit_note_rounded;
      case 'Search':
        return Icons.manage_search_rounded;
      default:
        return Icons.build_circle_outlined;
    }
  }

  bool get isCompleted => status == 'completed' || status == 'done' || status == 'success';
  bool get isFailed => status == 'failed' || status == 'error' || status == 'cancelled';
}

class ChatMessage {
  final String id;
  final String role; // 'user' or 'agent'
  String text;
  String thought;
  final List<ToolCallItem> toolCalls;
  int imageCount;
  bool isStreaming;
  final DateTime timestamp;

  ChatMessage({
    required this.id,
    required this.role,
    this.text = '',
    this.thought = '',
    List<ToolCallItem>? toolCalls,
    this.imageCount = 0,
    this.isStreaming = false,
    DateTime? timestamp,
  })  : toolCalls = toolCalls ?? [],
        timestamp = timestamp ?? DateTime.now();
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

  const PendingAttachment({
    required this.name,
    required this.mimeType,
    required this.base64Data,
    required this.isImage,
    required this.isBinary,
    required this.sizeBytes,
  });
}

class ActiveScheduleTimer {
  final String id;
  final String label;
  final String prompt;
  final DateTime endsAt;
  final Timer timer;

  ActiveScheduleTimer({
    required this.id,
    required this.label,
    required this.prompt,
    required this.endsAt,
    required this.timer,
  });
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
    description: 'Start a fresh conversation',
    icon: Icons.add_comment_outlined,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/compact',
    description: 'Compact conversation context',
    icon: Icons.compress_rounded,
  ),
  SlashCommandItem(
    command: '/usage',
    description: 'Refresh account quota & context stats',
    icon: Icons.data_usage_rounded,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/models',
    description: 'Open 2D Periodic Model Picker',
    icon: Icons.grid_view_rounded,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/plan',
    description: 'Switch to Planning mode',
    icon: Icons.checklist_rounded,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/schedule',
    description: 'Schedule a delayed prompt (e.g. /schedule 5m check build)',
    icon: Icons.timer_outlined,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/clear',
    description: 'Clear visible message list',
    icon: Icons.cleaning_services_outlined,
    isLocal: true,
  ),
  SlashCommandItem(
    command: '/help',
    description: 'Show available commands',
    icon: Icons.help_outline_rounded,
    isLocal: true,
  ),
];
