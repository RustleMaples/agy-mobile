import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

class EnvStatus {
  final bool rootAvailable;
  final String rootId;
  final String rootfsPath;
  final bool rootfsInstalled;
  final bool chrootMounted;
  final bool agyInstalled;
  final String agyVersion;
  final bool sessionActive;
  final String? sessionId;
  final String workspace;

  const EnvStatus({
    this.rootAvailable = false,
    this.rootId = '',
    this.rootfsPath = '/data/local/agy-rootfs',
    this.rootfsInstalled = false,
    this.chrootMounted = false,
    this.agyInstalled = false,
    this.agyVersion = '',
    this.sessionActive = false,
    this.sessionId,
    this.workspace = '/sdcard',
  });

  EnvStatus copyWith({
    bool? rootAvailable,
    String? rootId,
    String? rootfsPath,
    bool? rootfsInstalled,
    bool? chrootMounted,
    bool? agyInstalled,
    String? agyVersion,
    bool? sessionActive,
    String? sessionId,
    String? workspace,
  }) {
    return EnvStatus(
      rootAvailable: rootAvailable ?? this.rootAvailable,
      rootId: rootId ?? this.rootId,
      rootfsPath: rootfsPath ?? this.rootfsPath,
      rootfsInstalled: rootfsInstalled ?? this.rootfsInstalled,
      chrootMounted: chrootMounted ?? this.chrootMounted,
      agyInstalled: agyInstalled ?? this.agyInstalled,
      agyVersion: agyVersion ?? this.agyVersion,
      sessionActive: sessionActive ?? this.sessionActive,
      sessionId: sessionId ?? this.sessionId,
      workspace: workspace ?? this.workspace,
    );
  }

  factory EnvStatus.fromJson(Map<String, dynamic> j) => EnvStatus(
        rootAvailable: j['root_available'] == true,
        rootId: (j['root_id'] ?? '').toString(),
        rootfsPath: (j['rootfs_path'] ?? '/data/local/agy-rootfs').toString(),
        rootfsInstalled: j['rootfs_installed'] == true,
        chrootMounted: j['chroot_mounted'] == true,
        agyInstalled: j['agy_installed'] == true,
        agyVersion: (j['agy_version'] ?? '').toString(),
        sessionActive: j['session_active'] == true,
        sessionId: j['session_id']?.toString(),
        workspace: (j['workspace'] ?? '/sdcard').toString(),
      );
}

class PermissionOption {
  final String optionId;
  final String name;
  final String kind;

  const PermissionOption({
    required this.optionId,
    required this.name,
    required this.kind,
  });

  factory PermissionOption.fromJson(Map<String, dynamic> j) => PermissionOption(
        optionId: (j['option_id'] ?? '').toString(),
        name: (j['name'] ?? '允许').toString(),
        kind: (j['kind'] ?? 'allow_once').toString(),
      );
}

class ModelInfo {
  final String id;
  final String name;
  const ModelInfo({required this.id, required this.name});
  factory ModelInfo.fromJson(Map<String, dynamic> j) => ModelInfo(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? j['id'] ?? '').toString(),
      );
}

class ModeInfo {
  final String id;
  final String name;
  final String description;
  const ModeInfo({required this.id, required this.name, required this.description});
  factory ModeInfo.fromJson(Map<String, dynamic> j) => ModeInfo(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? j['id'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
      );
}

class PlanStep {
  final String content;
  final String status;
  final String priority;
  const PlanStep({required this.content, required this.status, required this.priority});
  factory PlanStep.fromJson(Map<String, dynamic> j) => PlanStep(
        content: (j['content'] ?? j['title'] ?? '').toString(),
        status: (j['status'] ?? 'pending').toString(),
        priority: (j['priority'] ?? 'medium').toString(),
      );
}

class AttachmentPayload {
  final String name;
  final String mimeType;
  final String base64Data;
  final bool isImage;
  final bool isBinary;
  final String? sourcePath;

  const AttachmentPayload({
    required this.name,
    required this.mimeType,
    required this.base64Data,
    required this.isImage,
    this.isBinary = false,
    this.sourcePath,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'mime_type': mimeType,
        'base64_data': base64Data,
        'is_image': isImage,
        'is_binary': isBinary,
        if (sourcePath != null) 'source_path': sourcePath,
      };
}

class QuotaItem {
  final String group;
  final String limitName;
  final String remaining;
  final double? percent;
  final String resetAt;
  final String window;
  final bool disabled;
  final String description;

