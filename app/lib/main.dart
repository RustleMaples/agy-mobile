import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core_client.dart';
import 'models/chat_models.dart';
import 'pages/settings_page.dart';
import 'theme/prism_theme.dart';
import 'widgets/auxiliary_pane.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/context_vial.dart';
import 'widgets/desktop_sidebar.dart';
import 'widgets/periodic_model_picker.dart';
import 'widgets/step_tracker_bar.dart';
import 'widgets/studio_home.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AgyMobileApp());
}

class AgyMobileApp extends StatefulWidget {
  const AgyMobileApp({super.key});

  @override
  State<AgyMobileApp> createState() => _AgyMobileAppState();
}

class _AgyMobileAppState extends State<AgyMobileApp> {
  PrismThemeId _themeId = PrismThemeId.auto;
  AppFont _appFont = AppFont.googleSansFlex;

  @override
  void initState() {
    super.initState();
    _loadAppearance();
  }

  Future<void> _loadAppearance() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString('prism_theme');
    final f = prefs.getString('app_font');
    if (!mounted) return;
    setState(() {
      if (t != null) {
        _themeId = PrismThemeId.values.firstWhere(
          (e) => e.name == t,
          orElse: () => PrismThemeId.auto,
        );
      }
      if (f != null) {
        _appFont = AppFont.values.firstWhere(
          (e) => e.name == f,
          orElse: () => AppFont.googleSansFlex,
        );
      }
    });
  }

  Future<void> _setTheme(PrismThemeId id) async {
    setState(() => _themeId = id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('prism_theme', id.name);
  }

  Future<void> _setFont(AppFont f) async {
    setState(() => _appFont = f);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_font', f.name);
  }

  @override
  Widget build(BuildContext context) {
    final lightPalette = PrismPalette.resolve(
      _themeId == PrismThemeId.auto ? PrismThemeId.daylightCrystal : _themeId,
      Brightness.light,
    );
    final darkPalette = PrismPalette.resolve(
      _themeId == PrismThemeId.auto ? PrismThemeId.obsidianDark : _themeId,
      Brightness.dark,
    );

    final themeMode = _themeId == PrismThemeId.auto
        ? ThemeMode.system
        : (darkPalette.brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light);

    return MaterialApp(
      title: 'AGY Mobile',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: buildPrismTheme(lightPalette, _appFont),
      darkTheme: buildPrismTheme(darkPalette, _appFont),
      home: WorkspaceShell(
        themeId: _themeId,
        appFont: _appFont,
        onThemeChanged: _setTheme,
        onFontChanged: _setFont,
      ),
    );
  }
}

class WorkspaceShell extends StatefulWidget {
  final PrismThemeId themeId;
  final AppFont appFont;
  final ValueChanged<PrismThemeId> onThemeChanged;
  final ValueChanged<AppFont> onFontChanged;

  const WorkspaceShell({
    super.key,
    required this.themeId,
    required this.appFont,
    required this.onThemeChanged,
    required this.onFontChanged,
  });

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  final _client = CoreClient();
  final _promptCtrl = TextEditingController();
  final _promptFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  final ValueNotifier<int> _auxRevision = ValueNotifier<int>(0);

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _flushTimer;
  Timer? _phaseTicker;

  final StringBuffer _pendingTextBuf = StringBuffer();
  final StringBuffer _pendingThoughtBuf = StringBuffer();

  EnvStatus _status = const EnvStatus();
  SessionMeta _meta = const SessionMeta();
  List<SessionSummary> _sessions = const [];
  List<PlanStep> _plan = const [];
  List<QuotaItem> _quota = const [];
  final List<ChatMessage> _messages = [];
  final List<PendingAttachment> _attachments = [];
  final List<ActiveScheduleTimer> _activeTimers = [];
  final List<String> _logs = [];

  PendingPermission? _pendingPermission;
  String? _loginUrl;
  String _workspace = '/sdcard';
  String? _savedModel;
  String? _savedMode;
  String? _currentSessionTitle;
  String? _quotaError;
  bool _skipPermissions = false;

  bool _isStreaming = false;
  bool _loadingSessions = false;
  bool _loadingHistory = false;
  bool _loadingQuota = false;
  bool _sidebarCollapsed = false;
  bool _showAuxPane = false;
  bool _showMascots = true;
  bool _showSlashMenu = false;

  DateTime? _phaseStartedAt;
  String _activePhaseLabel = '';
  Duration _phaseElapsed = Duration.zero;

  int? _usageUsed;
  int? _usageSize;
  int? _hiddenHistoryCount;

  @override
  void initState() {
    super.initState();
    _promptCtrl.addListener(_onPromptChanged);
    _promptFocus.addListener(() {
      if (mounted) setState(() {});
    });
    _init();
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    _phaseTicker?.cancel();
    for (final t in _activeTimers) {
      t.timer.cancel();
    }
    _sub?.cancel();
    _promptCtrl.dispose();
    _promptFocus.dispose();
    _scrollCtrl.dispose();
    _auxRevision.dispose();
    _client.dispose();
    super.dispose();
  }

  void _notifyAux() {
    _auxRevision.value++;
  }

  void _onPromptChanged() {
    final text = _promptCtrl.text;
    final shouldShow = text.startsWith('/') && !text.contains(' ');
    if (shouldShow != _showSlashMenu) {
      setState(() => _showSlashMenu = shouldShow);
    }
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _workspace = prefs.getString('workspace') ?? '/sdcard';
    _skipPermissions = prefs.getBool('skip_permissions') ?? false;
    _savedModel = prefs.getString('saved_model');
    _savedMode = prefs.getString('saved_mode');
    _sidebarCollapsed = prefs.getBool('sidebar_collapsed') ?? false;
    _showMascots = prefs.getBool('show_mascots') ?? true;

    _sub = _client.events.listen(_handleEvent);
    await _client.startDaemon();
    await _refreshStatus();

    if (_status.sessionActive) {
      final meta = await _client.getSessionMeta();
      if (meta != null && mounted) {
        setState(() => _meta = meta);
        await _refreshSessions();
        unawaited(_refreshQuota());
      }
    } else if (_status.agyInstalled) {
      await _startAcpSession(silent: true);
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final st = await _client.getStatus();
      if (!mounted) return;
      setState(() => _status = st);
    } catch (e) {
      _appendLog('[status error] $e');
    }
  }

