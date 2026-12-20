import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'models/plugin_models.dart';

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

class OrchestratorSlot {
  final String model;
  final String effort;
  const OrchestratorSlot({required this.model, required this.effort});

  factory OrchestratorSlot.fromJson(Map<String, dynamic>? j, {required String defaultModel, required String defaultEffort}) {
    final m = (j?['model'] ?? '').toString().trim();
    final e = (j?['effort'] ?? '').toString().trim();
    return OrchestratorSlot(
      model: m.isEmpty ? defaultModel : m,
      effort: e.isEmpty ? defaultEffort : e,
    );
  }

  Map<String, dynamic> toJson() => {'model': model, 'effort': effort};
}

class OrchestratorConfig {
  final OrchestratorSlot planner;
  final OrchestratorSlot executor;
  const OrchestratorConfig({
    this.planner = const OrchestratorSlot(model: 'gemini-4-neon', effort: 'high'),
    this.executor = const OrchestratorSlot(model: 'gemini-4-hydrogen', effort: 'medium'),
  });

  factory OrchestratorConfig.fromJson(Map<String, dynamic> j) => OrchestratorConfig(
        planner: OrchestratorSlot.fromJson(
          j['planner'] as Map<String, dynamic>?,
          defaultModel: 'gemini-4-neon',
          defaultEffort: 'high',
        ),
        executor: OrchestratorSlot.fromJson(
          j['executor'] as Map<String, dynamic>?,
          defaultModel: 'gemini-4-hydrogen',
          defaultEffort: 'medium',
        ),
      );

  Map<String, dynamic> toJson() => {
        'planner': planner.toJson(),
        'executor': executor.toJson(),
      };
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

  final http.Client _http = http.Client();
  Process? _daemon;
  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  Timer? _wsReconnectTimer;
  int _wsBackoffSec = 1;
  bool _disposed = false;
  Future<bool>? _startingFuture;
  final _eventCtrl = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _eventCtrl.stream;
  final _deepLinkCtrl = StreamController<String>.broadcast();
  Stream<String> get deepLinks => _deepLinkCtrl.stream;
  bool _channelBound = false;

  bool _coreOnline = false;
  bool get coreOnline => _coreOnline;

  void _emitEvent(Map<String, dynamic> evt) {
    if (!_disposed && !_eventCtrl.isClosed) {
      _eventCtrl.add(evt);
    }
  }

  void _emitDeepLink(String uri) {
    if (!_disposed && !_deepLinkCtrl.isClosed) {
      _deepLinkCtrl.add(uri);
    }
  }