  const QuotaItem({
    required this.group,
    required this.limitName,
    required this.remaining,
    required this.percent,
    required this.resetAt,
    this.window = '',
    this.disabled = false,
    this.description = '',
  });

  factory QuotaItem.fromJson(Map<String, dynamic> j) => QuotaItem(
        group: (j['group'] ?? '').toString(),
        limitName: (j['limit_name'] ?? '').toString(),
        remaining: (j['remaining'] ?? '').toString(),
        percent: (j['percent'] is num) ? (j['percent'] as num).toDouble() : null,
        resetAt: (j['reset_at'] ?? '').toString(),
        window: (j['window'] ?? '').toString(),
        disabled: j['disabled'] == true,
        description: (j['description'] ?? '').toString(),
      );
}

class QuotaResponse {
  final List<QuotaItem> items;
  final String? error;

  const QuotaResponse({required this.items, this.error});
}

class SessionSummary {
  final String sessionId;
  final String title;
  final String cwd;
  final String updatedAt;
  const SessionSummary({
    required this.sessionId,
    required this.title,
    required this.cwd,
    required this.updatedAt,
  });
  factory SessionSummary.fromJson(Map<String, dynamic> j) => SessionSummary(
        sessionId: (j['session_id'] ?? '').toString(),
        title: (j['title'] ?? '未命名对话').toString(),
        cwd: (j['cwd'] ?? '').toString(),
        updatedAt: (j['updated_at'] ?? '').toString(),
      );
}

class SessionMeta {
  final String sessionId;
  final String workspace;
  final String tierName;
  final String currentModel;
  final List<ModelInfo> models;
  final String currentMode;
  final List<ModeInfo> modes;

  const SessionMeta({
    this.sessionId = '',
    this.workspace = '/sdcard',
    this.tierName = '',
    this.currentModel = '',
    this.models = const [],
    this.currentMode = 'default',
    this.modes = const [],
  });

