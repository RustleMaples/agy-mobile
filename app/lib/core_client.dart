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
        name: (j['name'] ?? 'Allow').toString(),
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
        content: (j['content'] ?? '').toString(),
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

  const AttachmentPayload({
    required this.name,
    required this.mimeType,
    required this.base64Data,
    required this.isImage,
    this.isBinary = false,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'mime_type': mimeType,
        'base64_data': base64Data,
        'is_image': isImage,
        'is_binary': isBinary,
      };
}

class QuotaItem {
  final String group;
  final String limitName;
  final String remaining;
  final double? percent;
  final String resetAt;

  const QuotaItem({
    required this.group,
    required this.limitName,
    required this.remaining,
    required this.percent,
    required this.resetAt,
  });

  factory QuotaItem.fromJson(Map<String, dynamic> j) => QuotaItem(
        group: (j['group'] ?? '').toString(),
        limitName: (j['limit_name'] ?? '').toString(),
        remaining: (j['remaining'] ?? '').toString(),
        percent: (j['percent'] is num) ? (j['percent'] as num).toDouble() : null,
        resetAt: (j['reset_at'] ?? '').toString(),
      );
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
        title: (j['title'] ?? 'Untitled').toString(),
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

  Future<void> startDaemon() async {
    if (await _checkHealth()) {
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
        _eventCtrl.add({'type': 'error', 'message': 'Failed to spawn libagy_core.so: $e'});
      }
    }

    for (var i = 0; i < 20; i++) {
      if (await _checkHealth()) {
        _coreOnline = true;
        _connectWs();
        return;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
    _eventCtrl.add({'type': 'error', 'message': 'agy-core daemon did not start on :18421'});
  }

  Future<bool> _checkHealth() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/health'))
          .timeout(const Duration(milliseconds: 500));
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
      throw Exception('Status HTTP ${res.statusCode}');
    }
    return EnvStatus.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<List<QuotaItem>> getQuota() async {
    final res = await http
        .get(Uri.parse('$baseUrl/api/quota'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) return const [];
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (body['items'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(QuotaItem.fromJson)
        .toList();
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
      throw Exception(body['error'] ?? 'Failed to start session');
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
      throw Exception(body['error'] ?? 'Failed to create new session');
    }
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<SessionMeta> loadSession(String sessionId, {String? cwd}) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/load'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'session_id': sessionId, 'cwd': cwd}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? 'Failed to load session');
    }
    return SessionMeta.fromJson(body['meta'] as Map<String, dynamic>);
  }

  Future<SessionMeta> setModel(String modelId) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/session/model'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'model_id': modelId}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception(body['error'] ?? 'Failed to set model');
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
      throw Exception(body['error'] ?? 'Failed to set mode');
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
