import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core_client.dart';
import 'models/chat_models.dart';
import 'models/plugin_models.dart';
import 'pages/customizations_page.dart';
import 'pages/settings_page.dart';
import 'services/attachment_cache.dart';
import 'services/refresh_rate.dart';
import 'theme/prism_theme.dart';
import 'widgets/chat_widgets.dart';
import 'widgets/command_palette.dart';
import 'widgets/context_vial.dart';
import 'widgets/desktop_composer.dart';
import 'widgets/desktop_sidebar.dart';
import 'widgets/m3e_widgets.dart';
import 'widgets/mcp_app_webview.dart';
import 'widgets/model_picker_sheet.dart';
import 'widgets/overview_panel.dart';
import 'widgets/side_panel.dart';
import 'widgets/studio_home.dart';
import 'widgets/timer_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('[FlutterError] ${details.exceptionAsString()}');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[PlatformError] $error\n$stack');
    return true;
  };
  ErrorWidget.builder = (details) => Material(
        color: Colors.transparent,
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF18191D),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2C2E35)),
            ),
            child: const Text(
              '界面渲染异常，已自动隔离',
              style: TextStyle(color: Color(0xFFD5DAE5), fontSize: 12.5),
            ),
          ),
        ),
      );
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
    try {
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
    } catch (_) {}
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
      title: 'Antigravity',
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

  StreamSubscription<Map<String, dynamic>>? _sub;
  StreamSubscription<String>? _deepLinkSub;
  Timer? _flushTimer;
  Timer? _clockTicker;
  Timer? _mentionDebounce;

  final StringBuffer _pendingTextBuf = StringBuffer();
  final StringBuffer _pendingThoughtBuf = StringBuffer();

  EnvStatus _status = const EnvStatus();
  SessionMeta _meta = const SessionMeta();
  List<SessionSummary> _sessions = const [];
  List<PlanStep> _plan = const [];
  List<QuotaItem> _quota = const [];
  final List<ChatMessage> _messages = [];
  final List<PendingAttachment> _attachments = [];
  final List<AttachedAppContext> _attachedAppContexts = [];
  final List<ActiveScheduleTimer> _activeTimers = [];
  final List<String> _logs = [];

  // Desktop surfaces, plugins, MCP Apps & side panel state
  MainSurfaceKind _activeSurface = MainSurfaceKind.chat;
  CustomizationsData _customizations = const CustomizationsData();
  List<MarketplacePlugin> _marketplace = const [];
  List<McpAppTool> _mcpApps = const [];
  List<ProjectInfo> _projects = const [];
  List<ArtifactItem> _artifacts = const [];
  GitReviewData? _gitReview;
  bool _loadingCustomizations = false;
  bool _loadingMarketplace = false;
  bool _pendingAcpReload = false;
  int _customizationsInitialTab = 1;
  String? _customizationsTargetPlugin;
  McpAppTool? _activeGlobalPlugin;

  bool _overviewOpen = false;
  OverviewSectionPrefs _overviewPrefs = const OverviewSectionPrefs();

  final List<SidePanelTab> _sideTabs = [];
  int _sideTabIndex = 0;
  bool _sidePanelOpen = false;
  bool _sidePanelMaximized = false;
  int _sideTabSeq = 0;
  final Set<String> _autoOpenedToolIds = {};

  // Navigation history across sessions
  final List<SessionSummary> _navBackStack = [];
  final List<SessionSummary> _navForwardStack = [];

  // Composer autocomplete
  bool _showSlashMenu = false;
  bool _showMentionMenu = false;
  String _mentionQuery = '';
  List<WorkspaceFileEntry> _mentionFiles = const [];

  PendingPermission? _pendingPermission;
  String? _loginUrl;
  String _workspace = '/sdcard';
  String? _savedModel;
  String? _savedMode;
  String? _currentSessionTitle;
  String? _quotaError;
  bool _skipPermissions = false;

  bool _isStreaming = false;
  bool _appPaused = false;
  bool _keepScreenAwake = true;
  bool _lastScreenOn = false;
  bool _loadingSessions = false;
  bool _loadingHistory = false;
  bool _loadingQuota = false;
  bool _sidebarCollapsed = false;
  bool _startingSession = false;
  bool _reloadingSession = false;
  RefreshRateMode _refreshRateMode = RefreshRateMode.auto;
  String _chatDensity = 'comfortable';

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
    if (state == AppLifecycleState.resumed) {
      unawaited(_onAppResumed());
    }
  }

  Future<void> _onAppResumed() async {
    await _client.ensureConnected();
    if (!mounted) return;
    await _refreshStatus();
    if (_status.sessionActive && mounted) {
      unawaited(_refreshQuota());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushTimer?.cancel();
    _clockTicker?.cancel();
    _mentionDebounce?.cancel();
    for (final t in _activeTimers) {
      t.localTimer?.cancel();
    }
    _client.setKeepScreenOn(false);
    _sub?.cancel();
    _deepLinkSub?.cancel();
    _scrollCtrl.removeListener(_onScroll);
    _promptCtrl.removeListener(_onPromptChanged);
    _promptCtrl.dispose();
    _promptFocus.dispose();
    _scrollCtrl.dispose();
    _auxRevision.dispose();
    _liveClockTick.dispose();
    _showScrollToBottom.dispose();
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
  }

  void _onPromptChanged() {
    final text = _promptCtrl.text;
    final shouldShowSlash = text.startsWith('/') && !text.contains(' ');
    final hasDraft = text.trim().isNotEmpty;

    bool shouldShowMention = false;
    String nextMentionQuery = '';
    final cursor = _promptCtrl.selection.baseOffset;
    final prefix = (cursor >= 0 && cursor <= text.length)
        ? text.substring(0, cursor)
        : text;
    final mentionMatch = RegExp(r'(?:^|\s)@([^\s]*)$').firstMatch(prefix);
    if (!shouldShowSlash && mentionMatch != null) {
      shouldShowMention = true;
      nextMentionQuery = mentionMatch.group(1) ?? '';
    }

    if (shouldShowSlash != _showSlashMenu ||
        shouldShowMention != _showMentionMenu ||
        nextMentionQuery != _mentionQuery ||
        hasDraft != _hasDraftText) {
      setState(() {
        _showSlashMenu = shouldShowSlash;
        _showMentionMenu = shouldShowMention;
        _mentionQuery = nextMentionQuery;
        _hasDraftText = hasDraft;
      });
    }

    if (shouldShowMention) {
      _mentionDebounce?.cancel();
      _mentionDebounce = Timer(const Duration(milliseconds: 180), () async {
        try {
          final files = await _client.listWorkspaceFiles(
            dir: _workspace,
            query: nextMentionQuery,
          );
          if (mounted) setState(() => _mentionFiles = files);
        } catch (_) {}
      });
    }
  }

  Future<void> _init() async {
    _client.bindNativeCallbacks();
    _sub = _client.events.listen(_handleEvent);
    _deepLinkSub = _client.deepLinks.listen(_handleUriLink);

    SharedPreferences? prefs;
    String? initialLink;
    try {
      final boot = await Future.wait<dynamic>([
        SharedPreferences.getInstance(),
        _client.startDaemon(),
        CoreClient.getInitialDeepLink(),
      ]);
      prefs = boot[0] as SharedPreferences;
      initialLink = boot[2] as String?;
    } catch (e) {
      _appendLog('[init error] $e');
    }

    if (prefs != null) {
      _workspace = prefs.getString('workspace') ?? '/sdcard';
      _skipPermissions = prefs.getBool('skip_permissions') ?? false;
      _savedModel = prefs.getString('saved_model');
      _savedMode = prefs.getString('saved_mode');
      _sidebarCollapsed = prefs.getBool('sidebar_collapsed') ?? false;
      _keepScreenAwake = prefs.getBool('keep_screen_awake') ?? true;
      _overviewPrefs = OverviewSectionPrefs(
        showArtifacts: prefs.getBool('ov_artifacts') ?? true,
        showSteps: prefs.getBool('ov_steps') ?? true,
        showModifiedFiles: prefs.getBool('ov_modified') ?? false,
        showBackgroundTasks: prefs.getBool('ov_tasks') ?? true,
        showUploads: prefs.getBool('ov_uploads') ?? false,
      );

      final rrStr = prefs.getString('refresh_rate_mode');
      if (rrStr != null) {
        _refreshRateMode = RefreshRateMode.values.firstWhere(
          (e) => e.name == rrStr,
          orElse: () => RefreshRateMode.auto,
        );
      }
      _chatDensity = prefs.getString('chat_density') ?? 'comfortable';
    }

    RefreshRateManager.instance.start(_refreshRateMode);

    await _refreshStatus();

    try {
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
    } catch (e) {
      _appendLog('[session boot error] $e');
    }

    unawaited(_refreshCustomizationsAndApps());
    unawaited(_refreshWorkspaceMeta());

    if (initialLink != null && initialLink.isNotEmpty) {
      _handleUriLink(initialLink);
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

  Future<void> _refreshCustomizationsAndApps() async {
    if (!_status.rootfsInstalled || !_status.chrootMounted) return;
    if (_loadingCustomizations) return;
    setState(() {
      _loadingCustomizations = true;
      _loadingMarketplace = _marketplace.isEmpty;
    });
    try {
      final cust = await _client.getCustomizations(workspace: _workspace);
      if (mounted) setState(() => _customizations = cust);
    } catch (e) {
      _appendLog('[customizations error] $e');
    } finally {
      if (mounted) setState(() => _loadingCustomizations = false);
    }

    // Fetch Marketplace + MCP Apps in parallel without blocking customizations
    unawaited(() async {
      try {
        final mp = await _client.getMarketplace();
        if (mounted) setState(() => _marketplace = mp);
      } catch (_) {} finally {
        if (mounted) setState(() => _loadingMarketplace = false);
      }
    }());

    unawaited(() async {
      try {
        final apps = await _client.discoverMcpApps(workspace: _workspace);
        if (mounted) setState(() => _mcpApps = apps);
      } catch (_) {}
    }());
  }

  Future<void> _refreshWorkspaceMeta() async {
    if (!_status.rootfsInstalled || !_status.chrootMounted) return;
    unawaited(() async {
      try {
        final pr = await _client.listProjects();
        if (mounted) setState(() => _projects = pr);
      } catch (_) {}
    }());
    unawaited(() async {
      try {
        final git = await _client.getGitReview(workspace: _workspace);
        if (mounted) setState(() => _gitReview = git);
      } catch (_) {}
    }());
    final sid = _meta.sessionId;
    if (sid.isNotEmpty) {
      unawaited(() async {
        try {
          final arts = await _client.listArtifacts(sessionId: sid);
          if (mounted) setState(() => _artifacts = arts);
        } catch (_) {}
      }());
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
    if (_startingSession) return;
    _startingSession = true;
    try {
      final meta = await _client.startSession(
        workspace: _workspace,
        skipPermissions: _skipPermissions,
      );
      if (!mounted) return;
      _showScrollToBottom.value = false;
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
        _artifacts = const [];
        _queuedPrompt = null;
        _turnStartedAt = null;
        _pendingAcpReload = false;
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
      unawaited(_refreshCustomizationsAndApps());
      unawaited(_refreshWorkspaceMeta());
    } catch (e) {
      _appendLog('[start session failed] $e');
      if (!silent && mounted) {
        _showSnack('启动 ACP 失败: $e');
      }
    } finally {
      _startingSession = false;
    }
  }

  Future<void> _reloadAcpSession() async {
    if (_reloadingSession) return;
    _reloadingSession = true;
    try {
      if (!await _confirmInterruptIfNeeded('重载 ACP 会话')) return;
      await _startAcpSession();
      if (mounted) _showSnack('已重载 ACP 会话并应用最新插件/MCP 配置');
    } finally {
      _reloadingSession = false;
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
    setState(() => _activeSurface = MainSurfaceKind.chat);
    if (!_status.sessionActive) {
      await _startAcpSession();
      return;
    }
    if (!await _confirmInterruptIfNeeded('新建对话')) return;
    try {
      final meta = await _client.newSession(workspace: _workspace);
      if (!mounted) return;
      _showScrollToBottom.value = false;
      setState(() {
        _meta = meta;
        _messages.clear();
        _plan = const [];
        _artifacts = const [];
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
      unawaited(_refreshWorkspaceMeta());
    } catch (e) {
      _showSnack('新建对话失败: $e');
    }
  }

  Future<void> _loadConversation(
    SessionSummary summary, {
    bool recordHistory = true,
  }) async {
    setState(() => _activeSurface = MainSurfaceKind.chat);
    if (_loadingHistory) return;
    if (summary.sessionId == _meta.sessionId && _messages.isNotEmpty) return;
    if (!await _confirmInterruptIfNeeded('切换历史对话')) return;

    if (recordHistory && _meta.sessionId.isNotEmpty) {
      _navBackStack.add(SessionSummary(
        sessionId: _meta.sessionId,
        title: _resolveHeaderTitle(),
        cwd: _workspace,
        updatedAt: DateTime.now().toIso8601String(),
      ));
      if (_navBackStack.length > 20) _navBackStack.removeAt(0);
      _navForwardStack.clear();
    }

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
      unawaited(_refreshWorkspaceMeta());
    } catch (e) {
      _showSnack('加载历史记录失败: $e');
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _navigateBack() {
    if (_activeSurface != MainSurfaceKind.chat) {
      setState(() => _activeSurface = MainSurfaceKind.chat);
      return;
    }
    if (_navBackStack.isEmpty) return;
    final target = _navBackStack.removeLast();
    if (_meta.sessionId.isNotEmpty) {
      _navForwardStack.add(SessionSummary(
        sessionId: _meta.sessionId,
        title: _resolveHeaderTitle(),
        cwd: _workspace,
        updatedAt: DateTime.now().toIso8601String(),
      ));
    }
    _loadConversation(target, recordHistory: false);
  }

  void _navigateForward() {
    if (_navForwardStack.isEmpty) return;
    final target = _navForwardStack.removeLast();
    if (_meta.sessionId.isNotEmpty) {
      _navBackStack.add(SessionSummary(
        sessionId: _meta.sessionId,
        title: _resolveHeaderTitle(),
        cwd: _workspace,
        updatedAt: DateTime.now().toIso8601String(),
      ));
    }
    _loadConversation(target, recordHistory: false);
  }

  // --- Side Panel & URI Deep Link Management ---

  void _openOrFocusSideTab(SidePanelTab newTab) {
    setState(() {
      _sidePanelOpen = true;
      if (newTab.isPreview) {
        final prevIdx = _sideTabs.indexWhere((t) => t.isPreview);
        if (prevIdx >= 0) {
          _sideTabs[prevIdx] = newTab;
          _sideTabIndex = prevIdx;
          return;
        }
      }
      if (newTab.kind == SidePanelTabKind.review) {
        final existing =
            _sideTabs.indexWhere((t) => t.kind == SidePanelTabKind.review);
        if (existing >= 0) {
          _sideTabIndex = existing;
          return;
        }
      } else if (newTab.kind == SidePanelTabKind.fileView &&
          newTab.filePath != null) {
        final existing =
            _sideTabs.indexWhere((t) => t.filePath == newTab.filePath);
        if (existing >= 0) {
          _sideTabIndex = existing;
          return;
        }
      } else if (newTab.kind == SidePanelTabKind.artifact &&
          newTab.artifactPath != null) {
        final existing =
            _sideTabs.indexWhere((t) => t.artifactPath == newTab.artifactPath);
        if (existing >= 0) {
          _sideTabIndex = existing;
          return;
        }
      } else if (newTab.kind == SidePanelTabKind.mcpApp &&
          newTab.mcpAppTool != null) {
        final existing = _sideTabs.indexWhere((t) =>
            t.kind == SidePanelTabKind.mcpApp &&
            t.mcpAppTool?.serverKey == newTab.mcpAppTool!.serverKey &&
            t.mcpAppTool?.toolName == newTab.mcpAppTool!.toolName &&
            t.filePath == newTab.filePath);
        if (existing >= 0) {
          _sideTabs[existing].mcpInitialArgs = newTab.mcpInitialArgs;
          _sideTabs[existing].mcpInitialResult = newTab.mcpInitialResult;
          _sideTabIndex = existing;
          return;
        }
      } else if (newTab.kind == SidePanelTabKind.sidecar &&
          newTab.sidecarId != null) {
        final existing = _sideTabs.indexWhere((t) =>
            t.kind == SidePanelTabKind.sidecar &&
            t.sidecarId == newTab.sidecarId);
        if (existing >= 0) {
          _sideTabIndex = existing;
          return;
        }
      }
      _sideTabs.add(newTab);
      _sideTabIndex = _sideTabs.length - 1;
    });
  }

  void _addNewSideTab() {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.newTab,
      title: 'New Tab',
    ));
  }

  void _openReviewInSidePanel() {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.review,
      title: 'Review',
    ));
  }

  void _openFilesInSidePanel() {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.files,
      title: 'Files',
    ));
  }

  void _openTerminalInSidePanel() {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.terminal,
      title: 'Terminal',
    ));
  }

  void _openBrowserInSidePanel(String url) {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.browser,
      title: Uri.tryParse(url)?.host ?? 'Browser',
      url: url,
    ));
  }

  Future<void> _openFileInSidePanel(String path, {bool preview = true}) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final base = trimmed.split('/').last;
    final dotIdx = base.lastIndexOf('.');
    final ext = dotIdx >= 0 ? base.substring(dotIdx).toLowerCase() : '';

    // Check if an enabled MCP App file viewer claims this extension
    final fileApp = _mcpApps
        .where((a) =>
            a.entrypoints.any(
                (e) => e.type == 'file' && e.extensions.contains(ext)))
        .firstOrNull;
    if (fileApp != null) {
      try {
        final opaqueUri = await _client.registerOpaqueFile(trimmed);
        if (!mounted) return;
        _sideTabSeq++;
        _openOrFocusSideTab(SidePanelTab(
          id: 'tab_$_sideTabSeq',
          kind: SidePanelTabKind.mcpApp,
          title: base,
          filePath: trimmed,
          mcpAppTool: fileApp,
          mcpInitialArgs: {
            'file': {'name': base, 'resourceUri': opaqueUri},
          },
          isPreview: preview,
        ));
        return;
      } catch (_) {}
    }

    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.fileView,
      title: base.isNotEmpty ? base : trimmed,
      filePath: trimmed,
      isPreview: preview,
    ));
  }

  void _openArtifactInSidePanel(ArtifactItem artifact) {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.artifact,
      title: artifact.title,
      artifactPath: artifact.path,
    ));
  }

  void _openMcpAppInSidePanel(
    McpAppTool app, {
    Map<String, dynamic>? initialArgs,
    Map<String, dynamic>? initialResult,
  }) {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.mcpApp,
      title: app.labelFor('aux_pane'),
      mcpAppTool: app,
      mcpInitialArgs: initialArgs,
      mcpInitialResult: initialResult,
    ));
  }

  void _openSidecarInSidePanel(
    InstalledPluginInfo plugin,
    PluginSidecarInfo sidecar,
    SidecarViewInfo view,
  ) {
    _sideTabSeq++;
    _openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.sidecar,
      title: view.title.isNotEmpty ? view.title : sidecar.displayName,
      sidecarId: sidecar.id,
      sidecarDir: sidecar.sidecarDir,
      sidecarViewPath: view.path,
    ));
  }

  void _handleUriLink(String href) {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return;

    if (trimmed.startsWith('sidecar://')) {
      final rest = trimmed.substring('sidecar://'.length);
      final slashIdx = rest.indexOf('/');
      // Try matching plugin/sidecar or standalone sidecar
      for (final pl in _customizations.plugins.where((p) => p.enabled)) {
        for (final sc in pl.sidecars) {
          if (rest.startsWith(sc.id)) {
            final viewPath = rest.length > sc.id.length
                ? rest.substring(sc.id.length)
                : '/';
            final view = sc.views.firstOrNull ??
                SidecarViewInfo(
                    path: viewPath,
                    entrypoint: 'SIDECAR_UI_ENTRYPOINT_AUX_PANE',
                    title: sc.displayName);
            _openSidecarInSidePanel(pl, sc, view);
            return;
          }
        }
      }
      final fallbackId = slashIdx > 0 ? rest.substring(0, slashIdx) : rest;
      _showSnack('未找到已启用的 Sidecar：$fallbackId');
      return;
    }

    if (trimmed.startsWith('customization://')) {
      final dir = trimmed.substring('customization://'.length).split('?').first;
      setState(() {
        _activeSurface = MainSurfaceKind.customizations;
        _customizationsInitialTab = 1;
        _customizationsTargetPlugin = dir;
      });
      return;
    }

    if (trimmed.startsWith('antigravity://')) {
      if (trimmed.contains('/marketplaces/')) {
        final after = trimmed.split('/marketplaces/').last;
        final segs = after.split('/');
        if (segs.length >= 3 && segs[1] == 'plugins') {
          final id = segs[2].split(RegExp(r'[?#]')).first;
          setState(() {
            _activeSurface = MainSurfaceKind.customizations;
            _customizationsInitialTab = 0;
            _customizationsTargetPlugin = id;
          });
          return;
        }
      }
      if (trimmed.startsWith('antigravity://plugin/')) {
        final id = trimmed
            .substring('antigravity://plugin/'.length)
            .split(RegExp(r'[?#]'))
            .first;
        setState(() {
          _activeSurface = MainSurfaceKind.customizations;
          _customizationsInitialTab = 0;
          _customizationsTargetPlugin = id;
        });
        return;
      }
      setState(() {
        _activeSurface = MainSurfaceKind.customizations;
        _customizationsInitialTab = 0;
        _customizationsTargetPlugin = null;
      });
      return;
    }

    if (trimmed.startsWith('file://')) {
      _openFileInSidePanel(trimmed.substring('file://'.length));
      return;
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      _openBrowserInSidePanel(trimmed);
      return;
    }

    if (trimmed.startsWith('/')) {
      _openFileInSidePanel(trimmed);
    }
  }

  void _quoteTextToComposer(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final quoted = clean
        .split('\n')
        .take(12)
        .map((l) => '> $l')
        .join('\n');
    final existing = _promptCtrl.text;
    _promptCtrl.text =
        existing.isEmpty ? '$quoted\n\n' : '$existing\n$quoted\n\n';
    _promptCtrl.selection = TextSelection.fromPosition(
      TextPosition(offset: _promptCtrl.text.length),
    );
    _promptFocus.requestFocus();
    _showSnack('已引用到输入框');
  }

  // --- Timers & Streaming ---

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
        setState(() => _plan = steps);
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
            if (outTok != null) _messages.last.outputTokens = outTok;
            if (crTok != null) _messages.last.cacheReadTokens = crTok;
            if (inTok != null) _messages.last.inputTokens = inTok;
          }
        });
        _syncClockTicker();
        _syncKeepScreenOn();
        _notifyAux();
        unawaited(_refreshSessions());
        unawaited(_refreshWorkspaceMeta());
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
    final isSuccess = lowerStatus == 'completed' ||
        lowerStatus == 'done' ||
        lowerStatus == 'success';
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

    // Auto-open aux_pane MCP App when tool completes cleanly
    if (isSuccess && _mcpApps.isNotEmpty && !_autoOpenedToolIds.contains(id)) {
      final hay = '$title $id ${kind ?? ''}'.toLowerCase();
      final matched = _mcpApps
          .where((a) => a.hasAuxPane && hay.contains(a.toolName.toLowerCase()))
          .firstOrNull;
      if (matched != null) {
        _autoOpenedToolIds.add(id);
        Map<String, dynamic>? args;
        Map<String, dynamic>? result;
        if (rawInVal is Map) args = Map<String, dynamic>.from(rawInVal);
        if (rawOutVal is Map) {
          result = Map<String, dynamic>.from(rawOutVal);
        } else if (rawOutVal != null) {
          result = {
            'content': [
              {'type': 'text', 'text': rawOutVal.toString()}
            ]
          };
        }
        _openMcpAppInSidePanel(matched, initialArgs: args, initialResult: result);
      }
    }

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
    var text = (overrideText ?? _promptCtrl.text).trim();
    if (text.isEmpty &&
        _attachments.isEmpty &&
        _attachedAppContexts.isEmpty) {
      return;
    }

    if (text.startsWith('/') && overrideText == null) {
      final handled = await _handleSlashCommand(text);
      if (handled) {
        _promptCtrl.clear();
        return;
      }
    }

    if (!_status.sessionActive) {
      _showSnack('请先点击右上角「Start ACP」或前往 Settings 完成初始化。');
      return;
    }

    if (_attachedAppContexts.isNotEmpty) {
      final ctxBuf = StringBuffer();
      for (final ac in _attachedAppContexts) {
        ctxBuf.writeln('[Attached context from ${ac.label}]');
        ctxBuf.writeln(ac.text);
        ctxBuf.writeln('[End attached context]');
      }
      text = '${ctxBuf.toString()}\n$text'.trim();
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
      _activeSurface = MainSurfaceKind.chat;
      _attachments.clear();
      _attachedAppContexts.clear();
      _showSlashMenu = false;
      _showMentionMenu = false;
      if (_isPlanFinished) _plan = const [];
      _isStreaming = true;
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
      case '/plugin':
      case '/plugins':
        setState(() {
          _activeSurface = MainSurfaceKind.customizations;
          _customizationsInitialTab = 1;
          _customizationsTargetPlugin = null;
        });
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
    showGoogleModelPicker(
      context: context,
      meta: _meta,
      onSelectModel: (id) async {
        try {
          final updated = await _client.setModel(id);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_model', id);
          _savedModel = id;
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
          _savedMode = id;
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
        (_meta.currentModel.isNotEmpty ? _meta.currentModel : 'Select Model');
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
          keepScreenAwake: _keepScreenAwake,
          refreshRateMode: _refreshRateMode,
          chatDensity: _chatDensity,
          logs: _logs,
          loginUrl: _loginUrl,
          onThemeChanged: widget.onThemeChanged,
          onFontChanged: widget.onFontChanged,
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
            unawaited(_refreshWorkspaceMeta());
            unawaited(_refreshCustomizationsAndApps());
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

  Future<void> _switchProjectPath(String ws) async {
    final trimmed = ws.trim();
    if (trimmed.isEmpty) return;
    setState(() => _workspace = trimmed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('workspace', trimmed);
    unawaited(_refreshWorkspaceMeta());
    unawaited(_refreshCustomizationsAndApps());
    await _newConversation();
  }

  Future<void> _promptChangeWorkspace() async {
    final ctrl = TextEditingController(text: _workspace);
    const presets = [
      '/workspace',
      '/workspace/agy-mobile',
      '/sdcard',
      '/sdcard/Download',
      '/root',
    ];
    final p = PrismPalette.of(context);

    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Workspace / Project'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets
                    .map((dir) => ActionChip(
                          label: Text(
                            dir,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11.5,
                              color: p.textPrimary,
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
                  labelText: 'Chroot Directory Path',
                  hintText: '/sdcard',
                ),
                onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('切换工作区'),
          ),
        ],
      ),
    );
    if (res != null && res.isNotEmpty) {
      await _switchProjectPath(res);
    }
  }

  void _openComposerPlusMenu() {
    HapticFeedback.selectionClick();
    final p = PrismPalette.of(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surfaceElevated,
      builder: (sheetCtx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: Icon(Icons.attach_file_rounded, color: p.accent),
              title: const Text('Attach Images or Files'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickAttachments();
              },
            ),
            ListTile(
              leading: Icon(Icons.alternate_email_rounded, color: p.accent),
              title: const Text('Mention File, Rule, or MCP (@)'),
              onTap: () {
                Navigator.pop(sheetCtx);
                final cur = _promptCtrl.text;
                _promptCtrl.text = '$cur@';
                _promptCtrl.selection = TextSelection.fromPosition(
                  TextPosition(offset: _promptCtrl.text.length),
                );
                _promptFocus.requestFocus();
              },
            ),
            ListTile(
              leading: Icon(Icons.bolt_rounded, color: p.accent),
              title: const Text('Slash Commands & Skills (/)'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _promptCtrl.text = '/';
                _promptCtrl.selection = TextSelection.fromPosition(
                  const TextPosition(offset: 1),
                );
                _promptFocus.requestFocus();
              },
            ),
            ListTile(
              leading: Icon(Icons.schedule_rounded, color: p.accent),
              title: const Text('Schedule Automation'),
              onTap: () {
                Navigator.pop(sheetCtx);
                setState(() => _activeSurface = MainSurfaceKind.automations);
              },
            ),
            ListTile(
              leading: Icon(Icons.extension_outlined, color: p.accent),
              title: const Text('Plugins & Customizations'),
              onTap: () {
                Navigator.pop(sheetCtx);
                setState(() {
                  _activeSurface = MainSurfaceKind.customizations;
                  _customizationsInitialTab = 1;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openCommandPalette() {
    showCommandPalette(
      context: context,
      client: _client,
      workspace: _workspace,
      sessions: _sessions,
      plugins: _customizations.plugins,
      skills: _customizations.skills,
      onNewConversation: _newConversation,
      onOpenCustomizations: ({int tab = 1, String? pluginId}) {
        setState(() {
          _activeSurface = MainSurfaceKind.customizations;
          _customizationsInitialTab = tab;
          _customizationsTargetPlugin = pluginId;
        });
      },
      onOpenReview: _openReviewInSidePanel,
      onOpenFiles: _openFilesInSidePanel,
      onOpenTerminal: _openTerminalInSidePanel,
      onOpenSettings: _openSettings,
      onSelectSession: (s) => _loadConversation(s),
      onOpenFile: (path) => _openFileInSidePanel(path),
      onRunSkill: (cmd) {
        setState(() => _activeSurface = MainSurfaceKind.chat);
        _promptCtrl.text = cmd;
        _promptCtrl.selection =
            TextSelection.fromPosition(TextPosition(offset: cmd.length));
        _promptFocus.requestFocus();
      },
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

  void _scrollToBottom({bool animate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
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
      return 'New Conversation ($shortId)';
    }
    return 'New Conversation';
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

  List<({InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view})>
      _collectAuxPaneSidecars() {
    final list =
        <({InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view})>[];
    for (final pl in _customizations.plugins.where((p) => p.enabled)) {
      for (final sc in pl.sidecars.where((s) => s.hasWebUi)) {
        for (final v in sc.views) {
          if (v.entrypoint == 'SIDECAR_UI_ENTRYPOINT_AUX_PANE' ||
              v.entrypoint.isEmpty) {
            list.add((plugin: pl, sidecar: sc, view: v));
          }
        }
      }
    }
    return list;
  }

  Future<void> _saveOverviewPrefs(OverviewSectionPrefs next) async {
    setState(() => _overviewPrefs = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ov_artifacts', next.showArtifacts);
    await prefs.setBool('ov_steps', next.showSteps);
    await prefs.setBool('ov_modified', next.showModifiedFiles);
    await prefs.setBool('ov_tasks', next.showBackgroundTasks);
    await prefs.setBool('ov_uploads', next.showUploads);
  }

  void _toggleOverview(bool isWide) {
    if (!isWide) {
      showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (ctx) => _buildOverviewWidget(
          isSheet: true,
          closeOverlay: () => Navigator.pop(ctx),
        ),
      );
      return;
    }
    setState(() => _overviewOpen = !_overviewOpen);
  }

  Widget _buildOverviewWidget({
    required bool isSheet,
    required VoidCallback closeOverlay,
  }) {
    final uploads = <String>[];
    for (final m in _messages.where((m) => m.role == 'user')) {
      for (final f in m.fileAttachments) {
        if (!uploads.contains(f.name)) uploads.add(f.name);
      }
    }
    return OverviewPanel(
      isSheet: isSheet,
      gitReview: _gitReview,
      artifacts: _artifacts,
      plan: _plan,
      activeTimers: _activeTimers,
      uploadedFiles: uploads,
      auxPaneApps: _mcpApps.where((a) => a.hasAuxPane).toList(),
      auxPaneSidecars: _collectAuxPaneSidecars(),
      sectionPrefs: _overviewPrefs,
      onSectionPrefsChanged: _saveOverviewPrefs,
      onOpenReview: () {
        closeOverlay();
        _openReviewInSidePanel();
      },
      onOpenFiles: () {
        closeOverlay();
        _openFilesInSidePanel();
      },
      onOpenTerminal: () {
        closeOverlay();
        _openTerminalInSidePanel();
      },
      onOpenCustomizations: () {
        closeOverlay();
        setState(() {
          _activeSurface = MainSurfaceKind.customizations;
          _customizationsInitialTab = 1;
        });
      },
      onOpenArtifact: (a) {
        closeOverlay();
        _openArtifactInSidePanel(a);
      },
      onOpenMcpApp: (app) {
        closeOverlay();
        _openMcpAppInSidePanel(app);
      },
      onOpenSidecar: (pl, sc, v) {
        closeOverlay();
        _openSidecarInSidePanel(pl, sc, v);
      },
      onCancelTimer: _cancelTimer,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PrismPalette.of(context);
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 840;
    final quotaBadge = _compactQuotaSummary();
    final globalApps = _mcpApps.where((a) => a.hasGlobal).toList();
    final auxApps = _mcpApps.where((a) => a.hasAuxPane).toList();
    final auxSidecars = _collectAuxPaneSidecars();

    Widget buildSidebar({required bool isDrawer}) {
      return DesktopSidebar(
        status: _status,
        meta: _meta,
        sessions: _sessions,
        projects: _projects,
        globalPluginApps: globalApps,
        activeSurface: _activeSurface,
        activeGlobalAppKey: _activeGlobalPlugin != null
            ? '${_activeGlobalPlugin!.serverKey}:${_activeGlobalPlugin!.toolName}'
            : null,
        loadingSessions: _loadingSessions,
        isDrawer: isDrawer,
        activeTimers: _activeTimers,
        quotaBadgeText: quotaBadge,
        onNewConversation: () {
          if (isDrawer) Navigator.of(context).maybePop();
          _newConversation();
        },
        onOpenAutomations: () {
          if (isDrawer) Navigator.of(context).maybePop();
          setState(() => _activeSurface = MainSurfaceKind.automations);
        },
        onOpenCustomizations: () {
          if (isDrawer) Navigator.of(context).maybePop();
          setState(() {
            _activeSurface = MainSurfaceKind.customizations;
            _customizationsTargetPlugin = null;
          });
          unawaited(_refreshCustomizationsAndApps());
        },
        onRefreshSessions: () {
          _refreshSessions();
          _refreshWorkspaceMeta();
        },
        onSelectSession: (s) {
          if (isDrawer) Navigator.of(context).maybePop();
          _loadConversation(s);
        },
        onSelectProject: (path) {
          if (isDrawer) Navigator.of(context).maybePop();
          _switchProjectPath(path);
        },
        onAddOrSwitchWorkspace: () {
          if (isDrawer) Navigator.of(context).maybePop();
          _promptChangeWorkspace();
        },
        onOpenGlobalPlugin: (app) {
          if (isDrawer) Navigator.of(context).maybePop();
          setState(() {
            _activeGlobalPlugin = app;
            _activeSurface = MainSurfaceKind.globalPlugin;
          });
        },
        onOpenQuota: () {
          if (isDrawer) Navigator.of(context).maybePop();
          _openContextQuotaSheet();
        },
        onOpenSettings: () {
          if (isDrawer) Navigator.of(context).maybePop();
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

    final showSidePanel = _sidePanelOpen && _sideTabs.isNotEmpty;
    final hideMainForMaximized = isWide && showSidePanel && _sidePanelMaximized;
    final phoneFullSidePanel = !isWide && showSidePanel;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: p.bg,
      drawer: isWide
          ? null
          : Drawer(
              backgroundColor: p.sidebar,
              elevation: 0,
              width: 284,
              child: buildSidebar(isDrawer: true),
            ),
      body: SafeArea(
        bottom: false,
        child: Row(
          children: [
            if (isWide && !_sidebarCollapsed) buildSidebar(isDrawer: false),

            // Center Main Surface (Hidden only if SidePanel is maximized on tablet or full-screen on phone)
            if (!hideMainForMaximized && !phoneFullSidePanel)
              Expanded(
                flex: 56,
                child: Column(
                  children: [
                    _buildDesktopTopBar(p, isWide),
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: _buildActiveMainSurface(p, isWide),
                          ),
                          if (_activeSurface == MainSurfaceKind.chat &&
                              isWide &&
                              _overviewOpen)
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: () =>
                                    setState(() => _overviewOpen = false),
                              ),
                            ),
                          if (_activeSurface == MainSurfaceKind.chat &&
                              isWide &&
                              _overviewOpen)
                            Positioned(
                              top: 10,
                              right: 12,
                              child: _buildOverviewWidget(
                                isSheet: false,
                                closeOverlay: () =>
                                    setState(() => _overviewOpen = false),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Right Side Panel (Tablet split/maximized OR Phone full-screen)
            if (showSidePanel)
              Expanded(
                flex: (hideMainForMaximized || phoneFullSidePanel) ? 1 : 44,
                child: SidePanel(
                  client: _client,
                  workspace: _workspace,
                  sessionId: _meta.sessionId,
                  tabs: _sideTabs,
                  activeIndex: _sideTabs.isEmpty
                      ? 0
                      : _sideTabIndex.clamp(0, _sideTabs.length - 1),
                  maximized: _sidePanelMaximized,
                  isFullScreenPhone: phoneFullSidePanel,
                  artifacts: _artifacts,
                  auxPaneApps: auxApps,
                  auxPaneSidecars: auxSidecars,
                  onSelectTab: (i) => setState(() => _sideTabIndex = i),
                  onCloseTab: (i) {
                    if (i < 0 || i >= _sideTabs.length) return;
                    setState(() {
                      _sideTabs.removeAt(i);
                      if (_sideTabs.isEmpty) {
                        _sidePanelOpen = false;
                        _sidePanelMaximized = false;
                        _sideTabIndex = 0;
                      } else if (_sideTabIndex >= _sideTabs.length) {
                        _sideTabIndex = _sideTabs.length - 1;
                      }
                    });
                  },
                  onPromotePreviewTab: (i) {
                    if (i >= 0 && i < _sideTabs.length) {
                      setState(() => _sideTabs[i].isPreview = false);
                    }
                  },
                  onAddNewTab: _addNewSideTab,
                  onToggleMaximize: () => setState(
                    () => _sidePanelMaximized = !_sidePanelMaximized,
                  ),
                  onClosePanel: () => setState(() {
                    _sidePanelOpen = false;
                    _sidePanelMaximized = false;
                  }),
                  onReplaceTab: (replacement) {
                    setState(() {
                      final idx = _sideTabIndex.clamp(0, _sideTabs.length - 1);
                      _sideTabs[idx] = replacement;
                    });
                  },
                  onOpenFile: (path) => _openFileInSidePanel(path),
                  onOpenArtifact: _openArtifactInSidePanel,
                  onOpenMcpApp: (app) => _openMcpAppInSidePanel(app),
                  onOpenSidecar: _openSidecarInSidePanel,
                  onSendMessage: (text, {bool startNew = false}) async {
                    if (startNew) {
                      await _newConversation();
                    }
                    await _sendPrompt(text);
                  },
                  onUpdateModelContext: (label, text) {
                    setState(() {
                      _attachedAppContexts
                          .removeWhere((c) => c.label == label);
                      if (text.isNotEmpty) {
                        _attachedAppContexts.add(AttachedAppContext(
                          serverKey: label,
                          label: label,
                          text: text,
                        ));
                      }
                    });
                  },
                  onQuoteText: _quoteTextToComposer,
                  onOpenUrl: _openBrowserInSidePanel,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopTopBar(PrismPalette p, bool isWide) {
    final title = switch (_activeSurface) {
      MainSurfaceKind.chat => _resolveHeaderTitle(),
      MainSurfaceKind.customizations => 'Customizations',
      MainSurfaceKind.automations => 'Automations',
      MainSurfaceKind.globalPlugin =>
        _activeGlobalPlugin?.labelFor('global') ?? 'Plugin',
    };
    final quotaPill = _compactQuotaSummary();

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: p.bg,
        border: Border(bottom: BorderSide(color: p.borderEtched)),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              isWide ? Icons.view_sidebar_outlined : Icons.menu_rounded,
              size: 18,
              color: p.textSecondary,
            ),
            onPressed: () async {
              if (!isWide) {
                _scaffoldKey.currentState?.openDrawer();
              } else {
                final next = !_sidebarCollapsed;
                setState(() => _sidebarCollapsed = next);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setBool('sidebar_collapsed', next);
              }
            },
            visualDensity: VisualDensity.compact,
            tooltip: 'Toggle Sidebar',
          ),
          if (isWide) ...[
            IconButton(
              icon: Icon(Icons.arrow_back_rounded,
                  size: 16,
                  color: (_navBackStack.isNotEmpty ||
                          _activeSurface != MainSurfaceKind.chat)
                      ? p.textSecondary
                      : p.placeholder),
              onPressed: (_navBackStack.isNotEmpty ||
                      _activeSurface != MainSurfaceKind.chat)
                  ? _navigateBack
                  : null,
              visualDensity: VisualDensity.compact,
              tooltip: 'Back',
            ),
            IconButton(
              icon: Icon(Icons.arrow_forward_rounded,
                  size: 16,
                  color: _navForwardStack.isNotEmpty
                      ? p.textSecondary
                      : p.placeholder),
              onPressed: _navForwardStack.isNotEmpty ? _navigateForward : null,
              visualDensity: VisualDensity.compact,
              tooltip: 'Forward',
            ),
          ],
          IconButton(
            icon: Icon(Icons.search_rounded, size: 17, color: p.textSecondary),
            onPressed: _openCommandPalette,
            visualDensity: VisualDensity.compact,
            tooltip: 'Search & Command Palette',
          ),
          const SizedBox(width: 4),
          if (isWide && _sidebarCollapsed) ...[
            const AgyBrandMark(size: 15),
            const SizedBox(width: 7),
            Text(
              'Antigravity',
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.1,
              ),
            ),
            Container(
              width: 1,
              height: 14,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              color: p.borderEtched,
            ),
          ] else if (!isWide) ...[
            const AgyBrandMark(size: 15),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Row(
              children: [
                if (_activeSurface == MainSurfaceKind.chat) ...[
                  Flexible(
                    flex: 0,
                    child: InkWell(
                      onTap: _promptChangeWorkspace,
                      child: Text(
                        _shortWorkspaceName(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.textMuted, fontSize: 13),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text('/', style: TextStyle(color: p.placeholder)),
                  ),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (_loadingHistory) ...[
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 11,
                    height: 11,
                    child: CircularProgressIndicator(
                        strokeWidth: 1.6, color: p.accent),
                  ),
                ],
              ],
            ),
          ),
          if (isWide &&
              _status.sessionActive &&
              quotaPill != null &&
              quotaPill.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _openContextQuotaSheet,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.borderEtched),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: p.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        quotaPill,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          color: p.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (!_status.sessionActive)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: ElevatedButton.icon(
                onPressed: () => _startAcpSession(),
                icon: const Icon(Icons.play_arrow_rounded, size: 15),
                label: const Text('Start ACP', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded,
                size: 17, color: p.textSecondary),
            color: p.surfaceElevated,
            tooltip: 'More actions',
            onSelected: (v) {
              switch (v) {
                case 'new':
                  _newConversation();
                  break;
                case 'reload':
                  _reloadAcpSession();
                  break;
                case 'quota':
                  _openContextQuotaSheet();
                  break;
                case 'customizations':
                  setState(() => _activeSurface = MainSurfaceKind.customizations);
                  break;
                case 'settings':
                  _openSettings();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'new', child: Text('New Conversation')),
              PopupMenuItem(value: 'reload', child: Text('Reload ACP Session')),
              PopupMenuItem(value: 'quota', child: Text('Context & Quota')),
              PopupMenuItem(
                  value: 'customizations', child: Text('Customizations')),
              PopupMenuItem(value: 'settings', child: Text('Settings')),
            ],
          ),
          if (_activeSurface == MainSurfaceKind.chat)
            IconButton(
              icon: Icon(
                Icons.article_outlined,
                size: 17,
                color: _overviewOpen ? p.accent : p.textSecondary,
              ),
              onPressed: () => _toggleOverview(isWide),
              visualDensity: VisualDensity.compact,
              tooltip: 'Toggle Overview Panel',
            ),
          IconButton(
            icon: Icon(
              Icons.vertical_split_outlined,
              size: 17,
              color: _sidePanelOpen ? p.accent : p.textSecondary,
            ),
            onPressed: () {
              if (_sidePanelOpen) {
                setState(() {
                  _sidePanelOpen = false;
                  _sidePanelMaximized = false;
                });
              } else if (_sideTabs.isNotEmpty) {
                setState(() => _sidePanelOpen = true);
              } else {
                _addNewSideTab();
              }
            },
            visualDensity: VisualDensity.compact,
            tooltip: 'Toggle Side Panel',
          ),
        ],
      ),
    );
  }

  Widget _buildActiveMainSurface(PrismPalette p, bool isWide) {
    if (_activeSurface == MainSurfaceKind.customizations) {
      return CustomizationsPage(
        client: _client,
        workspace: _workspace,
        data: _customizations,
        marketplace: _marketplace,
        mcpApps: _mcpApps,
        loadingCustomizations: _loadingCustomizations,
        loadingMarketplace: _loadingMarketplace,
        sessionActive: _status.sessionActive,
        pendingAcpReload: _pendingAcpReload,
        initialTab: _customizationsInitialTab,
        initialTargetPluginId: _customizationsTargetPlugin,
        onRefreshAll: _refreshCustomizationsAndApps,
        onReloadAcpSession: _reloadAcpSession,
        onMarkAcpNeedsReload: () => setState(() => _pendingAcpReload = true),
        onUsePromptInChat: (prompt) {
          setState(() => _activeSurface = MainSurfaceKind.chat);
          _promptCtrl.text = prompt;
          _promptCtrl.selection = TextSelection.fromPosition(
            TextPosition(offset: prompt.length),
          );
          _promptFocus.requestFocus();
        },
        onOpenMcpAppInSidePanel: (app) {
          setState(() => _activeSurface = MainSurfaceKind.chat);
          _openMcpAppInSidePanel(app);
        },
        onOpenMcpAppGlobal: (app) {
          setState(() {
            _activeGlobalPlugin = app;
            _activeSurface = MainSurfaceKind.globalPlugin;
          });
        },
        onOpenSidecar: (pl, sc, v) {
          setState(() => _activeSurface = MainSurfaceKind.chat);
          _openSidecarInSidePanel(pl, sc, v);
        },
        onOpenUrl: _openBrowserInSidePanel,
      );
    }

    if (_activeSurface == MainSurfaceKind.automations) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ScheduledTasksPanel(
            timers: _activeTimers,
            onCancelTimer: _cancelTimer,
            onCreateLocalTimer: _createLocalTimer,
          ),
        ),
      );
    }

    if (_activeSurface == MainSurfaceKind.globalPlugin &&
        _activeGlobalPlugin != null) {
      return McpAppWebView(
        client: _client,
        tool: _activeGlobalPlugin!,
        mode: McpAppSurfaceMode.global,
        onOpenUrl: _openBrowserInSidePanel,
      );
    }

    // Main Chat Canvas
    final (maxProseWidth, bubblePadY) = _densityMetrics();
    final hasHiddenNotice =
        _hiddenHistoryCount != null && _hiddenHistoryCount! > 0;

    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (_) {
                  if (_showSlashMenu || _showMentionMenu) {
                    setState(() {
                      _showSlashMenu = false;
                      _showMentionMenu = false;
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
                        gitBranch: _gitReview?.branch ?? '',
                        installedPluginCount: _customizations.plugins.length,
                        usageUsed: _usageUsed,
                        usageSize: _usageSize,
                        activeTimerCount: _activeTimers.length,
                        useFlex: widget.appFont == AppFont.googleSansFlex,
                        composer: _buildDesktopComposer(isHeroMode: true),
                        onRefreshQuota: _refreshQuota,
                        onOpenVial: _openContextQuotaSheet,
                        onOpenTimers: () => setState(
                            () => _activeSurface = MainSurfaceKind.automations),
                        onOpenModelPicker: _openModelPicker,
                        onSelectStarterPrompt: (prompt) {
                          _promptCtrl.text = prompt;
                          _promptCtrl.selection = TextSelection.fromPosition(
                            TextPosition(offset: prompt.length),
                          );
                          _promptFocus.requestFocus();
                        },
                        onOpenSettings: _openSettings,
                        onOpenCustomizations: () => setState(() {
                          _activeSurface = MainSurfaceKind.customizations;
                          _customizationsInitialTab = 1;
                        }),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        cacheExtent: 600,
                        addAutomaticKeepAlives: false,
                        addRepaintBoundaries: false,
                        padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
                        itemCount: hasHiddenNotice
                            ? _messages.length + 1
                            : _messages.length,
                        itemBuilder: (ctx, i) {
                          if (hasHiddenNotice && i == 0) {
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: p.surface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: p.borderEtched),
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
                          final msg = _messages[hasHiddenNotice ? i - 1 : i];
                          return MessageBubble(
                            key: ValueKey(msg.id),
                            message: msg,
                            maxProseWidth: maxProseWidth,
                            verticalPadding: bubblePadY,
                            client: _client,
                            mcpApps: _mcpApps,
                            marketplace: _marketplace,
                            onInspectTool: (t) =>
                                showToolInspectSheet(context, t),
                            onQuoteText: _quoteTextToComposer,
                            onTapLink: _handleUriLink,
                            onOpenMcpAppInSidePanel: (app) =>
                                _openMcpAppInSidePanel(app),
                            onMcpSendMessage: (text, {bool startNew = false}) async {
                              if (startNew) await _newConversation();
                              await _sendPrompt(text);
                            },
                            onMcpUpdateModelContext: (label, text) {
                              setState(() {
                                _attachedAppContexts
                                    .removeWhere((c) => c.label == label);
                                if (text.isNotEmpty) {
                                  _attachedAppContexts.add(AttachedAppContext(
                                    serverKey: label,
                                    label: label,
                                    text: text,
                                  ));
                                }
                              });
                            },
                            onMcpOpenUrl: _openBrowserInSidePanel,
                            onMcpOpenFileUri: (uri) {
                              final clean = uri.startsWith('file://')
                                  ? uri.substring(7)
                                  : uri;
                              _openFileInSidePanel(clean);
                            },
                            onInstallPluginSpec: (spec) async {
                              try {
                                await _client.installPlugin(spec);
                                setState(() => _pendingAcpReload = true);
                                unawaited(_refreshCustomizationsAndApps());
                                _showSnack('已安装 $spec');
                              } catch (e) {
                                _showSnack('安装失败: $e');
                              }
                            },
                            onOpenPluginDetail: (id) {
                              setState(() {
                                _activeSurface = MainSurfaceKind.customizations;
                                _customizationsInitialTab = 0;
                                _customizationsTargetPlugin = id;
                              });
                            },
                          );
                        },
                      ),
              ),
            ),
            if (_pendingPermission != null)
              _buildPermissionBanner(p, _pendingPermission!),
            if (_messages.isNotEmpty) _buildDesktopComposer(isHeroMode: false),
          ],
        ),

        // Scroll-to-Bottom Button
        if (_messages.isNotEmpty)
          Positioned(
            right: 18,
            bottom: 112,
            child: ValueListenableBuilder<bool>(
              valueListenable: _showScrollToBottom,
              builder: (_, showBot, __) {
                if (!showBot) return const SizedBox.shrink();
                return InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _scrollToBottom(animate: true),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: p.border),
                    ),
                    alignment: Alignment.center,
                    child: Icon(Icons.arrow_downward_rounded,
                        size: 17, color: p.textPrimary),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildDesktopComposer({required bool isHeroMode}) {
    return DesktopComposer(
      promptCtrl: _promptCtrl,
      promptFocus: _promptFocus,
      clockTick: _liveClockTick,
      isStreaming: _isStreaming,
      activePhaseLabel: _activePhaseLabel,
      phaseStartedAt: _phaseStartedAt,
      steps: _plan,
      hasActiveSteps: _hasActiveSteps,
      activeTimers: _activeTimers,
      queuedPrompt: _queuedPrompt,
      hasDraftText: _hasDraftText,
      workspace: _workspace,
      gitReview: _gitReview,
      meta: _meta,
      sessionActive: _status.sessionActive,
      usageUsed: _usageUsed,
      usageSize: _usageSize,
      getLiveTokPerSec: _currentLiveTokPerSec,
      attachments: _attachments,
      attachedAppContexts: _attachedAppContexts,
      showSlashMenu: _showSlashMenu,
      slashQuery: _promptCtrl.text.toLowerCase(),
      enabledSkills: _customizations.skills,
      showMentionMenu: _showMentionMenu,
      mentionQuery: _mentionQuery,
      mentionFiles: _mentionFiles,
      recentSessions: _sessions,
      rules: _customizations.rules,
      mcpServers: _customizations.mcpServers,
      isHeroMode: isHeroMode,
      quotaPillLabel: _compactQuotaSummary(),
      onChangeWorkspace: _promptChangeWorkspace,
      onOpenCustomizations: () => setState(() {
        _activeSurface = MainSurfaceKind.customizations;
        _customizationsInitialTab = 1;
      }),
      onSend: () => _sendPrompt(),
      onCancelTurn: () {
        _client.cancelTurn();
        _stopPhaseTimer();
        _turnStartedAt = null;
        setState(() => _isStreaming = false);
        _syncClockTicker();
        _syncKeepScreenOn();
      },
      onQueuePrompt: () {
        final draft = _promptCtrl.text.trim();
        if (draft.isEmpty) return;
        _promptCtrl.clear();
        setState(() => _queuedPrompt = draft);
      },
      onSendQueuedNow: _sendQueuedNow,
      onRecallQueued: _recallQueued,
      onOpenPlusMenu: _openComposerPlusMenu,
      onRemoveAttachment: (idx) => setState(() => _attachments.removeAt(idx)),
      onRemoveAppContext: (idx) =>
          setState(() => _attachedAppContexts.removeAt(idx)),
      onOpenModelPicker: _openModelPicker,
      onOpenContextVial: _openContextQuotaSheet,
      onSelectMode: (id) async {
        try {
          final updated = await _client.setMode(id);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_mode', id);
          _savedMode = id;
          if (mounted) setState(() => _meta = updated);
        } catch (e) {
          _showSnack('切换模式失败: $e');
        }
      },
      onOpenReview: _openReviewInSidePanel,
      onInsertSlashCommand: (cmd) {
        if (cmd == '/schedule') {
          _promptCtrl.text = '/schedule 5m ';
          _promptCtrl.selection = TextSelection.fromPosition(
            TextPosition(offset: _promptCtrl.text.length),
          );
          setState(() => _showSlashMenu = false);
        } else if (cmd == '/compact') {
          _promptCtrl.clear();
          setState(() => _showSlashMenu = false);
          _confirmAndCompact();
        } else {
          _promptCtrl.text = '$cmd ';
          _promptCtrl.selection = TextSelection.fromPosition(
            TextPosition(offset: _promptCtrl.text.length),
          );
          setState(() => _showSlashMenu = false);
        }
      },
      onInsertMention: (insert) {
        final text = _promptCtrl.text;
        final cursor = _promptCtrl.selection.baseOffset;
        final safeCursor =
            (cursor >= 0 && cursor <= text.length) ? cursor : text.length;
        final before = text.substring(0, safeCursor);
        final after = text.substring(safeCursor);
        final updatedBefore = before.replaceFirst(
          RegExp(r'@[^\s]*$'),
          insert,
        );
        _promptCtrl.text = '$updatedBefore$after';
        _promptCtrl.selection = TextSelection.fromPosition(
          TextPosition(offset: updatedBefore.length),
        );
        setState(() => _showMentionMenu = false);
      },
      onCancelTimer: _cancelTimer,
      onOpenAutomations: () =>
          setState(() => _activeSurface = MainSurfaceKind.automations),
    );
  }

  Widget _buildPermissionBanner(PrismPalette p, PendingPermission perm) {
    return Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          padding: const EdgeInsets.all(13),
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
}