  factory SessionMeta.fromJson(Map<String, dynamic> j) => SessionMeta(
        sessionId: (j['session_id'] ?? '').toString(),
        workspace: (j['workspace'] ?? '/sdcard').toString(),
        tierName: (j['tier_name'] ?? '').toString(),
        currentModel: (j['current_model'] ?? '').toString(),
        models: (j['models'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ModelInfo.fromJson)
            .toList(),
        currentMode: (j['current_mode'] ?? 'default').toString(),
        modes: (j['modes'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ModeInfo.fromJson)
            .toList(),
      );
}

class ReplayToolCall {
  final String id;
  final String title;
  final String status;
  final String? kind;
  final String? rawInputPreview;
  final String? rawOutputPreview;

  const ReplayToolCall({
    required this.id,
    required this.title,
    required this.status,
    this.kind,
    this.rawInputPreview,
    this.rawOutputPreview,
  });

  factory ReplayToolCall.fromJson(Map<String, dynamic> j) => ReplayToolCall(
        id: (j['id'] ?? 'tool').toString(),
        title: (j['title'] ?? 'Tool').toString(),
        status: (j['status'] ?? 'completed').toString(),
        kind: j['kind']?.toString(),
        rawInputPreview: j['raw_input_preview']?.toString(),
        rawOutputPreview: j['raw_output_preview']?.toString(),
      );
}

class ReplayImageData {
  final String data;
  final String mimeType;

  const ReplayImageData({
    required this.data,
    required this.mimeType,
  });

  factory ReplayImageData.fromJson(Map<String, dynamic> j) => ReplayImageData(
        data: (j['data'] ?? '').toString(),
        mimeType: (j['mime_type'] ?? j['mimeType'] ?? 'image/png').toString(),
      );
}

class ReplayMessage {
  final String role;
  final String text;
  final String thought;
  final List<ReplayToolCall> toolCalls;
  final int imageCount;
  final List<ReplayImageData> images;

  const ReplayMessage({
    required this.role,
    required this.text,
    required this.thought,
    required this.toolCalls,
    required this.imageCount,
    this.images = const [],
  });

  factory ReplayMessage.fromJson(Map<String, dynamic> j) => ReplayMessage(
        role: (j['role'] ?? 'agent').toString(),
        text: (j['text'] ?? '').toString(),
        thought: (j['thought'] ?? '').toString(),
        toolCalls: (j['tool_calls'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ReplayToolCall.fromJson)
            .toList(),
        imageCount: (j['image_count'] is num) ? (j['image_count'] as num).toInt() : 0,
        images: (j['images'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ReplayImageData.fromJson)
            .toList(),
      );
}

class SessionLoadSnapshot {
  final SessionMeta meta;
  final List<ReplayMessage> messages;
  final int totalMessages;
  final List<PlanStep> plan;
  final int? usageUsed;
  final int? usageSize;
  final double? cacheHitRate;
  final int? cacheReadTokens;
  final int? inputTokens;
  final int? outputTokens;

  const SessionLoadSnapshot({
    required this.meta,
    required this.messages,
    required this.totalMessages,
    required this.plan,
    this.usageUsed,
    this.usageSize,
    this.cacheHitRate,
    this.cacheReadTokens,
    this.inputTokens,
    this.outputTokens,
  });

  factory SessionLoadSnapshot.fromJson(Map<String, dynamic> j) => SessionLoadSnapshot(
        meta: SessionMeta.fromJson((j['meta'] as Map<String, dynamic>?) ?? const {}),
        messages: (j['messages'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(ReplayMessage.fromJson)
            .toList(),
        totalMessages: (j['total_messages'] is num) ? (j['total_messages'] as num).toInt() : 0,
        plan: (j['plan'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PlanStep.fromJson)
            .toList(),
        usageUsed: (j['usage_used'] is num) ? (j['usage_used'] as num).toInt() : null,
        usageSize: (j['usage_size'] is num) ? (j['usage_size'] as num).toInt() : null,
        cacheHitRate: (j['cache_hit_rate'] is num)
            ? (j['cache_hit_rate'] as num).toDouble()
            : null,
        cacheReadTokens: (j['cache_read_tokens'] is num)
            ? (j['cache_read_tokens'] as num).toInt()
            : null,
        inputTokens: (j['input_tokens'] is num)
            ? (j['input_tokens'] as num).toInt()
            : null,
        outputTokens: (j['output_tokens'] is num)
            ? (j['output_tokens'] as num).toInt()
            : null,
      );
}

class CoreClient {
  static const _channel = MethodChannel('agy.mobile/core');
  static const String baseUrl = 'http://127.0.0.1:18421';
  static const String wsUrl = 'ws://127.0.0.1:18421/ws';

  Process? _daemon;
  WebSocketChannel? _ws;
  final _eventCtrl = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _eventCtrl.stream;

  bool _coreOnline = false;
  bool get coreOnline => _coreOnline;

  static Future<String?> getAppFilesDir() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getAppFilesDir');
    } catch (_) {
      return null;
    }
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'enabled': enabled});
    } catch (_) {}
  }

  Future<void> startDaemon() async {
    if (await _checkHealth(timeoutMs: 200)) {
      _coreOnline = true;
      _connectWs();
      return;
    }

    if (Platform.isAndroid) {
      try {
        final nativeDir = await _channel.invokeMethod<String>('getNativeLibDir');
        if (nativeDir != null && nativeDir.isNotEmpty) {
          final binPath = '$nativeDir/libagy_core.so';
          _daemon = await Process.start(
            binPath,
            const [],
            environment: {'AGY_CORE_PORT': '18421'},
          );
          _daemon!.stderr.transform(utf8.decoder).listen((line) {
            _eventCtrl.add({'type': 'setup_log', 'line': '[core] ${line.trim()}'});
          });
        }
      } catch (e) {
        _eventCtrl.add({'type': 'error', 'message': '启动核心守护进程失败: $e'});
      }
    }

    for (var i = 0; i < 75; i++) {
      if (await _checkHealth(timeoutMs: 220)) {
        _coreOnline = true;
        _connectWs();
        return;
      }
      await Future.delayed(const Duration(milliseconds: 35));
    }
    _eventCtrl.add({'type': 'error', 'message': 'agy-core 未能在 :18421 端口响应'});
  }

  Future<bool> _checkHealth({int timeoutMs = 450}) async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/health'))
          .timeout(Duration(milliseconds: timeoutMs));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  void _connectWs() {
    _ws?.sink.close();
    _ws = WebSocketChannel.connect(Uri.parse(wsUrl));
    _ws!.stream.listen(
      (raw) {
        try {
          final decoded = jsonDecode(raw.toString());
          if (decoded is Map<String, dynamic>) {
            _eventCtrl.add(decoded);
          }
        } catch (_) {}
      },
      onDone: () {
        Future.delayed(const Duration(seconds: 2), () {
          if (_coreOnline) _connectWs();
        });
      },
      onError: (_) {},
    );
  }

  Future<EnvStatus> getStatus() async {
    final res = await http.get(Uri.parse('$baseUrl/api/status'));
    if (res.statusCode != 200) {
      throw Exception('状态接口 HTTP ${res.statusCode}');
    }
    return EnvStatus.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<QuotaResponse> getQuota() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/quota'))
          .timeout(const Duration(seconds: 35));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final items = (body['items'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(QuotaItem.fromJson)
          .toList();
      final err = body['error']?.toString();
      if (res.statusCode != 200) {
        return QuotaResponse(
          items: items,
          error: (err != null && err.isNotEmpty) ? err : 'HTTP ${res.statusCode}',
        );
      }
      return QuotaResponse(
        items: items,
        error: (items.isEmpty && err != null && err.isNotEmpty) ? err : null,
      );
    } on TimeoutException {
      return const QuotaResponse(items: [], error: '配额查询超时（请检查网络与代理）');
    } catch (e) {
      return QuotaResponse(items: const [], error: '配额查询异常: $e');
    }
  }

  Future<void> bootstrapRootfs({String? tarballUrl}) async {
    await http.post(
      Uri.parse('$baseUrl/api/rootfs/bootstrap'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'tarball_url': tarballUrl}),
    );
  }

  Future<void> mountChroot() async {
    final res = await http.post(Uri.parse('$baseUrl/api/chroot/mount'));
    if (res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<void> execInChroot(String cmd) async {
    await http.post(
      Uri.parse('$baseUrl/api/chroot/exec'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'cmd': cmd}),
    );
  }

  Future<void> startGoogleLogin() async {
    final res = await http.post(Uri.parse('$baseUrl/api/auth/start'));
    if (res.statusCode != 202 && res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<void> submitGoogleAuthCode(String code) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/auth/submit'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'code': code}),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<SessionMeta> startSession({
    required String workspace,
    bool skipPermissions = false,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/start'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'workspace': workspace,
        'skip_permissions': skipPermissions,
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '启动 ACP 会话失败');
    }
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<SessionMeta?> getSessionMeta() async {
    final res = await http.get(Uri.parse('$baseUrl/api/session/meta'));
    if (res.statusCode != 200) return null;
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<List<SessionSummary>> listSessions() async {
    final res = await http.get(Uri.parse('$baseUrl/api/sessions'));
    if (res.statusCode != 200) return const [];
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['sessions'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(SessionSummary.fromJson)
        .toList();
  }

  Future<SessionMeta> newSession({String? workspace}) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/new'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'workspace': workspace}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '创建新对话失败');
    }
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<SessionLoadSnapshot> loadSession(String sessionId, {String? cwd}) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/api/session/load'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'session_id': sessionId, 'cwd': cwd}),
        )
        .timeout(const Duration(seconds: 45));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '加载历史对话失败');
    }
    return SessionLoadSnapshot.fromJson(body);
  }

  Future<SessionMeta> setModel(String modelId) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/model'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'model_id': modelId}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '切换模型失败');
    }
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<SessionMeta> setMode(String modeId) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/mode'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'mode_id': modeId}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '切换执行模式失败');
    }
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<void> sendPrompt(
    String text, {
    List<AttachmentPayload> attachments = const [],
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/prompt'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'text': text,
        'attachments': attachments.map((a) => a.toJson()).toList(),
      }),
    );
    if (res.statusCode != 202 && res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<void> respondPermission(dynamic rpcId, String? optionId) async {
    await http.post(
      Uri.parse('$baseUrl/api/session/permission'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'rpc_id': rpcId, 'option_id': optionId}),
    );
  }

  Future<void> cancelTurn() async {
    await http.post(Uri.parse('$baseUrl/api/session/cancel'));
  }

  void dispose() {
    _ws?.sink.close();
    // Intentionally keep libagy_core.so running so returning to the app
    // reconnects to the existing ACP session immediately without restarting.
    _eventCtrl.close();
  }
}