  Future<void> _refreshSessions() async {
    if (_loadingSessions) return;
    setState(() => _loadingSessions = true);
    try {
      final list = await _client.listSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (e) {
      _appendLog('[sessions error] $e');
    } finally {
      if (mounted) setState(() => _loadingSessions = false);
    }
  }

  Future<void> _refreshQuota() async {
    if (_loadingQuota) return;
    setState(() {
      _loadingQuota = true;
      _quotaError = null;
    });
    _notifyAux();
    try {
      final res = await _client.getQuota();
      if (!mounted) return;
      setState(() {
        if (res.items.isNotEmpty) {
          _quota = res.items;
          _quotaError = null;
        } else {
          _quotaError = res.error ?? '未能解析到配额信息';
        }
      });
    } catch (e) {
      if (mounted) setState(() => _quotaError = '配额查询失败: $e');
      _appendLog('[quota error] $e');
    } finally {
      if (mounted) {
        setState(() => _loadingQuota = false);
        _notifyAux();
      }
    }
  }

  Future<void> _startAcpSession({bool silent = false}) async {
    try {
      final meta = await _client.startSession(
        workspace: _workspace,
        skipPermissions: _skipPermissions,
      );
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _messages.clear();
        _plan = const [];
        _hiddenHistoryCount = null;
        _currentSessionTitle = null;
      });
      _notifyAux();
      await _applySavedModelAndMode(meta);
      await _refreshStatus();
      await _refreshSessions();
      unawaited(_refreshQuota());
    } catch (e) {
      _appendLog('[start session failed] $e');
      if (!silent && mounted) {
        _showSnack('启动 ACP 失败: $e');
      }
    }
  }

  Future<void> _applySavedModelAndMode(SessionMeta meta) async {
    if (_savedModel != null &&
        _savedModel!.isNotEmpty &&
        meta.models.any((m) => m.id == _savedModel) &&
        meta.currentModel != _savedModel) {
      try {
        final updated = await _client.setModel(_savedModel!);
        if (mounted) setState(() => _meta = updated);
      } catch (_) {}
    }
    if (_savedMode != null &&
        _savedMode!.isNotEmpty &&
        meta.modes.any((m) => m.id == _savedMode) &&
        meta.currentMode != _savedMode) {
      try {
        final updated = await _client.setMode(_savedMode!);
        if (mounted) setState(() => _meta = updated);
      } catch (_) {}
    }
  }

  Future<void> _newConversation() async {
    if (!_status.sessionActive) {
      await _startAcpSession();
      return;
    }
    try {
      final meta = await _client.newSession(workspace: _workspace);
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _messages.clear();
        _plan = const [];
        _hiddenHistoryCount = null;
        _pendingPermission = null;
        _currentSessionTitle = null;
        _usageUsed = null;
        _usageSize = null;
      });
      _notifyAux();
      await _refreshSessions();
    } catch (e) {
      _showSnack('新建对话失败: $e');
    }
  }

  Future<void> _loadConversation(SessionSummary summary) async {
    if (_loadingHistory) return;
    setState(() => _loadingHistory = true);
    try {
      final snap = await _client.loadSession(
        summary.sessionId,
        cwd: summary.cwd.isNotEmpty ? summary.cwd : _workspace,
      );
      if (!mounted) return;
      final converted = snap.messages.asMap().entries.map((entry) {
        final i = entry.key;
        final m = entry.value;
        return ChatMessage(
          id: 'hist_${summary.sessionId}_$i',
          role: m.role,
          text: m.text,
          thought: m.thought,
          imageCount: m.imageCount,
          toolCalls: m.toolCalls
              .map((t) => ToolCallItem(
                    id: t.id,
                    title: t.title,
                    status: t.status,
                    kind: t.kind,
                    rawInputPreview: t.rawInputPreview,
                    rawOutputPreview: t.rawOutputPreview,
                  ))
              .toList(),
        );
      }).toList();

      setState(() {
        _meta = snap.meta;
        if (snap.meta.workspace.isNotEmpty) {
          _workspace = snap.meta.workspace;
        }
        _currentSessionTitle =
            summary.title.isNotEmpty ? summary.title : null;
        _messages
          ..clear()
          ..addAll(converted);
        _plan = snap.plan;
        _usageUsed = snap.usageUsed;
        _usageSize = snap.usageSize;
        _hiddenHistoryCount = snap.totalMessages > converted.length
            ? snap.totalMessages - converted.length
            : null;
        _isStreaming = false;
        _pendingPermission = null;
      });
      _stopPhaseTimer();
      _notifyAux();
      _scrollToBottom();
    } catch (e) {
      _showSnack('加载历史记录失败: $e');
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _startPhase(String label, {bool resetIfSame = false}) {
    if (!resetIfSame &&
        _activePhaseLabel == label &&
        _phaseStartedAt != null) {
      return;
    }
    _activePhaseLabel = label;
    _phaseStartedAt = DateTime.now();
    _phaseElapsed = Duration.zero;
    _phaseTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_isStreaming || _phaseStartedAt == null) return;
      setState(() {
        _phaseElapsed = DateTime.now().difference(_phaseStartedAt!);
      });
    });
  }

  void _stopPhaseTimer() {
    _phaseTicker?.cancel();
    _phaseTicker = null;
    _phaseStartedAt = null;
    _phaseElapsed = Duration.zero;
    _activePhaseLabel = '';
  }

  String _toolPhaseLabel(String title, String? kind) {
    final k = (kind ?? '').toLowerCase();
    final t = title.toLowerCase();
    if (k.contains('bash') ||
        k.contains('exec') ||
        t.contains('command') ||
        t.contains('run')) {
      return '正在运行命令: $title';
    }
    if (k.contains('read') || t.contains('read') || t.contains('view')) {
      return '正在读取文件: $title';
    }
    if (k.contains('edit') ||
        k.contains('write') ||
        t.contains('edit') ||
        t.contains('write')) {
      return '正在编辑文件: $title';
    }
    if (k.contains('search') || t.contains('search') || t.contains('grep')) {
      return '正在搜索代码: $title';
    }
    return '正在调用工具: $title';
  }

  void _handleEvent(Map<String, dynamic> evt) {
    if (!mounted) return;
    final type = evt['type']?.toString() ?? '';
    switch (type) {
      case 'status_changed':
        setState(() {
          _status = EnvStatus.fromJson(
              (evt['status'] as Map<String, dynamic>?) ?? const {});
        });
        break;
      case 'setup_log':
        _appendLog((evt['line'] ?? '').toString());
        break;
      case 'login_url':
        setState(() => _loginUrl = evt['url']?.toString());
        break;
      case 'session_started':
        setState(() {
          _meta = SessionMeta.fromJson(
              (evt['meta'] as Map<String, dynamic>?) ?? const {});
        });
        _notifyAux();
        break;
      case 'session_info_update':
        final nextTitle = (evt['title'] ?? '').toString().trim();
        if (nextTitle.isNotEmpty) {
          setState(() => _currentSessionTitle = nextTitle);
          _refreshSessions();
        }
        break;
      case 'user_text_chunk':
        _flushStreamBuffers();
        final text = (evt['text'] ?? '').toString();
        setState(() {
          if (_messages.isNotEmpty && _messages.last.role == 'user') {
            _messages.last.text += text;
          } else {
            _messages.add(ChatMessage(
              id: 'u_${DateTime.now().microsecondsSinceEpoch}',
              role: 'user',
              text: text,
            ));
          }
        });
        break;
      case 'user_image_chunk':
        _flushStreamBuffers();
        final b64 = (evt['data'] ?? '').toString();
        if (b64.isNotEmpty) {
          try {
            final bytes = base64Decode(b64);
            setState(() {
              if (_messages.isEmpty || _messages.last.role != 'user') {
                _messages.add(ChatMessage(
                  id: 'u_${DateTime.now().microsecondsSinceEpoch}',
                  role: 'user',
                ));
              }
              _messages.last.images.add(bytes);
            });
          } catch (_) {}
        }
        break;
      case 'agent_text_chunk':
        _startPhase('正在生成回复…');
        _pendingTextBuf.write((evt['text'] ?? '').toString());
        _scheduleFlush();
        break;
      case 'agent_thought_chunk':
        _startPhase('正在深度思考…');
        _pendingThoughtBuf.write((evt['text'] ?? '').toString());
        _scheduleFlush();
        break;
      case 'tool_call':
        _flushStreamBuffers();
        _handleToolCallEvent(evt);
        break;
      case 'plan_update':
        final steps = (evt['steps'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PlanStep.fromJson)
            .toList();
        setState(() => _plan = steps);
        _notifyAux();
        break;
      case 'usage_update':
        setState(() {
          if (evt['used'] is num) _usageUsed = (evt['used'] as num).toInt();
          if (evt['size'] is num) _usageSize = (evt['size'] as num).toInt();
        });
        _notifyAux();
        break;
      case 'permission_request':
        setState(() {
          _pendingPermission = PendingPermission(
            rpcId: evt['rpc_id'],
            title: (evt['title'] ?? '请求工具执行权限').toString(),
            options: (evt['options'] as List? ?? const []),
          );
        });
        break;
      case 'turn_complete':
        _flushStreamBuffers();
        _stopPhaseTimer();
        setState(() {
          _isStreaming = false;
          if (_messages.isNotEmpty && _messages.last.role == 'agent') {
            _messages.last.isStreaming = false;
          }
        });
        _notifyAux();
        _refreshSessions();
        break;
      case 'error':
        _flushStreamBuffers();
        _stopPhaseTimer();
        final msg = (evt['message'] ?? '未知错误').toString();
        _appendLog('[error] $msg');
        setState(() => _isStreaming = false);
        _showSnack(msg);
        break;
    }
  }

  void _scheduleFlush() {
    if (_flushTimer?.isActive == true) return;
    _flushTimer = Timer(const Duration(milliseconds: 80), _flushStreamBuffers);
  }

  void _flushStreamBuffers() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_pendingTextBuf.isEmpty && _pendingThoughtBuf.isEmpty) return;

    final addText = _pendingTextBuf.toString();
    final addThought = _pendingThoughtBuf.toString();
    _pendingTextBuf.clear();
    _pendingThoughtBuf.clear();

    if (!mounted) return;
    setState(() {
      _isStreaming = true;
      if (_messages.isEmpty || _messages.last.role != 'agent') {
        _messages.add(ChatMessage(
          id: 'a_${DateTime.now().microsecondsSinceEpoch}',
          role: 'agent',
          isStreaming: true,
        ));
      }
      final last = _messages.last;
      last.isStreaming = true;
      if (addText.isNotEmpty) last.text += addText;
      if (addThought.isNotEmpty) last.thought += addThought;
    });
  }

  void _handleToolCallEvent(Map<String, dynamic> evt) {
    final id = (evt['id'] ?? 'tool').toString();
    final title = (evt['title'] ?? '工具调用').toString();
    final status = (evt['status'] ?? 'in_progress').toString();
    final kind = evt['kind']?.toString();
    final rawIn = evt['raw_input']?.toString();
    final rawOut = evt['raw_output']?.toString();

    final lowerStatus = status.toLowerCase();
    final isDone = lowerStatus == 'completed' ||
        lowerStatus == 'done' ||
        lowerStatus == 'success' ||
        lowerStatus == 'failed' ||
        lowerStatus == 'error' ||
        lowerStatus == 'cancelled';
    if (!isDone) {
      _startPhase(_toolPhaseLabel(title, kind), resetIfSame: false);
    }

    setState(() {
      if (_messages.isEmpty || _messages.last.role != 'agent') {
        _messages.add(ChatMessage(
          id: 'a_${DateTime.now().microsecondsSinceEpoch}',
          role: 'agent',
          isStreaming: true,
        ));
      }
      final tools = _messages.last.toolCalls;
      final idx = tools.indexWhere((t) => t.id == id);
      if (idx >= 0) {
        tools[idx].title = title;
        tools[idx].status = status;
        if (kind != null) tools[idx].kind = kind;
        if (rawIn != null) tools[idx].rawInputPreview = _clip(rawIn, 1500);
        if (rawOut != null) tools[idx].rawOutputPreview = _clip(rawOut, 1500);
      } else {
        if (!isDone) {
          _startPhase(_toolPhaseLabel(title, kind), resetIfSame: true);
        }
        tools.add(ToolCallItem(
          id: id,
          title: title,
          status: status,
          kind: kind,
          rawInputPreview: rawIn == null ? null : _clip(rawIn, 1500),
          rawOutputPreview: rawOut == null ? null : _clip(rawOut, 1500),
        ));
      }
    });
    _notifyAux();
  }

  String _clip(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max)}\n… [已截断]';

  void _appendLog(String line) {
    if (!mounted) return;
    setState(() {
      _logs.add(line);
      if (_logs.length > 250) {
        _logs.removeRange(0, _logs.length - 250);
      }
    });
  }

  Future<void> _sendPrompt([String? overrideText]) async {
    final text = (overrideText ?? _promptCtrl.text).trim();
    if (text.isEmpty && _attachments.isEmpty) return;

    if (text.startsWith('/') && overrideText == null) {
      final handled = await _handleSlashCommand(text);
      if (handled) {
        _promptCtrl.clear();
        return;
      }
    }

    if (!_status.sessionActive) {
      _showSnack('请先点击右上角「启动 ACP」或前往设置完成初始化。');
      return;
    }

    final atts = List<PendingAttachment>.from(_attachments);
    _promptCtrl.clear();

    setState(() {
      _attachments.clear();
      _showSlashMenu = false;
      _isStreaming = true;
      _messages.add(ChatMessage(
        id: 'u_${DateTime.now().microsecondsSinceEpoch}',
        role: 'user',
        text: text,
        images: atts
            .where((a) => a.isImage && a.previewBytes != null)
            .map((a) => a.previewBytes!)
            .toList(),
        imageCount: atts.where((a) => a.isImage).length,
      ));
      _messages.add(ChatMessage(
        id: 'a_${DateTime.now().microsecondsSinceEpoch}',
        role: 'agent',
        isStreaming: true,
      ));
    });
    _startPhase('正在连接模型…', resetIfSame: true);
    _notifyAux();
    _scrollToBottom();

    try {
      await _client.sendPrompt(
        text,
        attachments: atts
            .map((a) => AttachmentPayload(
                  name: a.name,
                  mimeType: a.mimeType,
                  base64Data: a.base64Data,
                  isImage: a.isImage,
                  isBinary: a.isBinary,
                ))
            .toList(),
      );
    } catch (e) {
      _stopPhaseTimer();
      if (mounted) setState(() => _isStreaming = false);
      _showSnack('发送失败: $e');
    }
  }

  Future<bool> _handleSlashCommand(String raw) async {
    final parts = raw.split(RegExp(r'\s+'));
    final cmd = parts.first.toLowerCase();
    switch (cmd) {
      case '/new':
        await _newConversation();
        return true;
      case '/clear':
        setState(() => _messages.clear());
        return true;
      case '/usage':
        _openContextQuotaSheet();
        return true;
      case '/models':
        _openModelPicker();
        return true;
      case '/plan':
        final planMode = _meta.modes
            .where((m) => m.id.toLowerCase().contains('plan'))
            .firstOrNull;
        if (planMode != null) {
          final updated = await _client.setMode(planMode.id);
          if (mounted) setState(() => _meta = updated);
          _showSnack('已切换为规划模式: ${planMode.name}');
        } else {
          _showSnack('当前会话暂不支持规划模式');
        }
        return true;
      case '/schedule':
        if (parts.length < 3) {
          _showSnack('用法: /schedule <30s|5m|1h> <提示词>');
          return true;
        }
        final dur = _parseDuration(parts[1]);
        if (dur == null) {
          _showSnack('无效时长: ${parts[1]}（请使用如 30s、5m、1h）');
          return true;
        }
        final prompt = parts.sublist(2).join(' ');
        final id = DateTime.now().microsecondsSinceEpoch.toString();
        final timer = Timer(dur, () {
          if (!mounted) return;
          setState(() => _activeTimers.removeWhere((t) => t.id == id));
          _sendPrompt(prompt);
        });
        setState(() {
          _activeTimers.add(ActiveScheduleTimer(
            id: id,
            label: '${parts[1]} · $prompt',
            prompt: prompt,
            endsAt: DateTime.now().add(dur),
            timer: timer,
          ));
        });
        _showSnack('已创建 ${parts[1]} 后执行的定时任务');
        return true;
      case '/help':
        setState(() {
          _messages.add(ChatMessage(
            id: 'help_${DateTime.now().microsecondsSinceEpoch}',
            role: 'agent',
            text:
                '### 可用斜杠命令\n\n${kSlashCommands.map((c) => '- `${c.command}` — ${c.description}').join('\n')}',
          ));
        });
        return true;
      default:
        return false; // Forward e.g. /compact to agy
    }
  }

  Duration? _parseDuration(String token) {
    final m = RegExp(r'^(\d+)([smh])$', caseSensitive: false)
        .firstMatch(token.trim());
    if (m == null) return null;
    final n = int.tryParse(m.group(1)!) ?? 0;
    if (n <= 0) return null;
    switch (m.group(2)!.toLowerCase()) {
      case 's':
        return Duration(seconds: n);
      case 'm':
        return Duration(minutes: n);
      case 'h':
        return Duration(hours: n);
      default:
        return null;
    }
  }

  Future<void> _pickAttachments() async {
    try {
      final res = await FilePicker.platform
          .pickFiles(allowMultiple: true, withData: true);
      if (res == null) return;
      for (final f in res.files) {
        final bytes =
            f.bytes ?? (f.path != null ? await File(f.path!).readAsBytes() : null);
        if (bytes == null) continue;
        final ext = (f.extension ?? '').toLowerCase();
        final isImage =
            const {'png', 'jpg', 'jpeg', 'webp', 'gif'}.contains(ext);
        final isText = const {
          'txt',
          'md',
          'json',
          'yaml',
          'yml',
          'dart',
          'rs',
          'py',
          'js',
          'ts',
          'sh',
          'xml',
          'kt',
          'css',
          'html',
          'c',
          'cpp',
          'h',
          'go',
          'toml',
        }.contains(ext);
        final mime = isImage
            ? 'image/${ext == 'jpg' ? 'jpeg' : ext}'
            : (isText ? 'text/plain' : 'application/octet-stream');
        final data = isImage || !isText
            ? base64Encode(bytes)
            : utf8.decode(bytes, allowMalformed: true);
        if (!mounted) return;
        setState(() {
          _attachments.add(PendingAttachment(
            name: f.name,
            mimeType: mime,
            base64Data: data,
            isImage: isImage,
            isBinary: !isImage && !isText,
            sizeBytes: bytes.length,
            previewBytes: isImage ? bytes : null,
          ));
        });
      }
    } catch (e) {
      _showSnack('读取附件失败: $e');
    }
  }

  void _openModelPicker() {
    showPeriodicModelPicker(
      context: context,
      meta: _meta,
      onSelectModel: (id) async {
        try {
          final updated = await _client.setModel(id);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_model', id);
          if (mounted) setState(() => _meta = updated);
        } catch (e) {
          _showSnack('切换模型失败: $e');
        }
      },
      onSelectMode: (id) async {
        try {
          final updated = await _client.setMode(id);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_mode', id);
          if (mounted) setState(() => _meta = updated);
        } catch (e) {
          _showSnack('切换模式失败: $e');
        }
      },
    );
  }

  String _activeModelName() {
    return _meta.models
            .where((m) => m.id == _meta.currentModel)
            .map((m) => m.name)
            .firstOrNull ??
        (_meta.currentModel.isNotEmpty ? _meta.currentModel : '选择模型');
  }

  Future<void> _confirmAndCompact() async {
    if (_isStreaming) {
      _showSnack('当前正在生成回复，请等待本轮完成后再压缩上下文');
      return;
    }
    if (_messages.isEmpty) {
      _showSnack('当前暂无可压缩的对话内容');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认压缩上下文？'),
        content: const Text(
          '将向当前会话发送 /compact，把较早对话归档为摘要以释放上下文空间。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认压缩'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _sendPrompt('/compact');
    }
  }

  void _openContextQuotaSheet() {
    if (_quota.isEmpty && !_loadingQuota) {
      unawaited(_refreshQuota());
    }
    showContextQuotaPopover(
      context: context,
      revision: _auxRevision,
      getUsedTokens: () => _usageUsed,
      getMaxTokens: () => _usageSize,
      getTierName: () => _meta.tierName,
      getModelName: _activeModelName,
      getModelId: () => _meta.currentModel,
      getWorkspace: () => _workspace,
      isStreaming: () => _isStreaming,
      getQuotaItems: () => _quota,
      isQuotaLoading: () => _loadingQuota,
      getQuotaError: () => _quotaError,
      onRefreshQuota: _refreshQuota,
      onCompact: _confirmAndCompact,
    );
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          client: _client,
          status: _status,
          workspace: _workspace,
          skipPermissions: _skipPermissions,
          themeId: widget.themeId,
          appFont: widget.appFont,
          showMascots: _showMascots,
          logs: _logs,
          loginUrl: _loginUrl,
          onThemeChanged: widget.onThemeChanged,
          onFontChanged: widget.onFontChanged,
          onShowMascotsChanged: (v) async {
            setState(() => _showMascots = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('show_mascots', v);
          },
          onWorkspaceChanged: (ws) async {
            if (ws.isEmpty) return;
            setState(() => _workspace = ws);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('workspace', ws);
          },
          onSkipPermissionsChanged: (v) async {
            setState(() => _skipPermissions = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('skip_permissions', v);
          },
          onRefreshStatus: _refreshStatus,
          onStartSession: () => _startAcpSession(),
        ),
      ),
    );
  }

  Future<void> _promptChangeWorkspace() async {
    final ctrl = TextEditingController(text: _workspace);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('切换工作区路径'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Chroot 内目录路径',
            hintText: '/sdcard',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('确认切换'),
          ),
        ],
      ),
    );
    if (res != null && res.isNotEmpty) {
      setState(() => _workspace = res);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('workspace', res);
      await _newConversation();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _resolveHeaderTitle() {
    if (_currentSessionTitle != null && _currentSessionTitle!.isNotEmpty) {
      return _currentSessionTitle!;
    }
    if (_meta.sessionId.isNotEmpty) {
      final matched = _sessions
          .where((s) => s.sessionId == _meta.sessionId)
          .firstOrNull;
      if (matched != null && matched.title.isNotEmpty) {
        return matched.title;
      }
      return '新对话 · ${_meta.sessionId.substring(0, _meta.sessionId.length >= 6 ? 6 : _meta.sessionId.length)}';
    }
    return 'Antigravity 工作台';
  }

  String _shortModeName(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('auto')) return '自动 auto';
    if (lower.contains('plan')) return '规划 plan';
    if (lower.contains('accept')) return '确认编辑';
    return raw.isEmpty ? '默认' : raw;
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final showSidebar = width >= 760;
    final showRightAux = width >= 960 && _showAuxPane;

    final sidebar = DesktopSidebar(
      status: _status,
      meta: _meta,
      sessions: _sessions,
      loadingSessions: _loadingSessions,
      collapsed: showSidebar ? _sidebarCollapsed : false,
      activeTimers: _activeTimers,
      onNewConversation: () {
        if (!showSidebar) Navigator.of(context).maybePop();
        _newConversation();
      },
      onRefreshSessions: _refreshSessions,
      onSelectSession: (s) {
        if (!showSidebar) Navigator.of(context).maybePop();
        _loadConversation(s);
      },
      onChangeWorkspace: _promptChangeWorkspace,
      onOpenSettings: () {
        if (!showSidebar) Navigator.of(context).maybePop();
        _openSettings();
      },
      onCancelTimer: (id) {
        setState(() {
          final idx = _activeTimers.indexWhere((t) => t.id == id);
          if (idx >= 0) {
            _activeTimers[idx].timer.cancel();
            _activeTimers.removeAt(idx);
          }
        });
      },
      onToggleCollapse: showSidebar
          ? () async {
              final next = !_sidebarCollapsed;
              setState(() => _sidebarCollapsed = next);
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('sidebar_collapsed', next);
            }
          : null,
    );

    Widget buildAuxWidget({
      required bool isFloating,
      VoidCallback? onClose,
      required VoidCallback onOpenVial,
    }) {
      final recentTools = _messages
          .where((m) => m.role == 'agent' && m.toolCalls.isNotEmpty)
          .expand((m) => m.toolCalls)
          .toList()
          .reversed
          .toList();

      return FloatingOverviewCard(
        plan: _plan,
        quotaItems: _quota,
        recentTools: recentTools,
        usageUsed: _usageUsed,
        usageSize: _usageSize,
        quotaLoading: _loadingQuota,
        quotaError: _quotaError,
        isFloating: isFloating,
        onRefreshQuota: _refreshQuota,
        onOpenVial: onOpenVial,
        onInspectTool: (t) => showToolInspectSheet(context, t),
        onClose: onClose,
      );
    }

    return Scaffold(
      drawer: showSidebar ? null : Drawer(child: sidebar),
      appBar: AppBar(
        toolbarHeight: 44,
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: !showSidebar,
        titleSpacing: showSidebar ? 14 : 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: p.borderEtched),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                _resolveHeaderTitle(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.borderEtched),
              ),
              child: Text(
                _workspace,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: p.textMuted,
                  fontSize: 10,
                ),
              ),
            ),
            if (_loadingHistory) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: p.accent,
                ),
              ),
            ],
          ],
        ),
        actions: [
          _buildTopQuotaPill(p),
          const SizedBox(width: 4),
          if (_meta.tierName.isNotEmpty && width >= 720)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 9),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.borderEtched),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final c in kPrismSpectrum)
                    Container(
                      width: 4.5,
                      height: 4.5,
                      margin: const EdgeInsets.only(right: 3),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                      ),
                    ),
                  const SizedBox(width: 2),
                  Text(
                    _meta.tierName,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          if (!_status.sessionActive)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: TextButton.icon(
                onPressed: () => _startAcpSession(),
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
                label: const Text('启动 ACP', style: TextStyle(fontSize: 12.5)),
              ),
            ),
          IconButton(
            icon: Icon(
              Icons.view_sidebar_outlined,
              size: 19,
              color: showRightAux ? p.accent : p.textSecondary,
            ),
            tooltip: '会话总览',
            onPressed: () {
              if (width >= 960) {
                setState(() => _showAuxPane = !_showAuxPane);
              } else {
                if (_quota.isEmpty && !_loadingQuota) {
                  unawaited(_refreshQuota());
                }
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  isScrollControlled: true,
                  builder: (sheetCtx) => SizedBox(
                    height: MediaQuery.of(context).size.height * 0.78,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(18),
                      ),
                      child: ListenableBuilder(
                        listenable: _auxRevision,
                        builder: (_, __) => buildAuxWidget(
                          isFloating: false,
                          onClose: () => Navigator.pop(sheetCtx),
                          onOpenVial: () {
                            Navigator.pop(sheetCtx);
                            _openContextQuotaSheet();
                          },
                        ),
                      ),
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: Icon(Icons.settings_outlined, size: 19, color: p.textSecondary),
            onPressed: _openSettings,
            tooltip: '设置与运行环境',
          ),
        ],
      ),
      body: Row(
        children: [
          if (showSidebar) ...[
            sidebar,
            VerticalDivider(width: 1, color: p.borderEtched),
          ],
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.75, -0.82),
                          radius: 1.15,
                          colors: [p.ambientGlowA, Colors.transparent],
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.85, 0.78),
                            radius: 1.05,
                            colors: [p.ambientGlowB, Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Column(
                  children: [
                    if (_hiddenHistoryCount != null && _hiddenHistoryCount! > 0)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 5,
                        ),
                        color: p.surface,
                        child: Text(
                          '仅展示最近 ${_messages.length} 条记录（已自动折叠 $_hiddenHistoryCount 条更早消息以保障流畅度）',
                          style: TextStyle(color: p.textMuted, fontSize: 11),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    Expanded(
                      child: _messages.isEmpty
                          ? StudioHome(
                              status: _status,
                              meta: _meta,
                              sessions: _sessions,
                              quotaItems: _quota,
                              quotaLoading: _loadingQuota,
                              quotaError: _quotaError,
                              workspace: _workspace,
                              usageUsed: _usageUsed,
                              usageSize: _usageSize,
                              useFlex: widget.appFont == AppFont.googleSansFlex,
                              onRefreshQuota: _refreshQuota,
                              onOpenVial: _openContextQuotaSheet,
                              onOpenModelPicker: _openModelPicker,
                              onSelectStarterPrompt: (prompt) {
                                _promptCtrl.text = prompt;
                                _promptFocus.requestFocus();
                              },
                              onOpenSettings: _openSettings,
                            )
                          : SelectionArea(
                              child: ListView.builder(
                                controller: _scrollCtrl,
                                cacheExtent: 600,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                itemCount: _messages.length,
                                itemBuilder: (ctx, i) => MessageBubble(
                                  key: ValueKey(_messages[i].id),
                                  message: _messages[i],
                                  onInspectTool: (t) =>
                                      showToolInspectSheet(context, t),
                                ),
                              ),
                            ),
                    ),
                    if (_pendingPermission != null)
                      _buildPermissionBanner(p, _pendingPermission!),
                    if (_showSlashMenu) _buildSlashMenu(p),
                    _buildComposer(p),
                  ],
                ),
                if (showRightAux)
                  Positioned(
                    top: 10,
                    right: 12,
                    bottom: 16,
                    child: buildAuxWidget(
                      isFloating: true,
                      onClose: () => setState(() => _showAuxPane = false),
                      onOpenVial: () {
                        setState(() => _showAuxPane = false);
                        _openContextQuotaSheet();
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopQuotaPill(PrismPalette p) {
    final activeItem =
        _quota.where((q) => !q.disabled && q.window == '5h').firstOrNull ??
            _quota.where((q) => !q.disabled).firstOrNull;
    final hasPct = activeItem != null && activeItem.percent != null;
    final pct = hasPct ? activeItem.percent!.clamp(0.0, 1.0) : 0.0;
    final Color dotColor = !hasPct
        ? p.textMuted
        : (pct <= 0.15
            ? p.danger
            : (pct <= 0.35 ? p.warning : p.success));
    final String label = _loadingQuota && _quota.isEmpty
        ? '查询中'
        : (hasPct
            ? '${activeItem.window == '5h' ? '5h ' : ''}${(pct * 100).round()}%'
            : '配额');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: InkWell(
        onTap: _openContextQuotaSheet,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: p.borderEtched),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_loadingQuota && _quota.isEmpty)
                SizedBox(
                  width: 9,
                  height: 9,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: p.accent,
                  ),
                )
              else
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  color: hasPct ? p.textPrimary : p.textSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionBanner(PrismPalette p, PendingPermission perm) {
    return Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 790),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.surfaceElevated,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: p.warning),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, size: 17, color: p.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      perm.title,
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final opt in perm.options)
                    if (opt is Map)
                      ElevatedButton(
                        onPressed: () {
                          final oid = opt['option_id']?.toString();
                          setState(() => _pendingPermission = null);
                          _client.respondPermission(perm.rpcId, oid);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: Text((opt['name'] ?? '允许').toString()),
                      ),
                  OutlinedButton(
                    onPressed: () {
                      setState(() => _pendingPermission = null);
                      _client.respondPermission(perm.rpcId, null);
                    },
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('拒绝'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlashMenu(PrismPalette p) {
    final q = _promptCtrl.text.toLowerCase();
    final matches =
        kSlashCommands.where((c) => c.command.startsWith(q)).toList();
    if (matches.isEmpty) return const SizedBox.shrink();

    return Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 790),
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          constraints: const BoxConstraints(maxHeight: 220),
          decoration: prismSurfaceDecoration(p, radius: 11, elevated: true),
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: matches.length,
            itemBuilder: (ctx, i) {
              final item = matches[i];
              return ListTile(
                dense: true,
                leading: Icon(item.icon, size: 17, color: p.accent),
                title: Text(
                  item.command,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  item.description,
                  style: TextStyle(color: p.textMuted, fontSize: 11.5),
                ),
                onTap: () {
                  if (item.command == '/schedule') {
                    _promptCtrl.text = '/schedule 5m ';
                    _promptCtrl.selection = TextSelection.fromPosition(
                      TextPosition(offset: _promptCtrl.text.length),
                    );
                    setState(() => _showSlashMenu = false);
                  } else if (item.command == '/compact') {
                    _promptCtrl.clear();
                    setState(() => _showSlashMenu = false);
                    _confirmAndCompact();
                  } else {
                    _promptCtrl.text = item.command;
                    _sendPrompt();
                  }
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(PrismPalette p) {
    final activeModelName = _activeModelName();
    final wideToolbar = MediaQuery.of(context).size.width >= 420;

    final prismActive = _promptFocus.hasFocus || _isStreaming;
    final outerDecoration = prismActive
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(
              colors: [
                kPrismSpectrum[0].withAlpha(_isStreaming ? 170 : 120),
                kPrismSpectrum[1].withAlpha(_isStreaming ? 170 : 120),
                kPrismSpectrum[2].withAlpha(_isStreaming ? 150 : 95),
                kPrismSpectrum[3].withAlpha(_isStreaming ? 150 : 95),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: p.accent.withAlpha(_isStreaming ? 40 : 24),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          )
        : BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: p.border,
          );

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 790),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StepTrackerBar(
                  steps: _plan,
                  isStreaming: _isStreaming,
                  activePhaseLabel: _activePhaseLabel,
                  phaseElapsed: _phaseElapsed,
                ),
                Padding(
                  padding: EdgeInsets.only(top: _showMascots ? 12 : 0),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.all(1.1),
                        decoration: outerDecoration,
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                PrismTopFilament(
                                  leftFraction: 0.08,
                                  widthFraction: 0.42,
                                  opacity: prismActive ? 0.92 : 0.45,
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 9, 10, 8),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_attachments.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 8),
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              children: _attachments
                                                  .asMap()
                                                  .entries
                                                  .map((entry) {
                                                final idx = entry.key;
                                                final att = entry.value;
                                                return Container(
                                                  margin: const EdgeInsets.only(
                                                    right: 6,
                                                  ),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 7,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: p.surfaceElevated,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    border: Border.all(
                                                        color: p.borderEtched),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      if (att.isImage &&
                                                          att.previewBytes !=
                                                              null)
                                                        ClipRRect(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(4),
                                                          child: Image.memory(
                                                            att.previewBytes!,
                                                            width: 22,
                                                            height: 22,
                                                            fit: BoxFit.cover,
                                                          ),
                                                        )
                                                      else
                                                        Icon(
                                                          att.isBinary
                                                              ? Icons
                                                                  .insert_drive_file_outlined
                                                              : Icons
                                                                  .description_outlined,
                                                          size: 15,
                                                          color: p.accent,
                                                        ),
                                                      const SizedBox(width: 6),
                                                      ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                          maxWidth: 140,
                                                        ),
                                                        child: Text(
                                                          att.name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            color:
                                                                p.textPrimary,
                                                            fontSize: 11.5,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      GestureDetector(
                                                        onTap: () => setState(
                                                          () => _attachments
                                                              .removeAt(idx),
                                                        ),
                                                        child: Icon(
                                                          Icons.close_rounded,
                                                          size: 14,
                                                          color: p.textMuted,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                              }).toList(),
                                            ),
                                          ),
                                        ),
                                      TextField(
                                        controller: _promptCtrl,
                                        focusNode: _promptFocus,
                                        minLines: 1,
                                        maxLines: 6,
                                        textInputAction:
                                            TextInputAction.newline,
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 14.5,
                                          height: 1.45,
                                        ),
                                        decoration: InputDecoration(
                                          filled: false,
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 4,
                                          ),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          hintText: _status.sessionActive
                                              ? '向 Antigravity 提问，或输入 / 呼出指令…'
                                              : '请先启动 ACP 或在设置页初始化环境…',
                                          hintStyle: TextStyle(
                                            color: p.placeholder,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          InkWell(
                                            onTap: _openModelPicker,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: Container(
                                              height: 30,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                              ),
                                              decoration: BoxDecoration(
                                                color: p.surfaceElevated,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                    color: p.borderEtched),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  MiniPeriodicKeycap(
                                                    modelId:
                                                        _meta.currentModel,
                                                    modelName: activeModelName,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                      maxWidth: 120,
                                                    ),
                                                    child: Text(
                                                      activeModelName,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: p.textPrimary,
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 2),
                                                  Icon(
                                                    Icons
                                                        .keyboard_arrow_down_rounded,
                                                    size: 15,
                                                    color: p.textMuted,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          if (_meta.modes.isNotEmpty &&
                                              wideToolbar) ...[
                                            InkWell(
                                              onTap: _openModelPicker,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: Container(
                                                height: 30,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.surfaceElevated,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                      color: p.borderEtched),
                                                ),
                                                alignment: Alignment.center,
                                                child: Text(
                                                  _shortModeName(
                                                      _meta.currentMode),
                                                  style: TextStyle(
                                                    color: p.textSecondary,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          const Spacer(),
                                          ContextRingButton(
                                            usedTokens: _usageUsed,
                                            maxTokens: _usageSize,
                                            onTap: _openContextQuotaSheet,
                                          ),
                                          IconButton(
                                            icon: Icon(
                                              Icons.bolt_rounded,
                                              size: 18,
                                              color: _showSlashMenu
                                                  ? p.accent
                                                  : p.textMuted,
                                            ),
                                            onPressed: () {
                                              if (_promptCtrl.text
                                                  .startsWith('/')) {
                                                _promptCtrl.clear();
                                                setState(() =>
                                                    _showSlashMenu = false);
                                              } else {
                                                _promptCtrl.text = '/';
                                                _promptCtrl.selection =
                                                    TextSelection.fromPosition(
                                                  const TextPosition(offset: 1),
                                                );
                                                _promptFocus.requestFocus();
                                                setState(
                                                    () => _showSlashMenu = true);
                                              }
                                            },
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: '快捷指令',
                                          ),
                                          IconButton(
                                            icon: Icon(
                                              Icons.attach_file_rounded,
                                              size: 18,
                                              color: p.textMuted,
                                            ),
                                            onPressed: _pickAttachments,
                                            visualDensity:
                                                VisualDensity.compact,
                                            tooltip: '添加图片或文件',
                                          ),
                                          const SizedBox(width: 4),
                                          GestureDetector(
                                            onTap: _isStreaming
                                                ? () {
                                                    _client.cancelTurn();
                                                    _stopPhaseTimer();
                                                    setState(() =>
                                                        _isStreaming = false);
                                                  }
                                                : () => _sendPrompt(),
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 180),
                                              curve: Curves.easeOutCubic,
                                              width: 34,
                                              height: 34,
                                              decoration: BoxDecoration(
                                                color: _isStreaming
                                                    ? p.danger
                                                    : p.sendButtonBg,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  _isStreaming ? 10 : 17,
                                                ),
                                              ),
                                              child: Icon(
                                                _isStreaming
                                                    ? Icons.stop_rounded
                                                    : Icons.arrow_upward_rounded,
                                                color: _isStreaming
                                                    ? Colors.white
                                                    : p.sendButtonFg,
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (_showMascots)
                        const Positioned(
                          top: -15,
                          right: 20,
                          child: PixelCompanions(),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