  Map<String, dynamic> _decodeJsonMap(String raw) {
    if (raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }

  void bindNativeCallbacks() {
    if (_channelBound || !Platform.isAndroid) return;
    _channelBound = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink' && call.arguments is String) {
        final link = (call.arguments as String).trim();
        if (link.isNotEmpty) _emitDeepLink(link);
      }
    });
  }

  static Future<String?> getInitialDeepLink() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getInitialDeepLink');
    } catch (_) {
      return null;
    }
  }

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

  Future<bool> startDaemon() {
    if (_disposed) return Future.value(false);
    final pending = _startingFuture;
    if (pending != null) return pending;
    final f = _startDaemonImpl().whenComplete(() => _startingFuture = null);
    _startingFuture = f;
    return f;
  }

  Future<bool> _startDaemonImpl() async {
    if (await _checkHealth(timeoutMs: 250)) {
      _coreOnline = true;
      _connectWs();
      return true;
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
            _emitEvent({'type': 'setup_log', 'line': '[core] ${line.trim()}'});
          }, onError: (_) {});
          unawaited(_daemon!.exitCode.then((code) {
            if (_disposed) return;
            _coreOnline = false;
            _emitEvent({'type': 'setup_log', 'line': '[core] daemon exited ($code)'});
          }));
        }
      } catch (e) {
        _emitEvent({'type': 'error', 'message': '启动核心守护进程失败: $e'});
      }
    }

    for (var i = 0; i < 75; i++) {
      if (_disposed) return false;
      if (await _checkHealth(timeoutMs: 220)) {
        _coreOnline = true;
        _connectWs();
        return true;
      }
      await Future.delayed(const Duration(milliseconds: 35));
    }
    _emitEvent({'type': 'error', 'message': 'agy-core 未能在 :18421 端口响应'});
    return false;
  }

  Future<bool> ensureConnected() async {
    if (_disposed) return false;
    if (await _checkHealth(timeoutMs: 500)) {
      _coreOnline = true;
      if (_ws == null) _connectWs();
      return true;
    }
    _coreOnline = false;
    return startDaemon();
  }

  Future<bool> _checkHealth({int timeoutMs = 450}) async {
    if (_disposed) return false;
    try {
      final res = await _http
          .get(Uri.parse('$baseUrl/api/health'))
          .timeout(Duration(milliseconds: timeoutMs));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  void _connectWs() {
    if (_disposed) return;
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = null;
    try {
      _wsSub?.cancel();
      _ws?.sink.close();
    } catch (_) {}
    _wsSub = null;
    _ws = null;

    try {
      final ch = WebSocketChannel.connect(Uri.parse(wsUrl));
      _ws = ch;
      _wsSub = ch.stream.listen(
        (raw) {
          _wsBackoffSec = 1;
          final decoded = _decodeJsonMap(raw.toString());
          if (decoded.isNotEmpty) {
            _emitEvent(decoded);
          }
        },
        onDone: () {
          if (identical(_ws, ch)) {
            _ws = null;
            _scheduleWsReconnect();
          }
        },
        onError: (_) {
          if (identical(_ws, ch)) {
            _ws = null;
            _scheduleWsReconnect();
          }
        },
        cancelOnError: true,
      );
    } catch (_) {
      _ws = null;
      _scheduleWsReconnect();
    }
  }

  void _scheduleWsReconnect() {
    if (_disposed) return;
    if (_wsReconnectTimer?.isActive == true) return;
    final wait = _wsBackoffSec;
    _wsBackoffSec = (_wsBackoffSec * 2).clamp(1, 8);
    _wsReconnectTimer = Timer(Duration(seconds: wait), () async {
      if (_disposed) return;
      if (await _checkHealth(timeoutMs: 600)) {
        _coreOnline = true;
        _connectWs();
      } else {
        await startDaemon();
      }
    });
  }

  Future<EnvStatus> getStatus() async {
    final res = await _http
        .get(Uri.parse('$baseUrl/api/status'))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('状态接口 HTTP ${res.statusCode}');
    }
    return EnvStatus.fromJson(_decodeJsonMap(res.body));
  }

  Future<QuotaResponse> getQuota() async {
    try {
      final res = await _http
          .get(Uri.parse('$baseUrl/api/quota'))
          .timeout(const Duration(seconds: 35));
      final body = _decodeJsonMap(res.body);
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
    await _http
        .post(
          Uri.parse('$baseUrl/api/rootfs/bootstrap'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'tarball_url': tarballUrl}),
        )
        .timeout(const Duration(seconds: 25));
  }

  Future<void> mountChroot() async {
    final res = await _http
        .post(Uri.parse('$baseUrl/api/chroot/mount'))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<void> execInChroot(String cmd) async {
    await _http
        .post(
          Uri.parse('$baseUrl/api/chroot/exec'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'cmd': cmd}),
        )
        .timeout(const Duration(seconds: 25));
  }

  Future<void> startGoogleLogin() async {
    final res = await _http
        .post(Uri.parse('$baseUrl/api/auth/start'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 202 && res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<void> submitGoogleAuthCode(String code) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/auth/submit'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'code': code}),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<SessionMeta> startSession({
    required String workspace,
    bool skipPermissions = false,
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/session/start'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'workspace': workspace,
            'skip_permissions': skipPermissions,
          }),
        )
        .timeout(const Duration(seconds: 30));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '启动 ACP 会话失败');
    }
    return SessionMeta.fromJson(
      (body['meta'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<SessionMeta?> getSessionMeta() async {
    final res = await _http
        .get(Uri.parse('$baseUrl/api/session/meta'))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) return null;
    final body = _decodeJsonMap(res.body);
    return SessionMeta.fromJson(
      (body['meta'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<List<SessionSummary>> listSessions() async {
    final res = await _http
        .get(Uri.parse('$baseUrl/api/sessions'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return const [];
    final body = _decodeJsonMap(res.body);
    return (body['sessions'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(SessionSummary.fromJson)
        .toList();
  }

  Future<SessionMeta> newSession({String? workspace}) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/session/new'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'workspace': workspace}),
        )
        .timeout(const Duration(seconds: 30));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '创建新对话失败');
    }
    return SessionMeta.fromJson(
      (body['meta'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<SessionLoadSnapshot> loadSession(String sessionId, {String? cwd}) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/session/load'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'session_id': sessionId, 'cwd': cwd}),
        )
        .timeout(const Duration(seconds: 45));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '加载历史对话失败');
    }
    return SessionLoadSnapshot.fromJson(body);
  }

  Future<SessionMeta> setModel(String modelId) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/session/model'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'model_id': modelId}),
        )
        .timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '切换模型失败');
    }
    return SessionMeta.fromJson(
      (body['meta'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<SessionMeta> setMode(String modeId) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/session/mode'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'mode_id': modeId}),
        )
        .timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '切换执行模式失败');
    }
    return SessionMeta.fromJson(
      (body['meta'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<OrchestratorConfig> getOrchestratorConfig() async {
    final res = await _http
        .get(Uri.parse('$baseUrl/api/orchestrator'))
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '读取 Orchestrator 配置失败');
    }
    return OrchestratorConfig.fromJson(body);
  }

  Future<OrchestratorConfig> setOrchestratorConfig(OrchestratorConfig cfg) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/orchestrator'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(cfg.toJson()),
        )
        .timeout(const Duration(seconds: 10));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '保存 Orchestrator 配置失败');
    }
    return OrchestratorConfig.fromJson(body);
  }

  Future<void> sendPrompt(
    String text, {
    List<AttachmentPayload> attachments = const [],
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/session/prompt'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'text': text,
            'attachments': attachments.map((a) => a.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 202 && res.statusCode != 200) {
      throw Exception(res.body);
    }
  }

  Future<void> respondPermission(dynamic rpcId, String? optionId) async {
    await _http
        .post(
          Uri.parse('$baseUrl/api/session/permission'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'rpc_id': rpcId, 'option_id': optionId}),
        )
        .timeout(const Duration(seconds: 12));
  }

  Future<void> cancelTurn() async {
    await _http
        .post(Uri.parse('$baseUrl/api/session/cancel'))
        .timeout(const Duration(seconds: 12));
  }

  // --- Customizations, Plugins, Marketplace & Sidecar APIs ---

  Future<CustomizationsData> getCustomizations({String? workspace}) async {
    final uri = Uri.parse('$baseUrl/api/customizations').replace(
      queryParameters: (workspace != null && workspace.isNotEmpty)
          ? {'workspace': workspace}
          : null,
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 25));
    return CustomizationsData.fromJson(_decodeJsonMap(res.body));
  }

  Future<List<MarketplacePlugin>> getMarketplace({bool refresh = false}) async {
    final uri = Uri.parse('$baseUrl/api/marketplace').replace(
      queryParameters: refresh ? {'refresh': 'true'} : null,
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 25));
    final body = _decodeJsonMap(res.body);
    return (body['plugins'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(MarketplacePlugin.fromJson)
        .toList();
  }

  Future<String> installPlugin(String target) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/plugins/install'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'target': target}),
        )
        .timeout(const Duration(seconds: 90));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '安装插件失败');
    }
    return (body['output'] ?? '').toString();
  }

  Future<String> uninstallPlugin(String name) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/plugins/uninstall'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': name}),
        )
        .timeout(const Duration(seconds: 45));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '卸载插件失败');
    }
    return (body['output'] ?? '').toString();
  }

  Future<void> togglePlugin(String dir, bool enabled) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/plugins/toggle'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'dir': dir, 'enabled': enabled}),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '切换插件状态失败');
    }
  }

  Future<String> createPlugin({
    required String name,
    String displayName = '',
    String description = '',
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/plugins/create'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'name': name,
            'display_name': displayName,
            'description': description,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '创建插件失败');
    }
    return (body['path'] ?? '').toString();
  }

  Future<void> updatePluginEnv({
    required String pluginPath,
    required String serverKey,
    required Map<String, String> env,
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/plugins/env'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'plugin_path': pluginPath,
            'server_key': serverKey,
            'env': env,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '保存凭据失败');
    }
  }

  Future<String> importPlugins({String? source}) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/plugins/import'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'source': source}),
        )
        .timeout(const Duration(seconds: 35));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '导入插件失败');
    }
    return (body['output'] ?? '').toString();
  }

  Future<void> addMcpServer({
    required String name,
    String command = '',
    List<String> args = const [],
    String url = '',
    Map<String, String> env = const {},
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/mcp/add'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'name': name,
            'command': command,
            'args': args,
            'url': url,
            'env': env,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '添加 MCP 服务器失败');
    }
  }

  Future<void> removeMcpServer(String name) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/mcp/remove'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': name}),
        )
        .timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '移除 MCP 服务器失败');
    }
  }

  Future<void> toggleMcpServer(String name, bool enabled) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/mcp/toggle'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'name': name, 'enabled': enabled}),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '切换 MCP 服务器状态失败');
    }
  }

  Future<String> startSidecar({
    required String sidecarId,
    required String sidecarDir,
    String viewPath = '/',
    String? sessionId,
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/sidecar/start'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'sidecar_id': sidecarId,
            'sidecar_dir': sidecarDir,
            'view_path': viewPath,
            if (sessionId != null) 'session_id': sessionId,
          }),
        )
        .timeout(const Duration(seconds: 25));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '启动 Sidecar 失败');
    }
    return (body['url'] ?? '').toString();
  }

  // --- MCP Apps Host APIs ---

  Future<List<McpAppTool>> discoverMcpApps({String? workspace}) async {
    final uri = Uri.parse('$baseUrl/api/mcp-apps/discover').replace(
      queryParameters: (workspace != null && workspace.isNotEmpty)
          ? {'workspace': workspace}
          : null,
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 30));
    final body = _decodeJsonMap(res.body);
    return (body['apps'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(McpAppTool.fromJson)
        .toList();
  }

  Future<McpAppResourceContent> readMcpAppResource(
    String serverKey,
    String resourceUri,
  ) async {
    final uri = Uri.parse('$baseUrl/api/mcp-apps/resource').replace(
      queryParameters: {'server_key': serverKey, 'uri': resourceUri},
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 20));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '加载 ui:// 资源失败');
    }
    return McpAppResourceContent.fromJson(body);
  }

  Future<Map<String, dynamic>> callMcpAppRpc(
    String serverKey,
    String method,
    Map<String, dynamic> params,
  ) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/mcp-apps/rpc'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'server_key': serverKey,
            'method': method,
            'params': params,
          }),
        )
        .timeout(const Duration(seconds: 35));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'MCP RPC 失败');
    }
    final result = body['result'];
    return result is Map<String, dynamic> ? result : {'value': result};
  }

  Future<void> restartMcpAppServer(String serverKey) async {
    await _http
        .post(
          Uri.parse('$baseUrl/api/mcp-apps/restart'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'server_key': serverKey}),
        )
        .timeout(const Duration(seconds: 20));
  }

  Future<String> registerOpaqueFile(String path) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/mcp-apps/register-file'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'path': path}),
        )
        .timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    return (body['resource_uri'] ?? '').toString();
  }

  // --- Workspace & Side Panel APIs ---

  Future<List<WorkspaceFileEntry>> listWorkspaceFiles({
    String? dir,
    String query = '',
  }) async {
    final params = <String, String>{};
    if (dir != null && dir.isNotEmpty) params['dir'] = dir;
    if (query.isNotEmpty) params['query'] = query;
    final uri = Uri.parse('$baseUrl/api/workspace/files').replace(
      queryParameters: params.isEmpty ? null : params,
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    return (body['entries'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(WorkspaceFileEntry.fromJson)
        .toList();
  }

  Future<WorkspaceFileContent> readWorkspaceFile(String path) async {
    final uri = Uri.parse('$baseUrl/api/workspace/file').replace(
      queryParameters: {'path': path},
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? '读取文件失败');
    }
    return WorkspaceFileContent.fromJson(body);
  }

  Future<void> writeWorkspaceFile(
    String path,
    String content, {
    bool isBase64 = false,
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/workspace/file'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'path': path,
            'content': content,
            'is_base64': isBase64,
          }),
        )
        .timeout(const Duration(seconds: 20));
    final body = _decodeJsonMap(res.body);
    if (res.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? '写入文件失败');
    }
  }

  Future<GitReviewData> getGitReview({String? workspace}) async {
    final uri = Uri.parse('$baseUrl/api/workspace/git-review').replace(
      queryParameters: (workspace != null && workspace.isNotEmpty)
          ? {'workspace': workspace}
          : null,
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 15));
    return GitReviewData.fromJson(_decodeJsonMap(res.body));
  }

  Future<List<ArtifactItem>> listArtifacts({String? sessionId}) async {
    final uri = Uri.parse('$baseUrl/api/workspace/artifacts').replace(
      queryParameters: (sessionId != null && sessionId.isNotEmpty)
          ? {'session_id': sessionId}
          : null,
    );
    final res = await _http.get(uri).timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    return (body['artifacts'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(ArtifactItem.fromJson)
        .toList();
  }

  Future<List<ProjectInfo>> listProjects() async {
    final res = await _http
        .get(Uri.parse('$baseUrl/api/workspace/projects'))
        .timeout(const Duration(seconds: 15));
    final body = _decodeJsonMap(res.body);
    return (body['projects'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(ProjectInfo.fromJson)
        .toList();
  }

  Future<({bool ok, int exitCode, String output})> runTerminalCommand(
    String cmd, {
    String? cwd,
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/api/terminal/run'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'cmd': cmd,
            if (cwd != null && cwd.isNotEmpty) 'cwd': cwd,
          }),
        )
        .timeout(const Duration(seconds: 35));
    final body = _decodeJsonMap(res.body);
    return (
      ok: body['ok'] == true,
      exitCode: (body['exit_code'] is num)
          ? (body['exit_code'] as num).toInt()
          : -1,
      output: (body['output'] ?? '').toString(),
    );
  }

  void dispose() {
    _disposed = true;
    _coreOnline = false;
    _wsReconnectTimer?.cancel();
    _wsReconnectTimer = null;
    try {
      _wsSub?.cancel();
      _ws?.sink.close();
    } catch (_) {}
    _wsSub = null;
    _ws = null;
    try {
      _http.close();
    } catch (_) {}
    // Intentionally keep libagy_core.so running so returning to the app
    // reconnects to the existing ACP session immediately without restarting.
    _eventCtrl.close();
    _deepLinkCtrl.close();
  }
}
