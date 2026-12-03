import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core_client.dart';
import 'models/chat_models.dart';
import 'pages/settings_page.dart';
import 'theme/prism_theme.dart';
import 'widgets/auxiliary_pane.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/context_vial.dart';
import 'widgets/desktop_sidebar.dart';
import 'widgets/m3e_widgets.dart';
import 'widgets/periodic_model_picker.dart';
import 'widgets/step_tracker_bar.dart';
import 'widgets/studio_home.dart';
import 'widgets/timer_widgets.dart';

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
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _client = CoreClient();
  final _promptCtrl = TextEditingController();
  final _promptFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  final ValueNotifier<int> _auxRevision = ValueNotifier<int>(0);

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _flushTimer;
  Timer? _phaseTicker;
  Timer? _timerTicker;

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
  int _auxTab = 0;
  bool _showMascots = false;
  String _chatDensity = 'comfortable';
  bool _showSlashMenu = false;
  bool _showScrollToBottom = false;
  bool _stepsMinimizedByUser = false;
  bool _stepsOrbExpanded = false;
  bool _stepsDismissed = false;

  bool get _isPlanFinished =>
      _plan.isNotEmpty &&
      _plan.every((s) {
        final st = s.status.toLowerCase();
        return st == 'done' ||
            st == 'completed' ||
            st == 'skipped' ||
            st == 'failed' ||
            st == 'error';
      });

  bool get _hasActiveSteps =>
      _plan.isNotEmpty &&
      (_isStreaming ||
          _plan.any((s) {
            final st = s.status.toLowerCase();
            return st == 'in_progress' || st == 'running' || st == 'active';
          })) &&
      !_isPlanFinished;

  DateTime? _phaseStartedAt;
  DateTime? _turnStartedAt;
  String? _queuedPrompt;
  bool _hasDraftText = false;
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
    _scrollCtrl.addListener(_onScroll);
    _init();
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    _phaseTicker?.cancel();
    _timerTicker?.cancel();
    for (final t in _activeTimers) {
      t.localTimer?.cancel();
    }
    _sub?.cancel();
    _scrollCtrl.removeListener(_onScroll);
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

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final dist = _scrollCtrl.position.maxScrollExtent - _scrollCtrl.offset;
    final show = dist > 240 && _messages.isNotEmpty;
    if (show != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = show);
    }
  }

  void _onPromptChanged() {
    final text = _promptCtrl.text;
    final shouldShow = text.startsWith('/') && !text.contains(' ');
    final hasDraft = text.trim().isNotEmpty;
    if (shouldShow != _showSlashMenu || hasDraft != _hasDraftText) {
      setState(() {
        _showSlashMenu = shouldShow;
        _hasDraftText = hasDraft;
      });
    }
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _workspace = prefs.getString('workspace') ?? '/sdcard';
    _skipPermissions = prefs.getBool('skip_permissions') ?? false;
    _savedModel = prefs.getString('saved_model');
    _savedMode = prefs.getString('saved_mode');
    _sidebarCollapsed = prefs.getBool('sidebar_collapsed') ?? false;
    _showMascots = prefs.getBool('show_mascots') ?? false;
    _chatDensity = prefs.getString('chat_density') ?? 'comfortable';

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

  Future<bool> _confirmInterruptIfNeeded(String actionLabel) async {
    if (!_isStreaming && _activeTimers.isEmpty) return true;
    final reasons = <String>[];
    if (_isStreaming) reasons.add('AI 正在生成或调用工具');
    if (_activeTimers.isNotEmpty) {
      reasons.add('有 ${_activeTimers.length} 个定时任务正在运行');
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('当前会话仍在运行'),
        content: Text(
          '当前对话${reasons.join("，且")}。\n$actionLabel 将中断当前执行及定时器，确定继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('留在当前对话'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认切换'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _clearAllTimers() {
    for (final t in _activeTimers) {
      t.localTimer?.cancel();
    }
    _activeTimers.clear();
    _timerTicker?.cancel();
    _timerTicker = null;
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
        _stepsMinimizedByUser = false;
        _stepsOrbExpanded = false;
        _stepsDismissed = false;
        _showAuxPane = false;
        _queuedPrompt = null;
        _turnStartedAt = null;
        _clearAllTimers();
        _hiddenHistoryCount = null;
        _currentSessionTitle = null;
        _showScrollToBottom = false;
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
    if (!await _confirmInterruptIfNeeded('新建对话')) return;
    try {
      final meta = await _client.newSession(workspace: _workspace);
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _messages.clear();
        _plan = const [];
        _stepsMinimizedByUser = false;
        _stepsOrbExpanded = false;
        _stepsDismissed = false;
        _showAuxPane = false;
        _queuedPrompt = null;
        _turnStartedAt = null;
        _clearAllTimers();
        _hiddenHistoryCount = null;
        _pendingPermission = null;
        _currentSessionTitle = null;
        _usageUsed = null;
        _usageSize = null;
        _showScrollToBottom = false;
      });
      _notifyAux();
      await _refreshSessions();
    } catch (e) {
      _showSnack('新建对话失败: $e');
    }
  }

  Future<void> _loadConversation(SessionSummary summary) async {
    if (_loadingHistory) return;
    if (summary.sessionId == _meta.sessionId && _messages.isNotEmpty) return;
    if (!await _confirmInterruptIfNeeded('切换历史对话')) return;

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
        _stepsMinimizedByUser = false;
        _stepsOrbExpanded = false;
        _stepsDismissed = false;
        _showAuxPane = false;
        _queuedPrompt = null;
        _turnStartedAt = null;
        _clearAllTimers();
        _usageUsed = snap.usageUsed;
        _usageSize = snap.usageSize;
        _hiddenHistoryCount = snap.totalMessages > converted.length
            ? snap.totalMessages - converted.length
            : null;
        _isStreaming = false;
        _pendingPermission = null;
        _showScrollToBottom = false;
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

  void _ensureTimerTicker() {
    if (_timerTicker != null) return;
    _timerTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _timerTicker?.cancel();
        _timerTicker = null;
        return;
      }
      if (_activeTimers.isEmpty) {
        _timerTicker?.cancel();
        _timerTicker = null;
        return;
      }
      setState(() {
        final now = DateTime.now();
        for (final t in _activeTimers) {
          if (t.isAgyTool &&
              !t.isCron &&
              t.fireAt != null &&
              !now.isBefore(t.fireAt!)) {
            t.triggered = true;
          }
        }
      });
      _notifyAux();
    });
  }

  void _createLocalTimer(Duration dur, String prompt) {
    if (!_status.sessionActive) {
      _showSnack('请先启动 ACP 后再创建定时任务');
      return;
    }
    final now = DateTime.now();
    final id = 'local_${now.microsecondsSinceEpoch}';
    final timer = Timer(dur, () {
      if (!mounted) return;
      _cancelTimer(id);
      _sendPrompt(prompt);
    });
    setState(() {
      _activeTimers.add(ActiveScheduleTimer(
        id: id,
        isAgyTool: false,
        prompt: prompt,
        durationSeconds: dur.inSeconds,
        createdAt: now,
        fireAt: now.add(dur),
        localTimer: timer,
      ));
    });
    _ensureTimerTicker();
    _notifyAux();
    _showSnack('已创建 ${formatCountdown(dur)} 后触发的定时任务');
  }

  void _cancelTimer(String id) {
    final idx = _activeTimers.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    setState(() {
      _activeTimers[idx].localTimer?.cancel();
      _activeTimers.removeAt(idx);
      if (_activeTimers.isEmpty) {
        _timerTicker?.cancel();
        _timerTicker = null;
      }
    });
    _notifyAux();
  }

  Map<String, dynamic>? _asJsonMap(dynamic raw) {
    dynamic decoded = raw;
    if (decoded is String) {
      final trimmed = decoded.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          decoded = jsonDecode(trimmed);
        } catch (_) {}
      }
    }
    if (decoded is Map) {
      final m = Map<String, dynamic>.from(decoded);
      if (m['args'] is Map) {
        return Map<String, dynamic>.from(m['args'] as Map);
      }
      return m;
    }
    return null;
  }

  void _handleScheduleToolEvent(
    String id,
    String title,
    dynamic rawIn,
    dynamic rawOut,
  ) {
    final lowerTitle = title.toLowerCase();
    final inMap = _asJsonMap(rawIn);

    if ((lowerTitle.contains('manage_task') ||
            (inMap != null && inMap['Action']?.toString() == 'kill')) &&
        inMap != null &&
        inMap['Action']?.toString() == 'kill') {
      final tid = inMap['TaskId']?.toString();
      if (tid != null && tid.isNotEmpty) {
        _activeTimers.removeWhere((t) => t.taskId == tid || t.id == tid);
        if (_activeTimers.isEmpty) {
          _timerTicker?.cancel();
          _timerTicker = null;
        }
      }
      return;
    }

    final isSchedule = lowerTitle.contains('schedule') ||
        (inMap != null &&
            (inMap.containsKey('DurationSeconds') ||
                inMap.containsKey('CronExpression')));
    if (!isSchedule) return;

    int? durSec;
    String? cronExpr;
    String promptText = title;
    if (inMap != null) {
      final d = inMap['DurationSeconds'];
      if (d is num) {
        durSec = d.toInt();
      } else if (d is String) {
        durSec = int.tryParse(d);
      }
      final c = inMap['CronExpression']?.toString();
      if (c != null && c.isNotEmpty) cronExpr = c;
      final p = inMap['Prompt']?.toString();
      if (p != null && p.isNotEmpty) promptText = p;
    }

    String? parsedTaskId;
    if (rawOut != null) {
      final outStr = rawOut.toString();
      final match = RegExp(r'task id:\s*([^\s\n"]+)', caseSensitive: false)
          .firstMatch(outStr);
      if (match != null) parsedTaskId = match.group(1);
    }

    final existingIdx = _activeTimers.indexWhere((t) => t.id == id);
    if (existingIdx >= 0) {
      final t = _activeTimers[existingIdx];
      if (parsedTaskId != null) t.taskId = parsedTaskId;
      if (promptText.isNotEmpty && promptText != title) t.prompt = promptText;
      if (durSec != null && t.durationSeconds == null) {
        t.durationSeconds = durSec;
        t.fireAt = t.createdAt.add(Duration(seconds: durSec));
      }
      if (cronExpr != null) t.cronExpression = cronExpr;
    } else if (durSec != null || cronExpr != null) {
      final now = DateTime.now();
      _activeTimers.add(ActiveScheduleTimer(
        id: id,
        isAgyTool: true,
        taskId: parsedTaskId,
        prompt: promptText,
        durationSeconds: durSec,
        cronExpression: cronExpr,
        createdAt: now,
        fireAt: durSec != null ? now.add(Duration(seconds: durSec)) : null,
      ));
      _ensureTimerTicker();
    }
  }

  String _toolPhaseLabel(String title, String? kind) {
    final k = (kind ?? '').toLowerCase();
    final t = title.toLowerCase();
    if (t.contains('schedule') || t.contains('cron') || t.contains('timer')) {
      return '正在配置定时任务: $title';
    }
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
        final hadNoActive = _plan.isEmpty || _isPlanFinished;
        final incomingHasUnfinished = steps.any((s) {
          final st = s.status.toLowerCase();
          return st != 'done' &&
              st != 'completed' &&
              st != 'skipped' &&
              st != 'failed' &&
              st != 'error';
        });
        setState(() {
          _plan = steps;
          _stepsDismissed = false;
          if (incomingHasUnfinished && hadNoActive) {
            _stepsMinimizedByUser = false;
            _stepsOrbExpanded = false;
          }
        });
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
        final turnElapsed = _turnStartedAt != null
            ? DateTime.now().difference(_turnStartedAt!)
            : null;
        _turnStartedAt = null;
        final queued = _queuedPrompt;
        setState(() {
          _isStreaming = false;
          _queuedPrompt = null;
          if (_messages.isNotEmpty && _messages.last.role == 'agent') {
            _messages.last.isStreaming = false;
            if (turnElapsed != null) {
              _messages.last.turnDuration = turnElapsed;
            }
          }
          if (_isPlanFinished) {
            _stepsOrbExpanded = false;
          }
        });
        _notifyAux();
        _refreshSessions();
        if (queued != null && queued.trim().isNotEmpty) {
          Future<void>.delayed(const Duration(milliseconds: 120), () {
            if (mounted && !_isStreaming) {
              _sendPrompt(queued);
            }
          });
        }
        break;
      case 'error':
        _flushStreamBuffers();
        _stopPhaseTimer();
        _turnStartedAt = null;
        final msg = (evt['message'] ?? '未知错误').toString();
        _appendLog('[error] $msg');
        setState(() {
          _isStreaming = false;
          _queuedPrompt = null;
        });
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

      if (_activeTimers.isNotEmpty) {
        final now = DateTime.now();
        _activeTimers.removeWhere(
          (t) =>
              t.isAgyTool &&
              !t.isCron &&
              t.fireAt != null &&
              now.isAfter(t.fireAt!.subtract(const Duration(seconds: 2))),
        );
        if (_activeTimers.isEmpty) {
          _timerTicker?.cancel();
          _timerTicker = null;
        }
      }
    });
    _notifyAux();
  }

  String? _formatRawPreview(dynamic val) {
    if (val == null) return null;
    if (val is Map || val is List) {
      try {
        return _clip(const JsonEncoder.withIndent('  ').convert(val), 1500);
      } catch (_) {}
    }
    return _clip(val.toString(), 1500);
  }

  void _handleToolCallEvent(Map<String, dynamic> evt) {
    final id = (evt['id'] ?? 'tool').toString();
    final title = (evt['title'] ?? '工具调用').toString();
    final status = (evt['status'] ?? 'in_progress').toString();
    final kind = evt['kind']?.toString();
    final rawInVal = evt['raw_input'];
    final rawOutVal = evt['raw_output'];
    final rawInPreview = _formatRawPreview(rawInVal);
    final rawOutPreview = _formatRawPreview(rawOutVal);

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
        if (rawInPreview != null) tools[idx].rawInputPreview = rawInPreview;
        if (rawOutPreview != null) tools[idx].rawOutputPreview = rawOutPreview;
      } else {
        if (!isDone) {
          _startPhase(_toolPhaseLabel(title, kind), resetIfSame: true);
        }
        tools.add(ToolCallItem(
          id: id,
          title: title,
          status: status,
          kind: kind,
          rawInputPreview: rawInPreview,
          rawOutputPreview: rawOutPreview,
        ));
      }
      _handleScheduleToolEvent(id, title, rawInVal, rawOutVal);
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
      _showSnack('请先点击右上角「启动」或前往设置完成初始化。');
      return;
    }

    final atts = List<PendingAttachment>.from(_attachments);
    if (overrideText == null) _promptCtrl.clear();

    setState(() {
      _attachments.clear();
      _showSlashMenu = false;
      if (_isPlanFinished) {
        _plan = const [];
        _stepsDismissed = false;
        _stepsOrbExpanded = false;
        _stepsMinimizedByUser = false;
      }
      _isStreaming = true;
      _turnStartedAt = DateTime.now();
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
        setState(() {
          _messages.clear();
          _showScrollToBottom = false;
        });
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
        _createLocalTimer(dur, prompt);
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
        return false;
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

  void _openWorkbench({int? tab}) {
    if (_quota.isEmpty && !_loadingQuota) {
      unawaited(_refreshQuota());
    }
    final width = MediaQuery.of(context).size.width;
    if (width >= 840) {
      setState(() {
        if (tab == null) {
          _showAuxPane = !_showAuxPane;
        } else if (_showAuxPane && _auxTab == tab) {
          _showAuxPane = false;
        } else {
          _auxTab = tab;
          _showAuxPane = true;
        }
      });
      return;
    }

    final initialTab = tab ?? _auxTab;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      sheetAnimationStyle: PrismMotion.sheetStyle(context),
      builder: (sheetCtx) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.80,
        child: ListenableBuilder(
          listenable: _auxRevision,
          builder: (_, __) => _buildWorkbenchWidget(
            initialTab: initialTab,
            isFloating: false,
            onClose: () => Navigator.pop(sheetCtx),
            onOpenVial: () {
              Navigator.pop(sheetCtx);
              _openContextQuotaSheet();
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWorkbenchWidget({
    required int initialTab,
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

    return AuxiliaryWorkbench(
      initialTab: initialTab,
      plan: _plan,
      quotaItems: _quota,
      activeTimers: _activeTimers,
      recentTools: recentTools,
      usageUsed: _usageUsed,
      usageSize: _usageSize,
      quotaLoading: _loadingQuota,
      quotaError: _quotaError,
      isStreaming: _isStreaming,
      activePhaseLabel: _activePhaseLabel,
      isFloating: isFloating,
      onRefreshQuota: _refreshQuota,
      onOpenVial: onOpenVial,
      onCompact: _confirmAndCompact,
      onCancelTimer: _cancelTimer,
      onCreateLocalTimer: _createLocalTimer,
      onInspectTool: (t) => showToolInspectSheet(context, t),
      onClose: onClose,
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
          chatDensity: _chatDensity,
          logs: _logs,
          loginUrl: _loginUrl,
          onThemeChanged: widget.onThemeChanged,
          onFontChanged: widget.onFontChanged,
          onShowMascotsChanged: (v) async {
            setState(() => _showMascots = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('show_mascots', v);
          },
          onChatDensityChanged: (v) async {
            setState(() => _chatDensity = v);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('chat_density', v);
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
    const presets = ['/workspace', '/sdcard', '/sdcard/Download', '/root'];
    final p = PrismPalette.of(context);

    final res = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      sheetAnimationStyle: PrismMotion.sheetStyle(context),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          decoration: islandDecoration(p, radius: 24, shadowScale: 1.2),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(Icons.folder_outlined, size: 18, color: p.accent),
                      const SizedBox(width: 8),
                      Text(
                        '切换工作区目录',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: presets
                        .map((dir) => ActionChip(
                              label: Text(
                                dir,
                                style: const TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 11.5,
                                ),
                              ),
                              onPressed: () => Navigator.pop(ctx, dir),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 13,
                    ),
                    decoration: const InputDecoration(
                      labelText: '自定义 Chroot 目录路径',
                      hintText: '/sdcard',
                    ),
                    onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('取消'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                          child: const Text('确认切换'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (res != null && res.isNotEmpty) {
      setState(() => _workspace = res);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('workspace', res);
      await _newConversation();
    }
  }

  void _openComposerPlusSheet() {
    HapticFeedback.selectionClick();
    final p = PrismPalette.of(context);
    final actions = [
      (
        icon: Icons.attach_file_rounded,
        label: '图片与文件',
        sub: '上传代码或截图',
        onTap: _pickAttachments,
      ),
      (
        icon: Icons.add_alarm_rounded,
        label: '新建定时任务',
        sub: '到点自动执行',
        onTap: () => _openWorkbench(tab: 1),
      ),
      (
        icon: Icons.bolt_rounded,
        label: '快捷指令 /',
        sub: '呼出斜杠命令',
        onTap: () {
          _promptCtrl.text = '/';
          _promptCtrl.selection = TextSelection.fromPosition(
            const TextPosition(offset: 1),
          );
          _promptFocus.requestFocus();
          setState(() => _showSlashMenu = true);
        },
      ),
      (
        icon: Icons.science_outlined,
        label: '配额与光学瓶',
        sub: '512K 上下文视窗',
        onTap: _openContextQuotaSheet,
      ),
      (
        icon: Icons.folder_outlined,
        label: '切换工作区',
        sub: _workspace,
        onTap: _promptChangeWorkspace,
      ),
      (
        icon: Icons.tune_rounded,
        label: '外观与空间设置',
        sub: '主题 · 密度 · Chroot',
        onTap: _openSettings,
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: PrismMotion.sheetStyle(context),
      builder: (sheetCtx) => Container(
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        decoration: islandDecoration(p, radius: 24, shadowScale: 1.2),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth >= 460 ? 3 : 2;
                    final tileW = (c.maxWidth - 10 * (cols - 1)) / cols;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: actions.map((a) {
                        return SizedBox(
                          width: tileW,
                          child: SpringTap(
                            haptic: true,
                            borderRadius: BorderRadius.circular(18),
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              a.onTap();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: p.surfaceElevated,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: p.borderEtched),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: p.accent.withAlpha(24),
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      a.icon,
                                      size: 17,
                                      color: p.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          a.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          a.sub,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _scrollToBottom({bool animate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      if (animate) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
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
      final shortId = _meta.sessionId.length >= 6
          ? _meta.sessionId.substring(0, 6)
          : _meta.sessionId;
      return '新对话 · $shortId';
    }
    return 'Antigravity';
  }

  String _shortWorkspaceName() {
    final trimmed = _workspace.trim();
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? trimmed : parts.last;
  }

  String _shortModeName(String raw) {
    final lower = raw.toLowerCase().trim();
    if (lower.contains('auto')) return '自动';
    if (lower.contains('plan')) return '规划';
    if (lower.contains('accept')) return '确认编辑';
    if (lower == 'default' || lower.isEmpty) return '默认';
    return raw;
  }

  String? _compactQuotaSummary() {
    final activeItem =
        _quota.where((q) => !q.disabled && q.window == '5h').firstOrNull ??
            _quota.where((q) => !q.disabled).firstOrNull;
    if (activeItem == null || activeItem.percent == null) return null;
    final pct = (activeItem.percent!.clamp(0.0, 1.0) * 100).round();
    return '${activeItem.window == '5h' ? '5h ' : ''}$pct%';
  }

  (double, double) _densityMetrics() {
    switch (_chatDensity) {
      case 'compact':
        return (840.0, 4.0);
      case 'spacious':
        return (700.0, 11.0);
      default:
        return (760.0, 7.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final showRail = width >= 840;
    final showFloatingWorkbench = showRail && _showAuxPane;
    final quotaBadge = _compactQuotaSummary();
    final (maxProseWidth, bubblePadY) = _densityMetrics();
    final hasHiddenNotice =
        _hiddenHistoryCount != null && _hiddenHistoryCount! > 0;
    final bool showFullStepBar = (_plan.isEmpty && _isStreaming) ||
        (_hasActiveSteps && !_stepsMinimizedByUser) ||
        (_plan.isNotEmpty && !_hasActiveSteps && _stepsOrbExpanded);
    final bool showFloatingStepOrb =
        _plan.isNotEmpty && !showFullStepBar && !_stepsDismissed;

    Widget buildSidebarWidget({required bool isDrawer}) {
      return DesktopSidebar(
        status: _status,
        meta: _meta,
        sessions: _sessions,
        loadingSessions: _loadingSessions,
        collapsed: isDrawer ? false : _sidebarCollapsed,
        isDrawer: isDrawer,
        activeTimers: _activeTimers,
        quotaBadgeText: quotaBadge,
        onNewConversation: () {
          if (isDrawer) Navigator.of(context).maybePop();
          _newConversation();
        },
        onRefreshSessions: _refreshSessions,
        onSelectSession: (s) {
          if (isDrawer) Navigator.of(context).maybePop();
          _loadConversation(s);
        },
        onChangeWorkspace: () {
          if (isDrawer) Navigator.of(context).maybePop();
          if (_showAuxPane) setState(() => _showAuxPane = false);
          _promptChangeWorkspace();
        },
        onOpenTimers: () {
          if (isDrawer) Navigator.of(context).maybePop();
          _openWorkbench(tab: 1);
        },
        onOpenQuota: () {
          if (isDrawer) Navigator.of(context).maybePop();
          if (_showAuxPane) setState(() => _showAuxPane = false);
          _openContextQuotaSheet();
        },
        onOpenSettings: () {
          if (isDrawer) Navigator.of(context).maybePop();
          if (_showAuxPane) setState(() => _showAuxPane = false);
          _openSettings();
        },
        onCancelTimer: _cancelTimer,
        onToggleCollapse: isDrawer
            ? null
            : () async {
                final next = !_sidebarCollapsed;
                setState(() => _sidebarCollapsed = next);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('sidebar_collapsed', next);
              },
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: p.sidebar,
      drawer: showRail
          ? null
          : Drawer(
              backgroundColor: Colors.transparent,
              elevation: 0,
              width: 296,
              child: buildSidebarWidget(isDrawer: true),
            ),
      body: SafeArea(
        bottom: false,
        child: Row(
          children: [
            // Full-Height Floating Left Sidebar Island on Tablets
            if (showRail) buildSidebarWidget(isDrawer: false),

            // Open, High-Contrast Chat Canvas + Floating Micro-Islands & Composer Island
            Expanded(
              child: Container(
                margin: showRail
                    ? const EdgeInsets.all(10)
                    : EdgeInsets.zero,
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: showRail
                      ? BorderRadius.circular(22)
                      : BorderRadius.zero,
                  border: showRail
                      ? Border.all(color: p.borderEtched, width: 1)
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    // Layer 1: Main Scrollable Conversation Canvas + Docked Bottom Composer Island
                    Column(
                      children: [
                        Expanded(
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: (_) {
                              if ((!_hasActiveSteps && _stepsOrbExpanded) ||
                                  _showSlashMenu) {
                                setState(() {
                                  if (!_hasActiveSteps) {
                                    _stepsOrbExpanded = false;
                                  }
                                  _showSlashMenu = false;
                                });
                              }
                            },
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
                                    activeTimerCount: _activeTimers.length,
                                    useFlex:
                                        widget.appFont == AppFont.googleSansFlex,
                                    onRefreshQuota: _refreshQuota,
                                    onOpenVial: _openContextQuotaSheet,
                                    onOpenTimers: () => _openWorkbench(tab: 1),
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
                                      padding: const EdgeInsets.fromLTRB(
                                        6,
                                        64,
                                        6,
                                        14,
                                      ),
                                      itemCount: hasHiddenNotice
                                          ? _messages.length + 1
                                          : _messages.length,
                                      itemBuilder: (ctx, i) {
                                        if (hasHiddenNotice && i == 0) {
                                          return Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              14,
                                              0,
                                              14,
                                              10,
                                            ),
                                            child: Center(
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.surfaceElevated,
                                                  borderRadius:
                                                      BorderRadius.circular(999),
                                                  border: Border.all(
                                                    color: p.borderEtched,
                                                  ),
                                                ),
                                                child: Text(
                                                  '仅展示最近 ${_messages.length} 条记录（已自动折叠 $_hiddenHistoryCount 条更早消息以保障流畅度）',
                                                  style: TextStyle(
                                                    color: p.textMuted,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                        final msg = _messages[
                                            hasHiddenNotice ? i - 1 : i];
                                        return MessageBubble(
                                          key: ValueKey(msg.id),
                                          message: msg,
                                          maxProseWidth: maxProseWidth,
                                          verticalPadding: bubblePadY,
                                          onInspectTool: (t) =>
                                              showToolInspectSheet(context, t),
                                        );
                                      },
                                    ),
                                  ),
                          ),
                        ),
                        if (_pendingPermission != null)
                          _buildPermissionBanner(p, _pendingPermission!),
                        if (_showSlashMenu) _buildSlashMenu(p),
                        _buildComposer(p, width),
                      ],
                    ),

                    // Layer 2: Gemini 5.20 Top Gradient Stream Glow
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: NeuralAuraBar(active: _isStreaming),
                    ),

                    // Layer 3: Floating Top-Left Title & Top-Right Telemetry Micro-Islands
                    Positioned(
                      top: 10,
                      left: 12,
                      right: 12,
                      child: Row(
                        children: [
                          Flexible(
                            child: _buildTopTitleIsland(p, showRail, width),
                          ),
                          const SizedBox(width: 8),
                          _buildTopActionIsland(
                            p,
                            quotaBadge,
                            showFloatingWorkbench,
                          ),
                        ],
                      ),
                    ),

                    // Layer 4: Floating Step Orb + Scroll-to-Bottom Floating Island
                    Positioned(
                      right: 16,
                      bottom: _activeTimers.isNotEmpty ? 176 : 124,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 210),
                            switchInCurve: Curves.easeOutBack,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(scale: anim, child: child),
                            ),
                            child: showFloatingStepOrb
                                ? FloatingStepOrb(
                                    key: const ValueKey('step_orb'),
                                    steps: _plan,
                                    isStreaming: _isStreaming,
                                    onTap: () => setState(() {
                                      if (_hasActiveSteps) {
                                        _stepsMinimizedByUser = false;
                                      } else {
                                        _stepsOrbExpanded = true;
                                      }
                                    }),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('step_orb_off'),
                                  ),
                          ),
                          if (showFloatingStepOrb && _showScrollToBottom)
                            const SizedBox(height: 10),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 190),
                            switchInCurve: Curves.easeOutBack,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(scale: anim, child: child),
                            ),
                            child: _showScrollToBottom
                                ? SpringTap(
                                    key: const ValueKey('scroll_bot'),
                                    haptic: true,
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () => _scrollToBottom(animate: true),
                                    child: Container(
                                      width: 38,
                                      height: 38,
                                      decoration: islandDecoration(
                                        p,
                                        radius: 999,
                                        fill: p.surfaceElevated,
                                        shadowScale: 1.0,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.arrow_downward_rounded,
                                        size: 18,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('scroll_bot_off'),
                                  ),
                          ),
                        ],
                      ),
                    ),

                    // Layer 4.5: Tap-Outside Scrim to Dismiss Floating Workbench
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: !showFloatingWorkbench,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _showAuxPane = false);
                          },
                          child: AnimatedOpacity(
                            opacity: showFloatingWorkbench ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOut,
                            child: ColoredBox(
                              color: Colors.black.withAlpha(
                                p.brightness == Brightness.dark ? 48 : 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Layer 5: Floating Right Workbench Island (Tablets >= 840px)
                    Positioned(
                      top: 62,
                      right: 12,
                      bottom: 14,
                      child: AnimatedSwitcher(
                        duration: PrismMotion.of(
                          context,
                          PrismMotion.emphasized,
                        ),
                        switchInCurve: PrismMotion.glide,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) {
                          final slide = Tween<Offset>(
                            begin: const Offset(0.08, 0),
                            end: Offset.zero,
                          ).animate(anim);
                          return FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: slide,
                              child: child,
                            ),
                          );
                        },
                        child: showFloatingWorkbench
                            ? KeyedSubtree(
                                key: const ValueKey('wb_open'),
                                child: _buildWorkbenchWidget(
                                  initialTab: _auxTab,
                                  isFloating: true,
                                  onClose: () =>
                                      setState(() => _showAuxPane = false),
                                  onOpenVial: () {
                                    setState(() => _showAuxPane = false);
                                    _openContextQuotaSheet();
                                  },
                                ),
                              )
                            : const SizedBox.shrink(key: ValueKey('wb_closed')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopTitleIsland(
    PrismPalette p,
    bool showRail,
    double viewportWidth,
  ) {
    return Container(
      height: 40,
      constraints: BoxConstraints(
        maxWidth: showRail ? 380 : 215,
      ),
      padding: EdgeInsets.only(left: showRail ? 13 : 4, right: 12),
      decoration: islandDecoration(
        p,
        radius: 999,
        fill: p.surface.withAlpha(p.brightness == Brightness.dark ? 235 : 244),
        shadowScale: 0.72,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!showRail) ...[
            IconButton(
              icon: Icon(
                Icons.menu_rounded,
                size: 19,
                color: p.textPrimary,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
              tooltip: '导航菜单',
            ),
            const SizedBox(width: 2),
          ] else ...[
            const ObsidianPrismLogo(size: 15),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              _resolveHeaderTitle(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (viewportWidth >= 600) ...[
            const SizedBox(width: 7),
            Text(
              '· ${_shortWorkspaceName()}',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.textMuted,
                fontSize: 10.5,
              ),
            ),
          ],
          if (_loadingHistory) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: p.accent,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopActionIsland(
    PrismPalette p,
    String? quotaBadge,
    bool workbenchOpen,
  ) {
    final activeItem =
        _quota.where((q) => !q.disabled && q.window == '5h').firstOrNull ??
            _quota.where((q) => !q.disabled).firstOrNull;
    final pct = (activeItem?.percent ?? 1.0).clamp(0.0, 1.0);
    final Color dotColor = activeItem == null
        ? p.textMuted
        : (pct <= 0.15
            ? p.danger
            : (pct <= 0.35 ? p.warning : p.success));
    final String quotaLabel = _loadingQuota && _quota.isEmpty
        ? '查询中'
        : (quotaBadge ?? '工作台');

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: islandDecoration(
        p,
        radius: 999,
        fill: p.surface.withAlpha(p.brightness == Brightness.dark ? 235 : 244),
        shadowScale: 0.72,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_activeTimers.isNotEmpty) ...[
            _buildInlineTimerChip(p),
            const SizedBox(width: 4),
          ],
          SpringTap(
            haptic: true,
            borderRadius: BorderRadius.circular(999),
            onTap: () => _openWorkbench(tab: workbenchOpen ? null : 0),
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: workbenchOpen
                    ? p.accent.withAlpha(26)
                    : p.surfaceElevated,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: workbenchOpen
                      ? p.accent.withAlpha(95)
                      : p.borderEtched,
                ),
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
                    quotaLabel,
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      color: workbenchOpen ? p.accent : p.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!_status.sessionActive) ...[
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed: () => _startAcpSession(),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 16),
              label: const Text('启动', style: TextStyle(fontSize: 12)),
            ),
          ],
          const SizedBox(width: 2),
          IconButton(
            icon: Icon(
              Icons.add_comment_outlined,
              size: 18,
              color: p.textSecondary,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            onPressed: _newConversation,
            tooltip: '新建对话',
          ),
        ],
      ),
    );
  }

  Widget _buildInlineTimerChip(PrismPalette p) {
    final first = _activeTimers.first;
    final label = first.isCron
        ? 'CRON'
        : (first.triggered ? '触发中' : formatCountdown(first.remaining));
    final countSuffix =
        _activeTimers.length > 1 ? ' ·${_activeTimers.length}' : '';

    return SpringTap(
      haptic: true,
      borderRadius: BorderRadius.circular(999),
      onTap: () => _openWorkbench(tab: 1),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: p.accent.withAlpha(24),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: p.accent.withAlpha(90)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PulseDot(color: p.accent, pulse: !first.triggered, size: 6),
            const SizedBox(width: 5),
            Text(
              '$label$countSuffix',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                color: p.accent,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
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
          padding: const EdgeInsets.all(13),
          decoration: islandDecoration(
            p,
            radius: 18,
            fill: p.surfaceElevated,
            borderColor: p.warning,
            shadowScale: 0.75,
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
                crossAxisAlignment: WrapCrossAlignment.center,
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
          decoration: islandDecoration(
            p,
            radius: 18,
            fill: p.surfaceElevated,
            shadowScale: 1.0,
          ),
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

  Widget _buildComposer(PrismPalette p, double viewportWidth) {
    final activeModelName = _activeModelName();
    final wideToolbar = viewportWidth >= 430;
    final prismActive = _promptFocus.hasFocus || _isStreaming;
    final isDark = p.brightness == Brightness.dark;

    final outerDecoration = prismActive
        ? BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              colors: [
                kPrismSpectrum[0].withAlpha(_isStreaming ? 185 : 130),
                kPrismSpectrum[1].withAlpha(_isStreaming ? 185 : 130),
                kPrismSpectrum[2].withAlpha(_isStreaming ? 165 : 100),
                kPrismSpectrum[3].withAlpha(_isStreaming ? 165 : 100),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: p.accent.withAlpha(_isStreaming ? 45 : 24),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          )
        : BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: isDark ? const Color(0x22FFFFFF) : const Color(0x180F172A),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withAlpha(90)
                    : const Color(0xFF0F172A).withAlpha(16),
                blurRadius: 18,
                offset: const Offset(0, 5),
              ),
            ],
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
                Builder(
                  builder: (_) {
                    final showFullStepBar = (_plan.isEmpty && _isStreaming) ||
                        (_hasActiveSteps && !_stepsMinimizedByUser) ||
                        (_plan.isNotEmpty &&
                            !_hasActiveSteps &&
                            _stepsOrbExpanded);
                    return AnimatedSize(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.bottomCenter,
                      child: showFullStepBar
                          ? StepTrackerBar(
                              steps: _plan,
                              isStreaming: _isStreaming,
                              activePhaseLabel: _activePhaseLabel,
                              phaseElapsed: _phaseElapsed,
                              onMinimizeToOrb: _plan.isEmpty
                                  ? null
                                  : () => setState(() {
                                        if (_hasActiveSteps) {
                                          _stepsMinimizedByUser = true;
                                        } else {
                                          _stepsOrbExpanded = false;
                                        }
                                      }),
                              canDismiss: _plan.isNotEmpty && !_hasActiveSteps,
                              onDismiss: () => setState(() {
                                _stepsDismissed = true;
                                _stepsOrbExpanded = false;
                              }),
                            )
                          : const SizedBox.shrink(),
                    );
                  },
                ),
                ActiveTimersStrip(
                  timers: _activeTimers,
                  onOpenPanel: () => _openWorkbench(tab: 1),
                  onCancelTimer: _cancelTimer,
                ),
                if (_queuedPrompt != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: islandDecoration(
                      p,
                      radius: 16,
                      fill: p.surfaceElevated,
                      shadowScale: 0.65,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.schedule_send_rounded,
                          size: 14,
                          color: p.accent,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '排队中 · ${_queuedPrompt!.replaceAll(RegExp(r'\s+'), ' ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            final q = _queuedPrompt;
                            if (q == null || q.trim().isEmpty) return;
                            HapticFeedback.lightImpact();
                            _client.cancelTurn();
                            _stopPhaseTimer();
                            setState(() {
                              _queuedPrompt = null;
                              _isStreaming = false;
                              _turnStartedAt = null;
                              if (_messages.isNotEmpty &&
                                  _messages.last.role == 'agent') {
                                _messages.last.isStreaming = false;
                              }
                            });
                            Future<void>.delayed(
                              const Duration(milliseconds: 180),
                              () {
                                if (mounted && !_isStreaming) {
                                  _sendPrompt(q);
                                }
                              },
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.accent.withAlpha(24),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '立即发送',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            final q = _queuedPrompt;
                            setState(() => _queuedPrompt = null);
                            if (q != null && q.isNotEmpty) {
                              _promptCtrl.text = q;
                              _promptCtrl.selection =
                                  TextSelection.fromPosition(
                                TextPosition(offset: q.length),
                              );
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            child: Text(
                              '撤回',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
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
                            borderRadius: BorderRadius.circular(23),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(23),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                PrismTopFilament(
                                  leftFraction: 0.08,
                                  widthFraction: 0.40,
                                  opacity: prismActive ? 0.85 : 0.42,
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    13,
                                    9,
                                    10,
                                    9,
                                  ),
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
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: p.surfaceElevated,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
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
                                                                  .circular(6),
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
                                                          overflow:
                                                              TextOverflow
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
                                          fontSize: 15,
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
                                          hintText: _isStreaming
                                              ? '生成中 · 可先输入并排队发送…'
                                              : (_status.sessionActive
                                                  ? '向 Antigravity 提问，或输入 / 呼出指令…'
                                                  : '请先启动 ACP 或在设置页初始化环境…'),
                                          hintStyle: TextStyle(
                                            color: p.placeholder,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 9),
                                      Row(
                                        children: [
                                          // `+` Expressive Action Sheet trigger
                                          SpringTap(
                                            haptic: true,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            onTap: _openComposerPlusSheet,
                                            child: Container(
                                              width: 32,
                                              height: 32,
                                              decoration: BoxDecoration(
                                                color: p.surfaceElevated,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                    color: p.borderEtched),
                                              ),
                                              alignment: Alignment.center,
                                              child: Icon(
                                                Icons.add_rounded,
                                                size: 18,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          // Model Periodic Keycap & Switcher Pill (back in Composer Island!)
                                          SpringTap(
                                            haptic: true,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            onTap: _openModelPicker,
                                            child: Container(
                                              height: 32,
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                5,
                                                0,
                                                8,
                                                0,
                                              ),
                                              decoration: BoxDecoration(
                                                color: p.surfaceElevated,
                                                borderRadius:
                                                    BorderRadius.circular(999),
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
                                                    constraints: BoxConstraints(
                                                      maxWidth: wideToolbar
                                                          ? 150
                                                          : 100,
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
                                                            FontWeight.w600,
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
                                            SpringTap(
                                              haptic: true,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              onTap: _openModelPicker,
                                              child: Container(
                                                height: 30,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.surfaceElevated,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  border: Border.all(
                                                      color: p.borderEtched),
                                                ),
                                                alignment: Alignment.center,
                                                child: Text(
                                                  _shortModeName(
                                                      _meta.currentMode),
                                                  style: TextStyle(
                                                    color: p.textSecondary,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          ContextRingButton(
                                            usedTokens: _usageUsed,
                                            maxTokens: _usageSize,
                                            onTap: _openContextQuotaSheet,
                                          ),
                                          const Spacer(),
                                          if (_isStreaming && _hasDraftText) ...[
                                            Tooltip(
                                              message: '排队发送（本轮完成后自动发）',
                                              child: SpringTap(
                                                haptic: true,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                onTap: () {
                                                  final draft =
                                                      _promptCtrl.text.trim();
                                                  if (draft.isEmpty) return;
                                                  HapticFeedback
                                                      .selectionClick();
                                                  _promptCtrl.clear();
                                                  setState(() =>
                                                      _queuedPrompt = draft);
                                                },
                                                child: Container(
                                                  width: 34,
                                                  height: 34,
                                                  decoration: BoxDecoration(
                                                    color: p.accent,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: const Icon(
                                                    Icons.arrow_upward_rounded,
                                                    color: Colors.white,
                                                    size: 18,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          SpringTap(
                                            haptic: true,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            onTap: () {
                                              if (_isStreaming) {
                                                _client.cancelTurn();
                                                _stopPhaseTimer();
                                                _turnStartedAt = null;
                                                setState(
                                                    () => _isStreaming = false);
                                              } else {
                                                _sendPrompt();
                                              }
                                            },
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 180),
                                              curve: Curves.easeOutCubic,
                                              width: 36,
                                              height: 36,
                                              decoration: BoxDecoration(
                                                color: _isStreaming
                                                    ? p.danger
                                                    : p.sendButtonBg,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  _isStreaming ? 11 : 18,
                                                ),
                                              ),
                                              child: Icon(
                                                _isStreaming
                                                    ? Icons.stop_rounded
                                                    : Icons.arrow_upward_rounded,
                                                color: _isStreaming
                                                    ? Colors.white
                                                    : p.sendButtonFg,
                                                size: 19,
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
                          right: 22,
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
