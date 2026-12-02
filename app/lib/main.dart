import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
  AppFont _appFont = AppFont.system;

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
          orElse: () => AppFont.system,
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
        : (darkPalette.brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light);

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
  final _scrollCtrl = ScrollController();

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _flushTimer;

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
  bool _skipPermissions = false;

  bool _isStreaming = false;
  bool _loadingSessions = false;
  bool _loadingHistory = false;
  bool _loadingQuota = false;
  bool _showAuxPane = true;
  bool _showSlashMenu = false;

  int? _usageUsed;
  int? _usageSize;
  int? _hiddenHistoryCount;

  @override
  void initState() {
    super.initState();
    _promptCtrl.addListener(_onPromptChanged);
    _init();
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    for (final t in _activeTimers) {
      t.timer.cancel();
    }
    _sub?.cancel();
    _promptCtrl.dispose();
    _scrollCtrl.dispose();
    _client.dispose();
    super.dispose();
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

    _sub = _client.events.listen(_handleEvent);
    await _client.startDaemon();
    await _refreshStatus();

    if (_status.sessionActive) {
      final meta = await _client.getSessionMeta();
      if (meta != null && mounted) {
        setState(() => _meta = meta);
        await _refreshSessions();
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
    setState(() => _loadingQuota = true);
    try {
      final items = await _client.getQuota();
      if (mounted) setState(() => _quota = items);
    } catch (e) {
      _appendLog('[quota error] $e');
    } finally {
      if (mounted) setState(() => _loadingQuota = false);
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
        _hiddenHistoryCount = null;
      });
      await _applySavedModelAndMode(meta);
      await _refreshStatus();
      await _refreshSessions();
    } catch (e) {
      _appendLog('[start session failed] $e');
      if (!silent && mounted) {
        _showSnack('Failed to start ACP: $e');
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
      });
      await _refreshSessions();
    } catch (e) {
      _showSnack('New session failed: $e');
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
        _messages
          ..clear()
          ..addAll(converted);
        _plan = snap.plan;
        _usageUsed = snap.usageUsed ?? _usageUsed;
        _usageSize = snap.usageSize ?? _usageSize;
        _hiddenHistoryCount = snap.totalMessages > converted.length
            ? snap.totalMessages - converted.length
            : null;
        _isStreaming = false;
        _pendingPermission = null;
      });
      _scrollToBottom();
    } catch (e) {
      _showSnack('Load failed: $e');
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _handleEvent(Map<String, dynamic> evt) {
    if (!mounted) return;
    final type = evt['type']?.toString() ?? '';
    switch (type) {
      case 'status_changed':
        setState(() {
          _status = EnvStatus.fromJson((evt['status'] as Map<String, dynamic>?) ?? const {});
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
          _meta = SessionMeta.fromJson((evt['meta'] as Map<String, dynamic>?) ?? const {});
        });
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
      case 'agent_text_chunk':
        _pendingTextBuf.write((evt['text'] ?? '').toString());
        _scheduleFlush();
        break;
      case 'agent_thought_chunk':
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
        break;
      case 'usage_update':
        setState(() {
          if (evt['used'] is num) _usageUsed = (evt['used'] as num).toInt();
          if (evt['size'] is num) _usageSize = (evt['size'] as num).toInt();
        });
        break;
      case 'permission_request':
        setState(() {
          _pendingPermission = PendingPermission(
            rpcId: evt['rpc_id'],
            title: (evt['title'] ?? 'Permission requested').toString(),
            options: (evt['options'] as List? ?? const []),
          );
        });
        break;
      case 'turn_complete':
        _flushStreamBuffers();
        setState(() {
          _isStreaming = false;
          if (_messages.isNotEmpty && _messages.last.role == 'agent') {
            _messages.last.isStreaming = false;
          }
        });
        break;
      case 'error':
        _flushStreamBuffers();
        final msg = (evt['message'] ?? 'Unknown error').toString();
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
    final title = (evt['title'] ?? 'Tool').toString();
    final status = (evt['status'] ?? 'in_progress').toString();
    final kind = evt['kind']?.toString();
    final rawIn = evt['raw_input']?.toString();
    final rawOut = evt['raw_output']?.toString();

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
  }

  String _clip(String s, int max) => s.length <= max ? s : '${s.substring(0, max)}\n… [truncated]';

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
      _showSnack('Start an ACP session first (Settings or sidebar).');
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
        imageCount: atts.where((a) => a.isImage).length,
      ));
      _messages.add(ChatMessage(
        id: 'a_${DateTime.now().microsecondsSinceEpoch}',
        role: 'agent',
        isStreaming: true,
      ));
    });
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
      if (mounted) setState(() => _isStreaming = false);
      _showSnack('Send failed: $e');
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
        await _refreshQuota();
        if (mounted) _openContextQuotaSheet();
        return true;
      case '/models':
        _openModelPicker();
        return true;
      case '/plan':
        final planMode = _meta.modes.where((m) => m.id.toLowerCase().contains('plan')).firstOrNull;
        if (planMode != null) {
          final updated = await _client.setMode(planMode.id);
          if (mounted) setState(() => _meta = updated);
          _showSnack('Switched mode to ${planMode.name}');
        } else {
          _showSnack('No planning mode reported by ACP');
        }
        return true;
      case '/schedule':
        if (parts.length < 3) {
          _showSnack('Usage: /schedule <5m|30s|1h> <prompt>');
          return true;
        }
        final dur = _parseDuration(parts[1]);
        if (dur == null) {
          _showSnack('Invalid duration: ${parts[1]} (use 30s, 5m, 1h)');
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
        _showSnack('Scheduled in ${parts[1]}');
        return true;
      case '/help':
        setState(() {
          _messages.add(ChatMessage(
            id: 'help_${DateTime.now().microsecondsSinceEpoch}',
            role: 'agent',
            text: kSlashCommands.map((c) => '- `${c.command}` — ${c.description}').join('\n'),
          ));
        });
        return true;
      default:
        return false; // forward e.g. /compact to agy
    }
  }

  Duration? _parseDuration(String token) {
    final m = RegExp(r'^(\d+)([smh])$', caseSensitive: false).firstMatch(token.trim());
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
      final res = await FilePicker.platform.pickFiles(allowMultiple: true, withData: true);
      if (res == null) return;
      for (final f in res.files) {
        final bytes = f.bytes ?? (f.path != null ? await File(f.path!).readAsBytes() : null);
        if (bytes == null) continue;
        final ext = (f.extension ?? '').toLowerCase();
        final isImage = const {'png', 'jpg', 'jpeg', 'webp', 'gif'}.contains(ext);
        final isText = const {
          'txt', 'md', 'json', 'yaml', 'yml', 'dart', 'rs', 'py', 'js', 'ts', 'sh', 'xml', 'kt'
        }.contains(ext);
        final mime = isImage
            ? 'image/${ext == 'jpg' ? 'jpeg' : ext}'
            : (isText ? 'text/plain' : 'application/octet-stream');
        final data = isImage || !isText ? base64Encode(bytes) : utf8.decode(bytes, allowMalformed: true);
        if (!mounted) return;
        setState(() {
          _attachments.add(PendingAttachment(
            name: f.name,
            mimeType: mime,
            base64Data: data,
            isImage: isImage,
            isBinary: !isImage && !isText,
            sizeBytes: bytes.length,
          ));
        });
      }
    } catch (e) {
      _showSnack('Attachment error: $e');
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
          _showSnack('Set model failed: $e');
        }
      },
      onSelectMode: (id) async {
        try {
          final updated = await _client.setMode(id);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_mode', id);
          if (mounted) setState(() => _meta = updated);
        } catch (e) {
          _showSnack('Set mode failed: $e');
        }
      },
    );
  }

  void _openContextQuotaSheet() {
    showContextQuotaPopover(
      context: context,
      usedTokens: _usageUsed,
      maxTokens: _usageSize,
      tierName: _meta.tierName,
      quotaItems: _quota,
      quotaLoading: _loadingQuota,
      onRefreshQuota: _refreshQuota,
      onCompact: () => _sendPrompt('/compact'),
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
          logs: _logs,
          loginUrl: _loginUrl,
          onThemeChanged: widget.onThemeChanged,
          onFontChanged: widget.onFontChanged,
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
        title: const Text('Switch Workspace'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: '/sdcard'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Apply'),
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

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final showSidebar = width >= 840;
    final showRightAux = width >= 1080 && _showAuxPane;

    final sidebar = DesktopSidebar(
      status: _status,
      meta: _meta,
      sessions: _sessions,
      loadingSessions: _loadingSessions,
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
    );

    final recentTools = _messages
        .where((m) => m.role == 'agent' && m.toolCalls.isNotEmpty)
        .expand((m) => m.toolCalls)
        .toList()
        .reversed
        .toList();

    final auxPane = AuxiliaryPane(
      plan: _plan,
      quotaItems: _quota,
      recentTools: recentTools,
      quotaLoading: _loadingQuota,
      onRefreshQuota: _refreshQuota,
      onInspectTool: (t) => showToolInspectSheet(context, t),
    );

    return Scaffold(
      drawer: showSidebar ? null : Drawer(child: sidebar),
      appBar: AppBar(
        automaticallyImplyLeading: !showSidebar,
        titleSpacing: showSidebar ? 16 : 0,
        title: Row(
          children: [
            Flexible(
              child: Text(
                _meta.sessionId.isNotEmpty
                    ? 'Session · ${_meta.sessionId.substring(0, _meta.sessionId.length >= 8 ? 8 : _meta.sessionId.length)}'
                    : 'Antigravity Canvas',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            if (_loadingHistory) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
              ),
            ],
          ],
        ),
        actions: [
          if (!_status.sessionActive)
            TextButton.icon(
              onPressed: () => _startAcpSession(),
              icon: const Icon(Icons.play_arrow_rounded, size: 17),
              label: const Text('Start ACP'),
            ),
          IconButton(
            icon: Icon(
              Icons.view_sidebar_outlined,
              color: _showAuxPane ? p.accent : p.textSecondary,
            ),
            tooltip: 'Plan & Quota Pane',
            onPressed: () {
              if (width >= 1080) {
                setState(() => _showAuxPane = !_showAuxPane);
              } else {
                showModalBottomSheet<void>(
                  context: context,
                  backgroundColor: Colors.transparent,
                  isScrollControlled: true,
                  builder: (_) => SizedBox(
                    height: MediaQuery.of(context).size.height * 0.72,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                      child: auxPane,
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
            tooltip: 'Settings',
          ),
        ],
      ),
      body: Row(
        children: [
          if (showSidebar) ...[
            sidebar,
            VerticalDivider(width: 1, color: p.border),
          ],
          Expanded(
            child: Column(
              children: [
                if (_hiddenHistoryCount != null && _hiddenHistoryCount! > 0)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    color: p.surfaceElevated,
                    child: Text(
                      'Showing latest ${_messages.length} turns ($_hiddenHistoryCount older turns trimmed for fast rendering)',
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                      textAlign: TextAlign.center,
                    ),
                  ),
                Expanded(
                  child: _messages.isEmpty
                      ? _buildEmptyCanvas(p)
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          itemCount: _messages.length,
                          itemBuilder: (ctx, i) => MessageBubble(
                            key: ValueKey(_messages[i].id),
                            message: _messages[i],
                            onInspectTool: (t) => showToolInspectSheet(context, t),
                          ),
                        ),
                ),
                if (_pendingPermission != null) _buildPermissionBanner(p, _pendingPermission!),
                if (_showSlashMenu) _buildSlashMenu(p),
                _buildComposer(p),
              ],
            ),
          ),
          if (showRightAux) ...[
            VerticalDivider(width: 1, color: p.border),
            auxPane,
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyCanvas(PrismPalette p) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [p.accent, p.accentSecondary]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.auto_awesome, color: Colors.white, size: 26),
              ),
              const SizedBox(height: 14),
              Text(
                'AGY Mobile · Obsidian Prism',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _status.sessionActive
                    ? 'Connected to $_workspace. Pick a model or ask anything below.'
                    : 'Open Settings to mount Ubuntu chroot, sign in with Google, and start ACP.',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionBanner(PrismPalette p, PendingPermission perm) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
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
                    child: Text((opt['name'] ?? 'Allow').toString()),
                  ),
              OutlinedButton(
                onPressed: () {
                  setState(() => _pendingPermission = null);
                  _client.respondPermission(perm.rpcId, null);
                },
                style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                child: const Text('Deny'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSlashMenu(PrismPalette p) {
    final q = _promptCtrl.text.toLowerCase();
    final matches = kSlashCommands.where((c) => c.command.startsWith(q)).toList();
    if (matches.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      constraints: const BoxConstraints(maxHeight: 210),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: matches.length,
        itemBuilder: (ctx, i) {
          final item = matches[i];
          return ListTile(
            dense: true,
            leading: Icon(item.icon, size: 17, color: p.accent),
            title: Text(item.command, style: TextStyle(color: p.textPrimary, fontSize: 13)),
            subtitle: Text(item.description, style: TextStyle(color: p.textSecondary, fontSize: 11.5)),
            onTap: () {
              if (item.command == '/schedule') {
                _promptCtrl.text = '/schedule 5m ';
                _promptCtrl.selection = TextSelection.fromPosition(
                  TextPosition(offset: _promptCtrl.text.length),
                );
                setState(() => _showSlashMenu = false);
              } else {
                _promptCtrl.text = item.command;
                _sendPrompt();
              }
            },
          );
        },
      ),
    );
  }

  Widget _buildComposer(PrismPalette p) {
    final activeModelName = _meta.models
            .where((m) => m.id == _meta.currentModel)
            .map((m) => m.name)
            .firstOrNull ??
        (_meta.currentModel.isNotEmpty ? _meta.currentModel : 'Select Model');

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _attachments.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final att = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Chip(
                          label: Text(att.name, style: const TextStyle(fontSize: 11.5)),
                          deleteIcon: const Icon(Icons.close, size: 14),
                          onDeleted: () => setState(() => _attachments.removeAt(idx)),
                          visualDensity: VisualDensity.compact,
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            Row(
              children: [
                InkWell(
                  onTap: _openModelPicker,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.grid_view_rounded, size: 14, color: p.accent),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 165),
                          child: Text(
                            activeModelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: p.textSecondary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ContextVialButton(
                  usedTokens: _usageUsed,
                  maxTokens: _usageSize,
                  onTap: _openContextQuotaSheet,
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(Icons.attach_file_rounded, size: 19, color: p.textSecondary),
                  onPressed: _pickAttachments,
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Attach image or file',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptCtrl,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      hintText: 'Ask Antigravity or type / for commands...',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_isStreaming)
                  IconButton.filled(
                    onPressed: () {
                      _client.cancelTurn();
                      setState(() => _isStreaming = false);
                    },
                    icon: const Icon(Icons.stop_rounded),
                    style: IconButton.styleFrom(backgroundColor: p.danger),
                    tooltip: 'Stop',
                  )
                else
                  IconButton.filled(
                    onPressed: () => _sendPrompt(),
                    icon: const Icon(Icons.arrow_upward_rounded),
                    style: IconButton.styleFrom(backgroundColor: p.accent),
                    tooltip: 'Send',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
