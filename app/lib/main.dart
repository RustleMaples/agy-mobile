import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core_client.dart';
import 'models/chat_models.dart';
import 'pages/settings_page.dart';
import 'services/attachment_cache.dart';
import 'services/refresh_rate.dart';
import 'theme/prism_theme.dart';
import 'widgets/auxiliary_pane.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/composer_dock.dart';
import 'widgets/context_vial.dart';
import 'widgets/desktop_sidebar.dart';
import 'widgets/m3e_widgets.dart';
import 'widgets/periodic_model_picker.dart';
import 'widgets/pixel_mascots.dart';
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
    final lightPalette = PrismPalette.resolve(_themeId, Brightness.light);
    final darkPalette = PrismPalette.resolve(_themeId, Brightness.dark);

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

class _WorkspaceShellState extends State<WorkspaceShell>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final _client = CoreClient();
  final _promptCtrl = TextEditingController();
  final _promptFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  final ValueNotifier<int> _auxRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _liveClockTick = ValueNotifier<int>(0);
  final ValueNotifier<bool> _showScrollToBottom = ValueNotifier<bool>(false);
  final ValueNotifier<double> _scrolledUnder = ValueNotifier<double>(0.0);

  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _flushTimer;
  Timer? _clockTicker;
  Timer? _happyTimer;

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
  bool _isHappy = false;
  bool _appPaused = false;
  bool _keepScreenAwake = true;
  bool _lastScreenOn = false;
  bool _loadingSessions = false;
  bool _loadingHistory = false;
  bool _loadingQuota = false;
  bool _sidebarCollapsed = false;
  bool _showAuxPane = false;
  int _auxTab = 0;
  bool _showMascots = true;
  PixelMascotStyle _mascotStyle = PixelMascotStyle.bugdroid;
  RefreshRateMode _refreshRateMode = RefreshRateMode.auto;
  String _chatDensity = 'comfortable';
  bool _showSlashMenu = false;
  bool _stepsMinimizedByUser = false;
  bool _stepsOrbExpanded = false;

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

  MascotMood get _mascotMood {
    if (_isStreaming) {
      final hasRunningTool = _messages.isNotEmpty &&
          _messages.last.role == 'agent' &&
          _messages.last.toolCalls.any((t) => !t.isCompleted && !t.isFailed);
      return hasRunningTool ? MascotMood.working : MascotMood.thinking;
    }
    if (_isHappy) return MascotMood.happy;
    return MascotMood.idle;
  }

  DateTime? _phaseStartedAt;
  DateTime? _turnStartedAt;
  String? _queuedPrompt;
  bool _hasDraftText = false;
  String _activePhaseLabel = '';

  int? _usageUsed;
  int? _usageSize;
  double? _lastCacheHitRate;
  int? _lastCacheReadTokens;
  int? _lastInputTokens;
  int? _lastOutputTokens;
  double? _lastOutputTokPerSec;
  double _liveEstOutputTokens = 0.0;
  int _liveDecodeAccumMs = 0;
  DateTime? _liveBurstStartedAt;
  DateTime? _liveBurstLastChunkAt;
  int? _hiddenHistoryCount;

  static double _estimateChunkTokens(String s) {
    var est = 0.0;
    for (final rune in s.runes) {
      final isCjk = (rune >= 0x4E00 && rune <= 0x9FFF) ||
          (rune >= 0x3400 && rune <= 0x4DBF) ||
          (rune >= 0x3040 && rune <= 0x30FF) ||
          (rune >= 0xAC00 && rune <= 0xD7AF);
      est += isCjk ? 0.65 : 0.26;
    }
    return est;
  }

  void _resetLiveMetrics() {
    _liveEstOutputTokens = 0.0;
    _liveDecodeAccumMs = 0;
    _liveBurstStartedAt = null;
    _liveBurstLastChunkAt = null;
  }

  void _clearSessionTelemetry() {
    _lastCacheHitRate = null;
    _lastCacheReadTokens = null;
    _lastInputTokens = null;
    _lastOutputTokens = null;
    _lastOutputTokPerSec = null;
    _resetLiveMetrics();
  }

  void _recordLiveChunk(String s) {
    if (s.isEmpty) return;
    final now = DateTime.now();
    _liveBurstStartedAt ??= now;
    _liveBurstLastChunkAt = now;
    _liveEstOutputTokens += _estimateChunkTokens(s);
  }

  void _pauseLiveBurst() {
    final started = _liveBurstStartedAt;
    if (started != null) {
      final end = _liveBurstLastChunkAt ?? DateTime.now();
      final delta = end.difference(started).inMilliseconds;
      _liveDecodeAccumMs += delta < 150 ? 150 : delta;
      _liveBurstStartedAt = null;
      _liveBurstLastChunkAt = null;
    }
  }

  double? _currentLiveTokPerSec() {
    if (!_isStreaming || _liveEstOutputTokens < 4.0) return null;
    var ms = _liveDecodeAccumMs;
    if (_liveBurstStartedAt != null) {
      final end = _liveBurstLastChunkAt ?? DateTime.now();
      final delta = end.difference(_liveBurstStartedAt!).inMilliseconds;
      ms += delta < 150 ? 150 : delta;
    }
    if (ms < 350) return null;
    return _liveEstOutputTokens / (ms / 1000.0);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _promptCtrl.addListener(_onPromptChanged);
    _scrollCtrl.addListener(_onScroll);
    _init();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused = state != AppLifecycleState.resumed;
    if (paused != _appPaused && mounted) {
      setState(() => _appPaused = paused);
    } else {
      _appPaused = paused;
    }
    _syncKeepScreenOn();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushTimer?.cancel();
    _clockTicker?.cancel();
    _happyTimer?.cancel();
    for (final t in _activeTimers) {
      t.localTimer?.cancel();
    }
    _client.setKeepScreenOn(false);
    _sub?.cancel();
    _scrollCtrl.removeListener(_onScroll);
    _promptCtrl.dispose();
    _promptFocus.dispose();
    _scrollCtrl.dispose();
    _auxRevision.dispose();
    _liveClockTick.dispose();
    _showScrollToBottom.dispose();
    _scrolledUnder.dispose();
    _client.dispose();
    super.dispose();
  }

  void _syncKeepScreenOn() {
    final want =
        !_appPaused && _keepScreenAwake && (_isStreaming || _activeTimers.isNotEmpty);
    if (want == _lastScreenOn) return;
    _lastScreenOn = want;
    _client.setKeepScreenOn(want);
  }

  void _triggerHappyBurst() {
    _happyTimer?.cancel();
    _isHappy = true;
    _happyTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _isHappy = false);
    });
  }

  void _notifyAux() {
    _auxRevision.value++;
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final offset = _scrollCtrl.offset;
    final dist = _scrollCtrl.position.maxScrollExtent - offset;
    final show = dist > 240 && _messages.isNotEmpty;
    if (show != _showScrollToBottom.value) {
      _showScrollToBottom.value = show;
    }
    final nextUnder = _messages.isEmpty ? 0.0 : (offset / 24.0).clamp(0.0, 1.0);
    if ((nextUnder - _scrolledUnder.value).abs() > 0.04) {
      _scrolledUnder.value = nextUnder;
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
    _sub = _client.events.listen(_handleEvent);
    final boot = await Future.wait<dynamic>([
      SharedPreferences.getInstance(),
      _client.startDaemon(),
    ]);
    final prefs = boot[0] as SharedPreferences;
    _workspace = prefs.getString('workspace') ?? '/sdcard';
    _skipPermissions = prefs.getBool('skip_permissions') ?? false;
    _savedModel = prefs.getString('saved_model');
    _savedMode = prefs.getString('saved_mode');
    _sidebarCollapsed = prefs.getBool('sidebar_collapsed') ?? false;
    _showMascots = prefs.getBool('show_mascots') ?? true;
    _keepScreenAwake = prefs.getBool('keep_screen_awake') ?? true;
    final styleStr = prefs.getString('mascot_style');
    if (styleStr != null) {
      _mascotStyle = PixelMascotStyle.values.firstWhere(
        (e) => e.name == styleStr,
        orElse: () => PixelMascotStyle.bugdroid,
      );
    }
    final rrStr = prefs.getString('refresh_rate_mode');
    if (rrStr != null) {
      _refreshRateMode = RefreshRateMode.values.firstWhere(
        (e) => e.name == rrStr,
        orElse: () => RefreshRateMode.auto,
      );
    }
    RefreshRateManager.instance.start(_refreshRateMode);
    _chatDensity = prefs.getString('chat_density') ?? 'comfortable';

    await _refreshStatus();

    if (_status.sessionActive) {
      final meta = await _client.getSessionMeta();
      if (meta != null && mounted) {
        setState(() => _meta = meta);
        unawaited(_refreshSessions());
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
    _syncClockTicker();
    _syncKeepScreenOn();
  }

  Future<void> _startAcpSession({bool silent = false}) async {
    try {
      final meta = await _client.startSession(
        workspace: _workspace,
        skipPermissions: _skipPermissions,
      );
      if (!mounted) return;
      _showScrollToBottom.value = false;
      _scrolledUnder.value = 0.0;
      setState(() {
        _meta = meta;
        _status = _status.copyWith(
          sessionActive: true,
          chrootMounted: true,
          sessionId: meta.sessionId,
          workspace: meta.workspace,
        );
        _messages.clear();
        _plan = const [];
        _stepsMinimizedByUser = false;
        _stepsOrbExpanded = false;
        _showAuxPane = false;
        _queuedPrompt = null;
        _turnStartedAt = null;
        _clearAllTimers();
        _clearSessionTelemetry();
        _hiddenHistoryCount = null;
        _currentSessionTitle = null;
      });
      _notifyAux();
      _syncKeepScreenOn();
      await _applySavedModelAndMode(meta);
      unawaited(_refreshSessions());
      unawaited(_refreshQuota());
    } catch (e) {
      _appendLog('[start session failed] $e');
      if (!silent && mounted) {
        _showSnack('启动 ACP 失败: $e');
      }
    }
  }

  Future<void> _applySavedModelAndMode(SessionMeta meta) async {
    final tasks = <Future<void>>[];
    if (_savedModel != null &&
        _savedModel!.isNotEmpty &&
        meta.models.any((m) => m.id == _savedModel) &&
        meta.currentModel != _savedModel) {
      tasks.add(() async {
        try {
          final updated = await _client.setModel(_savedModel!);
          if (mounted) setState(() => _meta = updated);
        } catch (_) {}
      }());
    }
    if (_savedMode != null &&
        _savedMode!.isNotEmpty &&
        meta.modes.any((m) => m.id == _savedMode) &&
        meta.currentMode != _savedMode) {
      tasks.add(() async {
        try {
          final updated = await _client.setMode(_savedMode!);
          if (mounted) setState(() => _meta = updated);
        } catch (_) {}
      }());
    }
    if (tasks.isNotEmpty) {
      await Future.wait(tasks);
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
      _showScrollToBottom.value = false;
      _scrolledUnder.value = 0.0;
      setState(() {
        _meta = meta;
        _messages.clear();
        _plan = const [];
        _stepsMinimizedByUser = false;
        _stepsOrbExpanded = false;
        _showAuxPane = false;
        _queuedPrompt = null;
        _turnStartedAt = null;
        _clearAllTimers();
        _clearSessionTelemetry();
        _hiddenHistoryCount = null;
        _pendingPermission = null;
        _currentSessionTitle = null;
        _usageUsed = null;
        _usageSize = null;
      });
      _notifyAux();
      unawaited(_refreshSessions());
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
      final results = await Future.wait<dynamic>([
        _client.loadSession(
          summary.sessionId,
          cwd: summary.cwd.isNotEmpty ? summary.cwd : _workspace,
        ),
        AttachmentCache.instance.loadForSession(summary.sessionId),
      ]);
      if (!mounted) return;
      final snap = results[0] as SessionLoadSnapshot;
      final cachedEntries = results[1] as List<CachedUserAttachments>;
      final usedCacheIdx = <int>{};
      var userSeqIdx = 0;

      final converted = snap.messages.asMap().entries.map((entry) {
        final i = entry.key;
        final m = entry.value;
        final isUser = m.role == 'user';
        final parsed = isUser
            ? parseUserMessageAttachments(m.text)
            : (cleanText: m.text, parsedAttachments: const <ChatAttachmentBadge>[]);

        final decodedImgs = <Uint8List>[];
        for (final ri in m.images) {
          if (ri.data.isEmpty) continue;
          try {
            decodedImgs.add(base64Decode(ri.data));
          } catch (_) {}
        }

        final fileBadges = List<ChatAttachmentBadge>.from(parsed.parsedAttachments);
        if (isUser && cachedEntries.isNotEmpty) {
          final norm = AttachmentCache.normText(parsed.cleanText);
          int? matchIdx;
          for (var ci = 0; ci < cachedEntries.length; ci++) {
            if (usedCacheIdx.contains(ci)) continue;
            if (norm.isNotEmpty && cachedEntries[ci].text == norm) {
              matchIdx = ci;
              break;
            }
          }
          if (matchIdx == null &&
              norm.isEmpty &&
              userSeqIdx < cachedEntries.length &&
              !usedCacheIdx.contains(userSeqIdx)) {
            matchIdx = userSeqIdx;
          }
          if (matchIdx != null) {
            usedCacheIdx.add(matchIdx);
            final cached = cachedEntries[matchIdx];
            if (decodedImgs.isEmpty && cached.images.isNotEmpty) {
              decodedImgs.addAll(cached.images);
            }
            for (final cf in cached.files) {
              final existingIdx = fileBadges.indexWhere(
                (f) => f.name.toLowerCase() == cf.name.toLowerCase(),
              );
              if (existingIdx >= 0) {
                if (fileBadges[existingIdx].sizeBytes == null &&
                    cf.sizeBytes != null) {
                  fileBadges[existingIdx] = ChatAttachmentBadge(
                    name: fileBadges[existingIdx].name,
                    mimeType: fileBadges[existingIdx].mimeType,
                    path: fileBadges[existingIdx].path ?? cf.path,
                    sizeBytes: cf.sizeBytes,
                    isBinary: fileBadges[existingIdx].isBinary,
                    saveFailed: fileBadges[existingIdx].saveFailed,
                  );
                }
              } else {
                fileBadges.add(cf);
              }
            }
          }
          userSeqIdx++;
        }

        return ChatMessage(
          id: 'hist_${summary.sessionId}_$i',
          role: m.role,
          text: parsed.cleanText,
          thought: m.thought,
          images: decodedImgs,
          fileAttachments: fileBadges,
          imageCount: decodedImgs.isNotEmpty ? decodedImgs.length : m.imageCount,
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

      _showScrollToBottom.value = false;
      _scrolledUnder.value = 0.0;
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
        _showAuxPane = false;
        _queuedPrompt = null;
        _turnStartedAt = null;
        _clearAllTimers();
        _clearSessionTelemetry();
        _usageUsed = snap.usageUsed;
        _usageSize = snap.usageSize;
        _lastCacheHitRate = snap.cacheHitRate;
        _lastCacheReadTokens = snap.cacheReadTokens;
        _lastInputTokens = snap.inputTokens;
        _lastOutputTokens = snap.outputTokens;
        _hiddenHistoryCount = snap.totalMessages > converted.length
            ? snap.totalMessages - converted.length
            : null;
        _isStreaming = false;
        _pendingPermission = null;
      });
      _stopPhaseTimer();
      _notifyAux();
      _syncKeepScreenOn();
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
    _syncClockTicker();
    _syncKeepScreenOn();
  }

  void _stopPhaseTimer() {
    _phaseStartedAt = null;
    _activePhaseLabel = '';
    _syncClockTicker();
    _syncKeepScreenOn();
  }

  void _syncClockTicker() {
    final needTicker = _isStreaming || _activeTimers.isNotEmpty;
    if (!needTicker) {
      _clockTicker?.cancel();
      _clockTicker = null;
      return;
    }
    _clockTicker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || (!_isStreaming && _activeTimers.isEmpty)) {
        _clockTicker?.cancel();
        _clockTicker = null;
        return;
      }
      _liveClockTick.value++;
      var timerTriggeredChanged = false;
      if (_activeTimers.isNotEmpty) {
        final now = DateTime.now();
        for (final t in _activeTimers) {
          if (t.isAgyTool &&
              !t.isCron &&
              t.fireAt != null &&
              !t.triggered &&
              !now.isBefore(t.fireAt!)) {
            t.triggered = true;
            timerTriggeredChanged = true;
          }
        }
      }
      if (timerTriggeredChanged) {
        _notifyAux();
        setState(() {});
      }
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
    _syncClockTicker();
    _syncKeepScreenOn();
    _notifyAux();
    _showSnack('已创建 ${formatCountdown(dur)} 后触发的定时任务');
  }

  void _cancelTimer(String id) {
    final idx = _activeTimers.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    setState(() {
      _activeTimers[idx].localTimer?.cancel();
      _activeTimers.removeAt(idx);
    });
    _syncClockTicker();
    _syncKeepScreenOn();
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
        _syncClockTicker();
        _syncKeepScreenOn();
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
      _syncClockTicker();
      _syncKeepScreenOn();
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
        final textChunk = (evt['text'] ?? '').toString();
        _recordLiveChunk(textChunk);
        _pendingTextBuf.write(textChunk);
        _scheduleFlush();
        break;
      case 'agent_thought_chunk':
        _startPhase('正在深度思考…');
        final thoughtChunk = (evt['text'] ?? '').toString();
        _recordLiveChunk(thoughtChunk);
        _pendingThoughtBuf.write(thoughtChunk);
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
          if (evt['cache_hit_rate'] is num) {
            _lastCacheHitRate = (evt['cache_hit_rate'] as num).toDouble();
          }
          if (evt['cache_read_tokens'] is num) {
            _lastCacheReadTokens = (evt['cache_read_tokens'] as num).toInt();
          }
          if (evt['input_tokens'] is num) {
            _lastInputTokens = (evt['input_tokens'] as num).toInt();
          }
          if (evt['output_tokens'] is num) {
            _lastOutputTokens = (evt['output_tokens'] as num).toInt();
          }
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
        _pauseLiveBurst();
        final turnElapsed = _turnStartedAt != null
            ? DateTime.now().difference(_turnStartedAt!)
            : null;
        _turnStartedAt = null;
        final queued = _queuedPrompt;
        _triggerHappyBurst();

        final outTok = evt['output_tokens'] is num
            ? (evt['output_tokens'] as num).toInt()
            : null;
        final inTok = evt['input_tokens'] is num
            ? (evt['input_tokens'] as num).toInt()
            : null;
        final crTok = evt['cache_read_tokens'] is num
            ? (evt['cache_read_tokens'] as num).toInt()
            : null;
        final hitRate = evt['cache_hit_rate'] is num
            ? (evt['cache_hit_rate'] as num).toDouble()
            : null;
        double? tokPerSec = evt['output_tok_per_sec'] is num
            ? (evt['output_tok_per_sec'] as num).toDouble()
            : null;
        if (tokPerSec == null &&
            _liveEstOutputTokens >= 4.0 &&
            _liveDecodeAccumMs >= 300) {
          tokPerSec = _liveEstOutputTokens / (_liveDecodeAccumMs / 1000.0);
        }
        _resetLiveMetrics();

        setState(() {
          _isStreaming = false;
          _queuedPrompt = null;
          if (hitRate != null) _lastCacheHitRate = hitRate;
          if (crTok != null) _lastCacheReadTokens = crTok;
          if (inTok != null) _lastInputTokens = inTok;
          if (outTok != null) _lastOutputTokens = outTok;
          if (tokPerSec != null) _lastOutputTokPerSec = tokPerSec;
          if (_messages.isNotEmpty && _messages.last.role == 'agent') {
            _messages.last.isStreaming = false;
            if (turnElapsed != null) {
              _messages.last.turnDuration = turnElapsed;
            }
            if (tokPerSec != null && tokPerSec > 0) {
              _messages.last.outputTokPerSec = tokPerSec;
            }
            if (hitRate != null) {
              _messages.last.cacheHitRate = hitRate;
            }
            if (outTok != null) {
              _messages.last.outputTokens = outTok;
            }
            if (crTok != null) {
              _messages.last.cacheReadTokens = crTok;
            }
            if (inTok != null) {
              _messages.last.inputTokens = inTok;
            }
          }
          if (_isPlanFinished) {
            _stepsOrbExpanded = false;
          }
        });
        _syncClockTicker();
        _syncKeepScreenOn();
        _notifyAux();
        unawaited(_refreshSessions());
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
        _resetLiveMetrics();
        final msg = (evt['message'] ?? '未知错误').toString();
        _appendLog('[error] $msg');
        setState(() {
          _isStreaming = false;
          _queuedPrompt = null;
        });
        _syncClockTicker();
        _syncKeepScreenOn();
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
      }
    });
    _syncClockTicker();
    _syncKeepScreenOn();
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
      _pauseLiveBurst();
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

    final sentImageBytes = atts
        .where((a) => a.isImage && a.previewBytes != null)
        .map((a) => a.previewBytes!)
        .toList();
    final fileBadges = atts
        .where((a) => !a.isImage)
        .map((a) => ChatAttachmentBadge(
              name: a.name,
              mimeType: a.mimeType,
              path: a.sourcePath,
              sizeBytes: a.sizeBytes,
              isBinary: a.isBinary,
            ))
        .toList();

    setState(() {
      _attachments.clear();
      _showSlashMenu = false;
      if (_isPlanFinished) {
        _plan = const [];
        _stepsOrbExpanded = false;
        _stepsMinimizedByUser = false;
      }
      _isStreaming = true;
      _isHappy = false;
      _turnStartedAt = DateTime.now();
      _resetLiveMetrics();
      _messages.add(ChatMessage(
        id: 'u_${DateTime.now().microsecondsSinceEpoch}',
        role: 'user',
        text: text,
        images: sentImageBytes,
        fileAttachments: fileBadges,
        imageCount: atts.where((a) => a.isImage).length,
        animateEntry: true,
      ));
      _messages.add(ChatMessage(
        id: 'a_${DateTime.now().microsecondsSinceEpoch}',
        role: 'agent',
        isStreaming: true,
        animateEntry: true,
      ));
    });
    unawaited(AttachmentCache.instance.recordUserMessage(
      sessionId: _meta.sessionId,
      userText: text,
      images: sentImageBytes,
      files: fileBadges,
    ));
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
                  sourcePath: a.sourcePath,
                ))
            .toList(),
      );
    } catch (e) {
      _stopPhaseTimer();
      if (mounted) setState(() => _isStreaming = false);
      _syncClockTicker();
      _syncKeepScreenOn();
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
        _showScrollToBottom.value = false;
      _scrolledUnder.value = 0.0;
        setState(() {
          _messages.clear();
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

  String _inferMimeType(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'mkv':
        return 'video/x-matroska';
      case 'webm':
        return 'video/webm';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'm4a':
        return 'audio/mp4';
      case 'pdf':
        return 'application/pdf';
      case 'zip':
        return 'application/zip';
      case 'apk':
        return 'application/vnd.android.package-archive';
      case 'json':
        return 'application/json';
      default:
        return 'application/octet-stream';
    }
  }

  Future<void> _pickAttachments() async {
    try {
      final res = await FilePicker.platform
          .pickFiles(allowMultiple: true, withData: false);
      if (res == null) return;
      for (final f in res.files) {
        final ext = (f.extension ?? '').toLowerCase();
        final isImage =
            const {'png', 'jpg', 'jpeg', 'webp', 'gif'}.contains(ext);
        final isTextExt = const {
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

        final srcPath = f.path;
        final hasFileOnDisk =
            srcPath != null && srcPath.isNotEmpty && File(srcPath).existsSync();
        int sizeBytes = f.size;
        if (sizeBytes <= 0 && hasFileOnDisk) {
          sizeBytes = File(srcPath).lengthSync();
        }

        if (isImage) {
          final bytes =
              f.bytes ?? (hasFileOnDisk ? await File(srcPath).readAsBytes() : null);
          if (bytes == null) continue;
          if (!mounted) return;
          setState(() {
            _attachments.add(PendingAttachment(
              name: f.name,
              mimeType: _inferMimeType(ext),
              base64Data: base64Encode(bytes),
              isImage: true,
              isBinary: false,
              sizeBytes: bytes.length,
              previewBytes: bytes,
              sourcePath: srcPath,
            ));
          });
        } else if (isTextExt && sizeBytes <= 256 * 1024) {
          final bytes =
              f.bytes ?? (hasFileOnDisk ? await File(srcPath).readAsBytes() : null);
          if (bytes == null) continue;
          if (!mounted) return;
          setState(() {
            _attachments.add(PendingAttachment(
              name: f.name,
              mimeType: 'text/plain',
              base64Data: utf8.decode(bytes, allowMalformed: true),
              isImage: false,
              isBinary: false,
              sizeBytes: bytes.length,
              sourcePath: srcPath,
            ));
          });
        } else {
          String b64 = '';
          if (!hasFileOnDisk) {
            final bytes = f.bytes;
            if (bytes == null) continue;
            sizeBytes = bytes.length;
            b64 = base64Encode(bytes);
          }
          if (!mounted) return;
          setState(() {
            _attachments.add(PendingAttachment(
              name: f.name,
              mimeType: _inferMimeType(ext),
              base64Data: b64,
              isImage: false,
              isBinary: true,
              sizeBytes: sizeBytes,
              sourcePath: srcPath,
            ));
          });
        }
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
      getCacheHitRate: () => _lastCacheHitRate,
      getCacheReadTokens: () => _lastCacheReadTokens,
      getInputTokens: () => _lastInputTokens,
      getOutputTokens: () => _lastOutputTokens,
      getOutputTokPerSec: () => _lastOutputTokPerSec,
      getLiveTokPerSec: _currentLiveTokPerSec,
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
      cacheHitRate: _lastCacheHitRate,
      cacheReadTokens: _lastCacheReadTokens,
      outputTokPerSec: _isStreaming
          ? (_currentLiveTokPerSec() ?? _lastOutputTokPerSec)
          : _lastOutputTokPerSec,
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
          mascotStyle: _mascotStyle,
          keepScreenAwake: _keepScreenAwake,
          refreshRateMode: _refreshRateMode,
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
          onMascotStyleChanged: (st) async {
            setState(() => _mascotStyle = st);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('mascot_style', st.name);
          },
          onKeepScreenAwakeChanged: (v) async {
            setState(() => _keepScreenAwake = v);
            _syncKeepScreenOn();
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('keep_screen_awake', v);
          },
          onRefreshRateModeChanged: (m) async {
            setState(() => _refreshRateMode = m);
            unawaited(RefreshRateManager.instance.setMode(m));
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('refresh_rate_mode', m.name);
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
    return 'AGY 对话';
  }

  String _compactModelPillLabel() {
    final id = _meta.currentModel;
    final full = _activeModelName();
    final baseName = full
        .replaceFirst(
          RegExp(r'\s*\((Low|Medium|High|XHigh|Max)\)\s*$', caseSensitive: false),
          '',
        )
        .trim();
    final effMatch = RegExp(r'-(low|medium|high|xhigh|max)$').firstMatch(id);
    if (effMatch != null) {
      final effLabel = kEffortShortLabels[effMatch.group(1)!];
      if (effLabel != null && effLabel.isNotEmpty) {
        return '$baseName · $effLabel';
      }
    }
    return baseName;
  }

  String _shortWorkspaceName() {
    final trimmed = _workspace.trim();
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? trimmed : parts.last;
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
    final bool showFloatingStepOrb = _hasActiveSteps && _stepsMinimizedByUser;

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
                    // Layer 0: DSH Go Calm Atmospheric Backdrop
                    const Positioned.fill(
                      child: DshCanvasBackdrop(),
                    ),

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
                                    showMascot: _showMascots,
                                    mascotStyle: _mascotStyle,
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
                                : ListView.builder(
                                      controller: _scrollCtrl,
                                      cacheExtent: 600,
                                      addAutomaticKeepAlives: false,
                                      addRepaintBoundaries: false,
                                      padding: const EdgeInsets.fromLTRB(
                                        6,
                                        66,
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
                        if (_pendingPermission != null)
                          _buildPermissionBanner(p, _pendingPermission!),
                        if (_showSlashMenu) _buildSlashMenu(p),
                        _buildComposer(p, width),
                      ],
                    ),

                    // Layer 2: Scroll-reactive DSH Go TopFade + Neural Stream Glow
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: ValueListenableBuilder<double>(
                          valueListenable: _scrolledUnder,
                          builder: (_, t, child) =>
                              Opacity(opacity: t, child: child),
                          child: Container(
                            height: 64,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  p.bg.withAlpha(235),
                                  p.bg.withAlpha(155),
                                  p.bg.withAlpha(0),
                                ],
                                stops: const [0.0, 0.58, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: NeuralAuraBar(active: _isStreaming),
                    ),

                    // Layer 3: DSH Go Floating Capsule Top Bar
                    Positioned(
                      top: 10,
                      left: 12,
                      right: 12,
                      child: _buildFloatingTopBar(
                        p,
                        showRail,
                        width,
                        quotaBadge,
                        showFloatingWorkbench,
                      ),
                    ),

                    // Layer 4: Floating Step Orb + Scroll-to-Bottom Floating Island
                    Positioned(
                      right: 16,
                      bottom: (_showMascots ||
                              _isStreaming ||
                              _hasActiveSteps ||
                              _activeTimers.isNotEmpty ||
                              _queuedPrompt != null)
                          ? 136
                          : 96,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _showScrollToBottom,
                        builder: (_, showBot, __) => Column(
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
                                        _stepsMinimizedByUser = false;
                                      }),
                                    )
                                  : const SizedBox.shrink(
                                      key: ValueKey('step_orb_off'),
                                    ),
                            ),
                            if (showFloatingStepOrb && showBot)
                              const SizedBox(height: 10),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 190),
                              switchInCurve: Curves.easeOutBack,
                              switchOutCurve: Curves.easeIn,
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: ScaleTransition(scale: anim, child: child),
                              ),
                              child: showBot
                                  ? SpringTap(
                                      key: const ValueKey('scroll_bot'),
                                      haptic: true,
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () =>
                                          _scrollToBottom(animate: true),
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

  Widget _buildFloatingTopBar(
    PrismPalette p,
    bool showRail,
    double viewportWidth,
    String? quotaBadge,
    bool workbenchOpen,
  ) {
    final activeItem =
        _quota.where((q) => !q.disabled && q.window == '5h').firstOrNull ??
            _quota.where((q) => !q.disabled).firstOrNull;
    final pct = (activeItem?.percent ?? 1.0).clamp(0.0, 1.0);
    final Color quotaDotColor = activeItem == null
        ? p.textMuted
        : (pct <= 0.15
            ? p.danger
            : (pct <= 0.35 ? p.warning : p.success));
    final String quotaLabel = _loadingQuota && _quota.isEmpty
        ? '…'
        : (quotaBadge ?? (viewportWidth >= 430 ? '工作台' : ''));
    final modelLabel = _compactModelPillLabel();
    final rawModelName = _activeModelName();
    final isDark = p.brightness == Brightness.dark;
    final pillBg = p.surface.withAlpha(isDark ? 236 : 244);

    return Row(
      children: [
        if (!showRail) ...[
          SpringTap(
            haptic: true,
            borderRadius: BorderRadius.circular(999),
            onTap: () => _scaffoldKey.currentState?.openDrawer(),
            child: DshGlassChrome(
              radius: 999,
              tintFill: pillBg,
              shadowScale: 0.68,
              child: SizedBox(
                width: 42,
                height: 42,
                child: Icon(Icons.menu_rounded, size: 19, color: p.textPrimary),
              ),
            ),
          ),
          const SizedBox(width: 7),
        ],

        // DSH Go Two-Line Glass Session Title Capsule
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: SpringTap(
              haptic: true,
              borderRadius: BorderRadius.circular(999),
              onTap: () => _openWorkbench(tab: workbenchOpen ? null : 0),
              child: DshGlassChrome(
                radius: 999,
                tintFill: pillBg,
                shadowScale: 0.68,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                child: SizedBox(
                  height: 42,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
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
                                height: 1.15,
                              ),
                            ),
                          ),
                          if (_loadingHistory) ...[
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.6,
                                color: p.accent,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 1.5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PulseDot(
                            color: _isStreaming
                                ? p.accent
                                : (_status.sessionActive
                                    ? p.success
                                    : p.warning),
                            pulse: _isStreaming,
                            size: 5.5,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              _isStreaming
                                  ? '生成中'
                                  : (_status.sessionActive
                                      ? '本机 · ${_shortWorkspaceName()}'
                                      : '未启动 ACP'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10.5,
                                height: 1.1,
                              ),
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
        ),
        const SizedBox(width: 7),

        // Right cluster: Model Pill + Quota/Workbench + New Chat
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SpringTap(
              haptic: true,
              borderRadius: BorderRadius.circular(999),
              onTap: _openModelPicker,
              child: DshGlassChrome(
                radius: 999,
                tintFill: pillBg,
                shadowScale: 0.68,
                padding: const EdgeInsets.fromLTRB(7, 0, 8, 0),
                child: SizedBox(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MiniPeriodicKeycap(
                        modelId: _meta.currentModel,
                        modelName: rawModelName,
                      ),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: viewportWidth >= 520
                              ? 145
                              : (viewportWidth >= 390 ? 84 : 62),
                        ),
                        child: Text(
                          modelLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 15,
                        color: p.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SpringTap(
              haptic: true,
              borderRadius: BorderRadius.circular(999),
              onTap: () => _openWorkbench(tab: workbenchOpen ? null : 0),
              child: DshGlassChrome(
                radius: 999,
                tintFill: workbenchOpen ? p.accent.withAlpha(32) : pillBg,
                borderColor: workbenchOpen ? p.accent.withAlpha(110) : null,
                shadowScale: 0.68,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(
                  height: 42,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_loadingQuota && _quota.isEmpty)
                        SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: p.accent,
                          ),
                        )
                      else
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                            color: quotaDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      if (quotaLabel.isNotEmpty) ...[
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
                    ],
                  ),
                ),
              ),
            ),
            if (!_status.sessionActive) ...[
              const SizedBox(width: 6),
              SpringTap(
                haptic: true,
                borderRadius: BorderRadius.circular(999),
                onTap: () => _startAcpSession(),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  alignment: Alignment.center,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.play_arrow_rounded, size: 15, color: Colors.white),
                      SizedBox(width: 2),
                      Text(
                        '启动',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            SpringTap(
              haptic: true,
              borderRadius: BorderRadius.circular(999),
              onTap: _newConversation,
              child: DshGlassChrome(
                radius: 999,
                tintFill: pillBg,
                shadowScale: 0.68,
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: p.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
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

  void _sendQueuedNow() {
    final q = _queuedPrompt;
    if (q == null || q.trim().isEmpty) return;
    HapticFeedback.lightImpact();
    _client.cancelTurn();
    _stopPhaseTimer();
    setState(() {
      _queuedPrompt = null;
      _isStreaming = false;
      _turnStartedAt = null;
      _resetLiveMetrics();
      if (_messages.isNotEmpty && _messages.last.role == 'agent') {
        _messages.last.isStreaming = false;
      }
    });
    _syncClockTicker();
    _syncKeepScreenOn();
    Future<void>.delayed(const Duration(milliseconds: 160), () {
      if (mounted && !_isStreaming) {
        _sendPrompt(q);
      }
    });
  }

  void _recallQueued() {
    final q = _queuedPrompt;
    setState(() => _queuedPrompt = null);
    if (q != null && q.isNotEmpty) {
      _promptCtrl.text = q;
      _promptCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: q.length),
      );
      _promptFocus.requestFocus();
    }
  }

  Widget _buildComposer(PrismPalette p, double viewportWidth) {
    final isDark = p.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 790),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Unified Single-Row Composer Dock + Same-Row Animated Pixel Mascot
                ComposerDockBar(
                  clockTick: _liveClockTick,
                  isStreaming: _isStreaming,
                  activePhaseLabel: _activePhaseLabel,
                  phaseStartedAt: _phaseStartedAt,
                  steps: _plan,
                  hasActiveSteps: _hasActiveSteps,
                  stepsMinimizedByUser: _stepsMinimizedByUser,
                  onMinimizeSteps: () =>
                      setState(() => _stepsMinimizedByUser = true),
                  onDismissSteps: () => setState(() => _plan = const []),
                  activeTimers: _activeTimers,
                  onCancelTimer: _cancelTimer,
                  onOpenTimersPanel: () => _openWorkbench(tab: 1),
                  queuedPrompt: _queuedPrompt,
                  onSendQueuedNow: _sendQueuedNow,
                  onRecallQueued: _recallQueued,
                  showMascot: _showMascots,
                  mascotStyle: _mascotStyle,
                  mascotMood: _mascotMood,
                  mascotPaused: _appPaused,
                  getLiveTokPerSec: _currentLiveTokPerSec,
                ),

                // DSH Go Concentric Frosted Glass Stadium Composer Capsule
                ListenableBuilder(
                  listenable: _promptFocus,
                  builder: (ctx, child) {
                    final prismActive = _promptFocus.hasFocus || _isStreaming;
                    return DshGlassChrome(
                      radius: 26,
                      blurSigma: 16,
                      shadowScale: prismActive ? 0.92 : 0.72,
                      borderColor: prismActive
                          ? p.accent.withAlpha(_isStreaming ? 160 : 115)
                          : null,
                      child: child!,
                    );
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                        SmoothReveal(
                          open: _attachments.isNotEmpty,
                          duration: PrismMotion.collapse,
                          child: _attachments.isEmpty
                              ? const SizedBox.shrink()
                              : Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(10, 8, 10, 2),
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
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.surfaceElevated,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: p.borderEtched,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (att.isImage &&
                                                  att.previewBytes != null)
                                                ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  child: Image.memory(
                                                    att.previewBytes!,
                                                    width: 22,
                                                    height: 22,
                                                    fit: BoxFit.cover,
                                                  ),
                                                )
                                              else
                                                Icon(
                                                  att.mimeType
                                                          .startsWith('video/')
                                                      ? Icons.videocam_outlined
                                                      : (att.isBinary
                                                          ? Icons
                                                              .insert_drive_file_outlined
                                                          : Icons
                                                              .description_outlined),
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
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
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
                        ),
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // Concentric 36dp '+' Circle
                              SpringTap(
                                haptic: true,
                                borderRadius: BorderRadius.circular(999),
                                onTap: _openComposerPlusSheet,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: p.surfaceElevated,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: p.borderEtched),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.add_rounded,
                                    size: 19,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),

                              // Expanding TextField (1-6 lines, 1.45 lineHeight)
                              Expanded(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 36),
                                  child: Center(
                                    heightFactor: 1.0,
                                    child: TextField(
                                      controller: _promptCtrl,
                                      focusNode: _promptFocus,
                                      minLines: 1,
                                      maxLines: 6,
                                      textInputAction: TextInputAction.newline,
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
                                          horizontal: 2,
                                          vertical: 7,
                                        ),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        hintText: _isStreaming
                                            ? '生成中 · 输入内容可排队发送…'
                                            : (_status.sessionActive
                                                ? '向 AGY 提问，或输入 / …'
                                                : '请先启动 ACP 或前往设置…'),
                                        hintStyle: TextStyle(
                                          color: p.placeholder,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),

                              // 512K Optical Context Ring
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: ContextRingButton(
                                  usedTokens: _usageUsed,
                                  maxTokens: _usageSize,
                                  onTap: _openContextQuotaSheet,
                                ),
                              ),

                              if (_isStreaming && _hasDraftText) ...[
                                const SizedBox(width: 4),
                                Tooltip(
                                  message: '排队发送（本轮完成后自动发）',
                                  child: SpringTap(
                                    haptic: true,
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () {
                                      final draft = _promptCtrl.text.trim();
                                      if (draft.isEmpty) return;
                                      HapticFeedback.selectionClick();
                                      _promptCtrl.clear();
                                      setState(() => _queuedPrompt = draft);
                                    },
                                    child: Container(
                                      width: 36,
                                      height: 36,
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
                              ],
                              const SizedBox(width: 4),

                              // Concentric 36dp Send / Stop Circle
                              SpringTap(
                                haptic: true,
                                borderRadius: BorderRadius.circular(999),
                                onTap: () {
                                  if (_isStreaming) {
                                    _client.cancelTurn();
                                    _stopPhaseTimer();
                                    _turnStartedAt = null;
                                    setState(() => _isStreaming = false);
                                    _syncClockTicker();
                                    _syncKeepScreenOn();
                                  } else {
                                    _sendPrompt();
                                  }
                                },
                                child: AnimatedContainer(
                                  duration: PrismMotion.of(
                                    context,
                                    PrismMotion.quick,
                                  ),
                                  curve: Curves.easeOutCubic,
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: _isStreaming
                                        ? p.danger
                                        : (_hasDraftText ||
                                                _attachments.isNotEmpty
                                            ? p.accent
                                            : p.surfaceElevated),
                                    borderRadius: BorderRadius.circular(
                                      _isStreaming ? 12 : 18,
                                    ),
                                    border: _isStreaming ||
                                            _hasDraftText ||
                                            _attachments.isNotEmpty
                                        ? null
                                        : Border.all(color: p.borderEtched),
                                  ),
                                  child: Icon(
                                    _isStreaming
                                        ? Icons.stop_rounded
                                        : Icons.arrow_upward_rounded,
                                    color: _isStreaming ||
                                            _hasDraftText ||
                                            _attachments.isNotEmpty
                                        ? Colors.white
                                        : p.textMuted,
                                    size: 19,
                                  ),
                                ),
                              ),
                            ],
                          ),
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
