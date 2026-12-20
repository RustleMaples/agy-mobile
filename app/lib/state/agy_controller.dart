import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core_client.dart';
import '../feel/feel.dart';
import '../models/chat_models.dart';
import '../models/plugin_models.dart';
import '../services/attachment_cache.dart';
import '../services/refresh_rate.dart';
import '../theme/prism_theme.dart';
import '../themes/accent.dart';
import '../widgets/overview_panel.dart';

enum MainSurfaceKind {
  chat,
  customizations,
  automations,
  globalPlugin,
}

enum AgyDetailTab {
  overview,
  workspace,
  usage,
}

class AgyNotice {
  final int seq;
  final String text;
  const AgyNotice(this.seq, this.text);
}

class AgyController extends ChangeNotifier {
  final CoreClient client = CoreClient();
  final TextEditingController promptCtrl = TextEditingController();
  final FocusNode promptFocus = FocusNode();
  final ScrollController scrollCtrl = ScrollController();

  final ValueNotifier<int> auxRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> liveClockTick = ValueNotifier<int>(0);
  final ValueNotifier<bool> showScrollToBottom = ValueNotifier<bool>(false);
  final ValueNotifier<AgyNotice?> notice = ValueNotifier<AgyNotice?>(null);
  bool _followBottom = true;
  bool _autoScrollScheduled = false;

  final StreamTexture _texture = StreamTexture();

  StreamSubscription<Map<String, dynamic>>? _sub;
  StreamSubscription<String>? _deepLinkSub;
  Timer? _flushTimer;
  Timer? _clockTicker;
  Timer? _mentionDebounce;
  Timer? _autoRecoverTimer;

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

  OverviewSectionPrefs _overviewPrefs = const OverviewSectionPrefs();
  AgyDetailTab _detailTab = AgyDetailTab.overview;

  final List<SidePanelTab> _sideTabs = [];
  int _sideTabIndex = 0;
  bool _sidePanelOpen = false;
  bool _sidePanelMaximized = false;
  int _sideTabSeq = 0;
  final Set<String> _autoOpenedToolIds = {};

  final List<SessionSummary> _navBackStack = [];
  final List<SessionSummary> _navForwardStack = [];

  bool _showSlashMenu = false;
  bool _showMentionMenu = false;
  String _mentionQuery = '';
  List<WorkspaceFileEntry> _mentionFiles = const [];
  String? _quotedText;

  PendingPermission? _pendingPermission;
  String? _loginUrl;
  String _workspace = '/sdcard';
  String? _savedModel;
  String? _savedMode;
  String? _currentSessionTitle;
  String? _quotaError;
  bool _skipPermissions = false;

  bool _isStreaming = false;
  bool _stopping = false;
  bool _appPaused = false;
  bool _keepScreenAwake = true;
  bool _lastScreenOn = false;
  bool _loadingSessions = false;
  bool _loadingHistory = false;
  bool _loadingQuota = false;
  bool _startingSession = false;
  bool _reloadingSession = false;
  bool _initialized = false;
  bool _disposed = false;
  int _noticeSeq = 0;
  int _fullHistoryOffset = 0;

  // Appearance preferences (DSH Go OKLCH + Google additions)
  ThemeMode _themeMode = ThemeMode.system;
  String _accentId = 'google';
  bool _glassBlur = true;
  bool _fluidMotion = true;
  AppFont _appFont = AppFont.googleSansFlex;
  String _chatDensity = 'comfortable';
  RefreshRateMode _refreshRateMode = RefreshRateMode.auto;

  // Adaptive layout preferences
  bool _layoutLoaded = false;
  bool _sidebarOpen = true;
  bool _panelOpen = false;

  // Live & turn telemetry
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

  // --- Public getters ---
  EnvStatus get status => _status;
  SessionMeta get meta => _meta;
  OrchestratorConfig _orchestratorConfig = const OrchestratorConfig();
  OrchestratorConfig get orchestratorConfig => _orchestratorConfig;
  List<SessionSummary> get sessions => _sessions;
  List<PlanStep> get plan => _plan;
  List<QuotaItem> get quota => _quota;
  List<ChatMessage> get messages => _messages;
  List<PendingAttachment> get attachments => _attachments;
  List<AttachedAppContext> get attachedAppContexts => _attachedAppContexts;
  List<ActiveScheduleTimer> get activeTimers => _activeTimers;
  List<String> get logs => _logs;

  MainSurfaceKind get activeSurface => _activeSurface;
  CustomizationsData get customizations => _customizations;
  List<MarketplacePlugin> get marketplace => _marketplace;
  List<McpAppTool> get mcpApps => _mcpApps;
  List<ProjectInfo> get projects => _projects;
  List<ArtifactItem> get artifacts => _artifacts;
  GitReviewData? get gitReview => _gitReview;
  bool get loadingCustomizations => _loadingCustomizations;
  bool get loadingMarketplace => _loadingMarketplace;
  bool get pendingAcpReload => _pendingAcpReload;
  int get customizationsInitialTab => _customizationsInitialTab;
  String? get customizationsTargetPlugin => _customizationsTargetPlugin;
  McpAppTool? get activeGlobalPlugin => _activeGlobalPlugin;
  List<McpAppTool> get globalApps => _mcpApps.where((a) => a.hasGlobal).toList();
  List<McpAppTool> get auxApps => _mcpApps.where((a) => a.hasAuxPane).toList();

  OverviewSectionPrefs get overviewPrefs => _overviewPrefs;
  AgyDetailTab get detailTab => _detailTab;
  List<SidePanelTab> get sideTabs => _sideTabs;
  int get sideTabIndex => _sideTabIndex;
  bool get sidePanelOpen => _sidePanelOpen;
  bool get sidePanelMaximized => _sidePanelMaximized;

  bool get canNavigateBack =>
      _navBackStack.isNotEmpty || _activeSurface != MainSurfaceKind.chat;
  bool get canNavigateForward => _navForwardStack.isNotEmpty;

  bool get showSlashMenu => _showSlashMenu;
  bool get showMentionMenu => _showMentionMenu;
  String get mentionQuery => _mentionQuery;
  List<WorkspaceFileEntry> get mentionFiles => _mentionFiles;
  String? get quotedText => _quotedText;

  PendingPermission? get pendingPermission => _pendingPermission;
  String? get loginUrl => _loginUrl;
  String get workspace => _workspace;
  String? get currentSessionTitle => _currentSessionTitle;
  String? get quotaError => _quotaError;
  bool get skipPermissions => _skipPermissions;

  bool get isStreaming => _isStreaming;
  bool get stopping => _stopping;
  bool get keepScreenAwake => _keepScreenAwake;
  bool get loadingSessions => _loadingSessions;
  bool get loadingHistory => _loadingHistory;
  bool get loadingQuota => _loadingQuota;
  bool get startingSession => _startingSession;
  bool get initialized => _initialized;

  ThemeMode get themeMode => _themeMode;
  String get accentId => _accentId;
  AppAccent get accent => AppAccent.preset(_accentId);
  bool get glassBlur => _glassBlur;
  bool get fluidMotion => _fluidMotion;
  AppFont get appFont => _appFont;
  String get chatDensity => _chatDensity;
  RefreshRateMode get refreshRateMode => _refreshRateMode;
  bool get layoutLoaded => _layoutLoaded;
  bool get sidebarOpen => _sidebarOpen;
  bool get panelOpen => _panelOpen;

  DateTime? get phaseStartedAt => _phaseStartedAt;
  DateTime? get turnStartedAt => _turnStartedAt;
  String? get queuedPrompt => _queuedPrompt;
  bool get hasDraftText => _hasDraftText;
  String get activePhaseLabel => _activePhaseLabel;
  int? get usageUsed => _usageUsed;
  int? get usageSize => _usageSize;
  double? get lastCacheHitRate => _lastCacheHitRate;
  int? get lastCacheReadTokens => _lastCacheReadTokens;
  int? get lastInputTokens => _lastInputTokens;
  int? get lastOutputTokens => _lastOutputTokens;
  double? get lastOutputTokPerSec => _lastOutputTokPerSec;
  int? get hiddenHistoryCount => _hiddenHistoryCount;

  bool get hasBusyWork => _isStreaming || _activeTimers.isNotEmpty;

  bool get isPlanFinished =>
      _plan.isNotEmpty &&
      _plan.every((s) {
        final st = s.status.toLowerCase();
        return st == 'done' ||
            st == 'completed' ||
            st == 'skipped' ||
            st == 'failed' ||
            st == 'error';
      });

  bool get hasActiveSteps =>
      _plan.isNotEmpty &&
      (_isStreaming ||
          _plan.any((s) {
            final st = s.status.toLowerCase();
            return st == 'in_progress' || st == 'running' || st == 'active';
          })) &&
      !isPlanFinished;

  double? get contextFraction {
    final used = _usageUsed;
    final size = _usageSize;
    if (used == null || size == null || size <= 0) return null;
    return (used / size).clamp(0.0, 1.0);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _notifyAux() {
    if (!_disposed) auxRevision.value++;
  }

  void showToast(String message) {
    if (_disposed || message.trim().isEmpty) return;
    _noticeSeq++;
    notice.value = AgyNotice(_noticeSeq, message.trim());
  }

  // --- Lifecycle & Init ---
  Future<void> init() async {
    promptCtrl.addListener(_onPromptChanged);
    scrollCtrl.addListener(_onScroll);
    client.bindNativeCallbacks();
    _sub = client.events.listen(_handleEvent);
    _deepLinkSub = client.deepLinks.listen(handleUriLink);

    await Feel.load(deferRest: true);

    SharedPreferences? prefs;
    String? initialLink;
    try {
      final boot = await Future.wait<dynamic>([
        SharedPreferences.getInstance(),
        client.startDaemon(),
        CoreClient.getInitialDeepLink(),
      ]);
      prefs = boot[0] as SharedPreferences;
      initialLink = boot[2] as String?;
    } catch (e) {
      _appendLog('[init error] $e');
    }

    if (_disposed) return;

    if (prefs != null) {
      _workspace = prefs.getString('workspace') ?? '/sdcard';
      _skipPermissions = prefs.getBool('skip_permissions') ?? false;
      _savedModel = prefs.getString('saved_model');
      _savedMode = prefs.getString('saved_mode');
      _keepScreenAwake = prefs.getBool('keep_screen_awake') ?? true;
      _sidebarOpen = prefs.getBool('sidebar_open') ??
          !(prefs.getBool('sidebar_collapsed') ?? false);
      _panelOpen = prefs.getBool('panel_open') ?? false;

      final tmStr = prefs.getString('theme_mode');
      if (tmStr != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (e) => e.name == tmStr,
          orElse: () => ThemeMode.system,
        );
      } else {
        final legacyTheme = prefs.getString('prism_theme');
        if (legacyTheme == 'desktopLight') _themeMode = ThemeMode.light;
        if (legacyTheme == 'desktopDark') _themeMode = ThemeMode.dark;
      }

      _accentId = prefs.getString('accent_id') ?? 'google';
      _glassBlur = prefs.getBool('glass_blur') ?? true;
      _fluidMotion = prefs.getBool('fluid_motion') ?? true;

      final fStr = prefs.getString('app_font');
      if (fStr != null) {
        _appFont = AppFont.values.firstWhere(
          (e) => e.name == fStr,
          orElse: () => AppFont.googleSansFlex,
        );
      }
      _chatDensity = prefs.getString('chat_density') ?? 'comfortable';

      final rrStr = prefs.getString('refresh_rate_mode');
      if (rrStr != null) {
        _refreshRateMode = RefreshRateMode.values.firstWhere(
          (e) => e.name == rrStr,
          orElse: () => RefreshRateMode.auto,
        );
      }

      _overviewPrefs = OverviewSectionPrefs(
        showArtifacts: prefs.getBool('ov_artifacts') ?? true,
        showSteps: prefs.getBool('ov_steps') ?? true,
        showModifiedFiles: prefs.getBool('ov_modified') ?? false,
        showBackgroundTasks: prefs.getBool('ov_tasks') ?? true,
        showUploads: prefs.getBool('ov_uploads') ?? false,
      );
    }

    _layoutLoaded = true;
    _initialized = true;
    _notify();

    RefreshRateManager.instance.start(_refreshRateMode);
    unawaited(Feel.loadRestSounds());

    await refreshStatus();
    if (_disposed) return;

    await _ensureAcpBootedWithRetry();

    unawaited(refreshCustomizationsAndApps());
    unawaited(refreshWorkspaceMeta());

    if (initialLink != null && initialLink.isNotEmpty) {
      handleUriLink(initialLink);
    }
  }

  Future<void> _ensureAcpBootedWithRetry() async {
    try {
      if (_status.sessionActive) {
        final meta = await client.getSessionMeta();
        if (meta != null && !_disposed) {
          _meta = meta;
          _notify();
          await applySavedModelAndMode(meta);
          unawaited(refreshSessions());
          unawaited(refreshQuota());
          return;
        }
      }
    } catch (e) {
      _appendLog('[boot session meta error] $e');
    }

    if (!_status.rootAvailable ||
        !_status.rootfsInstalled ||
        !_status.agyInstalled) {
      return;
    }

    const backoffs = [1200, 2500, 5000];
    for (var attempt = 0; attempt <= backoffs.length; attempt++) {
      if (_disposed || _status.sessionActive) return;
      final ok = await startAcpSession(silent: true);
      if (ok || _status.sessionActive) return;
      if (attempt < backoffs.length) {
        await Future<void>.delayed(Duration(milliseconds: backoffs[attempt]));
        await refreshStatus();
      }
    }
  }

  void setAppPaused(bool paused) {
    _appPaused = paused;
    _syncKeepScreenOn();
    if (!paused) {
      unawaited(onAppResumed());
    }
  }

  Future<void> onAppResumed() async {
    await client.ensureConnected();
    if (_disposed) return;
    await refreshStatus();
    if (_disposed) return;
    if (!_status.sessionActive &&
        _status.rootAvailable &&
        _status.rootfsInstalled &&
        _status.agyInstalled) {
      await startAcpSession(silent: true);
    } else if (_status.sessionActive) {
      unawaited(refreshQuota());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    _clockTicker?.cancel();
    _mentionDebounce?.cancel();
    _autoRecoverTimer?.cancel();
    for (final t in _activeTimers) {
      t.localTimer?.cancel();
    }
    client.setKeepScreenOn(false);
    _sub?.cancel();
    _deepLinkSub?.cancel();
    scrollCtrl.removeListener(_onScroll);
    promptCtrl.removeListener(_onPromptChanged);
    promptCtrl.dispose();
    promptFocus.dispose();
    scrollCtrl.dispose();
    auxRevision.dispose();
    liveClockTick.dispose();
    showScrollToBottom.dispose();
    notice.dispose();
    client.dispose();
    super.dispose();
  }

  void _syncKeepScreenOn() {
    final want =
        !_appPaused && _keepScreenAwake && (_isStreaming || _activeTimers.isNotEmpty);
    if (want == _lastScreenOn) return;
    _lastScreenOn = want;
    client.setKeepScreenOn(want);
  }

  void _onScroll() {
    if (!scrollCtrl.hasClients) return;
    final offset = scrollCtrl.offset;
    final dist = scrollCtrl.position.maxScrollExtent - offset;
    _followBottom = dist <= 120;
    final show = dist > 240 && _messages.isNotEmpty;
    if (show != showScrollToBottom.value) {
      showScrollToBottom.value = show;
    }
  }

  void _autoFollowBottom() {
    if (!_followBottom || _autoScrollScheduled || _disposed) return;
    _autoScrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoScrollScheduled = false;
      if (_disposed || !_followBottom || !scrollCtrl.hasClients) return;
      final max = scrollCtrl.position.maxScrollExtent;
      if ((max - scrollCtrl.offset).abs() > 1.0) {
        scrollCtrl.jumpTo(max);
      }
    });
  }

  void _onPromptChanged() {
    final text = promptCtrl.text;
    final shouldShowSlash = text.startsWith('/') && !text.contains(' ');
    final hasDraft = text.trim().isNotEmpty;

    bool shouldShowMention = false;
    String nextMentionQuery = '';
    final cursor = promptCtrl.selection.baseOffset;
    final prefix =
        (cursor >= 0 && cursor <= text.length) ? text.substring(0, cursor) : text;
    final mentionMatch = RegExp(r'(?:^|\s)@([^\s]*)$').firstMatch(prefix);
    if (!shouldShowSlash && mentionMatch != null) {
      shouldShowMention = true;
      nextMentionQuery = mentionMatch.group(1) ?? '';
    }

    if (shouldShowSlash != _showSlashMenu ||
        shouldShowMention != _showMentionMenu ||
        nextMentionQuery != _mentionQuery ||
        hasDraft != _hasDraftText) {
      _showSlashMenu = shouldShowSlash;
      _showMentionMenu = shouldShowMention;
      _mentionQuery = nextMentionQuery;
      _hasDraftText = hasDraft;
      _notify();
    }

    if (shouldShowMention) {
      _mentionDebounce?.cancel();
      _mentionDebounce = Timer(const Duration(milliseconds: 180), () async {
        try {
          final files = await client.listWorkspaceFiles(
            dir: _workspace,
            query: nextMentionQuery,
          );
          if (!_disposed) {
            _mentionFiles = files;
            _notify();
          }
        } catch (_) {}
      });
    }
  }

  // --- Appearance & Feel Settings ---

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.name);
  }

  Future<void> setAccentId(String id) async {
    _accentId = id;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('accent_id', id);
  }

  Future<void> setGlassBlur(bool enabled) async {
    _glassBlur = enabled;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('glass_blur', enabled);
  }

  Future<void> setFluidMotion(bool enabled) async {
    _fluidMotion = enabled;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('fluid_motion', enabled);
  }

  Future<void> setAppFont(AppFont font) async {
    _appFont = font;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_font', font.name);
  }

  Future<void> setChatDensity(String density) async {
    _chatDensity = density;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chat_density', density);
  }

  Future<void> setKeepScreenAwake(bool enabled) async {
    _keepScreenAwake = enabled;
    _syncKeepScreenOn();
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('keep_screen_awake', enabled);
  }

  Future<void> setRefreshRateMode(RefreshRateMode mode) async {
    _refreshRateMode = mode;
    _notify();
    unawaited(RefreshRateManager.instance.setMode(mode));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('refresh_rate_mode', mode.name);
  }

  Future<void> setFeelPrefs(FeelPrefs next) async {
    await Feel.set(next);
    _notify();
  }

  Future<void> setSidebarOpen(bool open) async {
    if (_sidebarOpen == open) return;
    _sidebarOpen = open;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sidebar_open', open);
    await prefs.setBool('sidebar_collapsed', !open);
  }

  Future<void> setPanelOpen(bool open) async {
    if (_panelOpen == open) return;
    _panelOpen = open;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('panel_open', open);
  }

  void setDetailTab(AgyDetailTab tab) {
    if (_detailTab == tab) return;
    _detailTab = tab;
    _notify();
  }

  void setActiveSurface(
    MainSurfaceKind surface, {
    int? customizationsTab,
    String? targetPluginId,
    McpAppTool? globalPlugin,
  }) {
    _activeSurface = surface;
    if (customizationsTab != null) _customizationsInitialTab = customizationsTab;
    _customizationsTargetPlugin = targetPluginId;
    if (globalPlugin != null) _activeGlobalPlugin = globalPlugin;
    _notify();
  }

  void clearPendingAcpReload() {
    _pendingAcpReload = false;
    _notify();
  }

  void markAcpNeedsReload() {
    _pendingAcpReload = true;
    _notify();
  }

  // --- Refresh & Data Fetching ---

  Future<void> refreshStatus() async {
    try {
      final st = await client.getStatus();
      if (_disposed) return;
      _status = st;
      _notify();
    } catch (e) {
      _appendLog('[status error] $e');
    }
  }

  Future<void> refreshSessions() async {
    if (_loadingSessions) return;
    _loadingSessions = true;
    _notify();
    try {
      final list = await client.listSessions();
      if (!_disposed) _sessions = list;
    } catch (e) {
      _appendLog('[sessions error] $e');
    } finally {
      if (!_disposed) {
        _loadingSessions = false;
        _notify();
      }
    }
  }

  Future<void> refreshQuota() async {
    if (_loadingQuota) return;
    _loadingQuota = true;
    _quotaError = null;
    _notify();
    _notifyAux();
    try {
      final res = await client.getQuota();
      if (_disposed) return;
      if (res.items.isNotEmpty) {
        _quota = res.items;
        _quotaError = null;
      } else {
        _quotaError = res.error ?? '未能解析到配额信息';
      }
    } catch (e) {
      if (!_disposed) _quotaError = '配额查询失败: $e';
      _appendLog('[quota error] $e');
    } finally {
      if (!_disposed) {
        _loadingQuota = false;
        _notify();
        _notifyAux();
      }
    }
  }

  Future<void> refreshCustomizationsAndApps() async {
    if (!_status.rootfsInstalled || !_status.chrootMounted) return;
    if (_loadingCustomizations) return;
    _loadingCustomizations = true;
    _loadingMarketplace = _marketplace.isEmpty;
    _notify();
    try {
      final cust = await client.getCustomizations(workspace: _workspace);
      if (!_disposed) {
        _customizations = cust;
        _notify();
      }
    } catch (e) {
      _appendLog('[customizations error] $e');
    } finally {
      if (!_disposed) {
        _loadingCustomizations = false;
        _notify();
      }
    }

    unawaited(() async {
      try {
        final mp = await client.getMarketplace();
        if (!_disposed) {
          _marketplace = mp;
        }
      } catch (_) {} finally {
        if (!_disposed) {
          _loadingMarketplace = false;
          _notify();
        }
      }
    }());

    unawaited(() async {
      try {
        final apps = await client.discoverMcpApps(workspace: _workspace);
        if (!_disposed) {
          _mcpApps = apps;
          _notify();
        }
      } catch (_) {}
    }());
  }

  Future<void> refreshWorkspaceMeta() async {
    if (!_status.rootfsInstalled || !_status.chrootMounted) return;
    unawaited(() async {
      try {
        final pr = await client.listProjects();
        if (!_disposed) {
          _projects = pr;
          _notify();
        }
      } catch (_) {}
    }());
    unawaited(() async {
      try {
        final git = await client.getGitReview(workspace: _workspace);
        if (!_disposed) {
          _gitReview = git;
          _notify();
        }
      } catch (_) {}
    }());
    final sid = _meta.sessionId;
    if (sid.isNotEmpty) {
      unawaited(() async {
        try {
          final arts = await client.listArtifacts(sessionId: sid);
          if (!_disposed) {
            _artifacts = arts;
            _notify();
          }
        } catch (_) {}
      }());
    }
  }

  // --- Session Management ---

  void _clearAllTimers() {
    for (final t in _activeTimers) {
      t.localTimer?.cancel();
    }
    _activeTimers.clear();
    _syncClockTicker();
    _syncKeepScreenOn();
  }

  Future<bool> startAcpSession({bool silent = false}) async {
    if (_startingSession) return _status.sessionActive;
    _startingSession = true;
    _notify();
    try {
      final meta = await client.startSession(
        workspace: _workspace,
        skipPermissions: _skipPermissions,
      );
      if (_disposed) return false;
      showScrollToBottom.value = false;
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
      _fullHistoryOffset = 0;
      _clearAllTimers();
      _clearSessionTelemetry();
      _hiddenHistoryCount = null;
      _currentSessionTitle = null;
      _notify();
      _notifyAux();
      _syncKeepScreenOn();

      await applySavedModelAndMode(meta);
      unawaited(refreshSessions());
      unawaited(refreshQuota());
      unawaited(refreshCustomizationsAndApps());
      unawaited(refreshWorkspaceMeta());
      return true;
    } catch (e) {
      _appendLog('[start session failed] $e');
      if (!silent && !_disposed) {
        showToast('启动 ACP 失败: $e');
      }
      return false;
    } finally {
      _startingSession = false;
      _notify();
    }
  }

  Future<void> reloadAcpSession() async {
    if (_reloadingSession) return;
    _reloadingSession = true;
    try {
      final ok = await startAcpSession();
      if (ok && !_disposed) {
        showToast('已重载 ACP 会话并应用最新插件/MCP 配置');
      }
    } finally {
      _reloadingSession = false;
    }
  }

  Future<void> applySavedModelAndMode(SessionMeta meta) async {
    final tasks = <Future<void>>[];
    if (_savedModel != null &&
        _savedModel!.isNotEmpty &&
        meta.models.any((m) => m.id == _savedModel) &&
        meta.currentModel != _savedModel) {
      tasks.add(() async {
        try {
          final updated = await client.setModel(_savedModel!);
          if (!_disposed) {
            _meta = updated;
            _notify();
          }
        } catch (_) {}
      }());
    }
    if (_savedMode != null &&
        _savedMode!.isNotEmpty &&
        meta.modes.any((m) => m.id == _savedMode) &&
        meta.currentMode != _savedMode) {
      tasks.add(() async {
        try {
          final updated = await client.setMode(_savedMode!);
          if (!_disposed) {
            _meta = updated;
            _notify();
          }
        } catch (_) {}
      }());
    }
    if (tasks.isNotEmpty) {
      await Future.wait(tasks);
    }
  }

  Future<void> newConversation() async {
    _activeSurface = MainSurfaceKind.chat;
    if (_isStreaming) {
      await cancelTurn();
    }
    if (!_status.sessionActive) {
      await startAcpSession();
      return;
    }
    try {
      final meta = await client.newSession(workspace: _workspace);
      if (_disposed) return;
      showScrollToBottom.value = false;
      _meta = meta;
      _messages.clear();
      _plan = const [];
      _artifacts = const [];
      _queuedPrompt = null;
      _turnStartedAt = null;
      _fullHistoryOffset = 0;
      _clearAllTimers();
      _clearSessionTelemetry();
      _hiddenHistoryCount = null;
      _pendingPermission = null;
      _currentSessionTitle = null;
      _usageUsed = null;
      _usageSize = null;
      _notify();
      _notifyAux();
      unawaited(refreshSessions());
      unawaited(refreshWorkspaceMeta());
    } catch (e) {
      showToast('新建对话失败: $e');
    }
  }

  Future<void> loadConversation(
    SessionSummary summary, {
    bool recordHistory = true,
  }) async {
    _activeSurface = MainSurfaceKind.chat;
    if (_loadingHistory) return;
    if (summary.sessionId == _meta.sessionId && _messages.isNotEmpty) {
      _notify();
      return;
    }

    if (_isStreaming) {
      await cancelTurn();
    }

    if (recordHistory && _meta.sessionId.isNotEmpty) {
      _navBackStack.add(SessionSummary(
        sessionId: _meta.sessionId,
        title: resolveHeaderTitle(),
        cwd: _workspace,
        updatedAt: DateTime.now().toIso8601String(),
      ));
      if (_navBackStack.length > 20) _navBackStack.removeAt(0);
      _navForwardStack.clear();
    }

    _loadingHistory = true;
    _notify();
    try {
      final results = await Future.wait<dynamic>([
        client.loadSession(
          summary.sessionId,
          cwd: summary.cwd.isNotEmpty ? summary.cwd : _workspace,
        ),
        AttachmentCache.instance.loadForSession(summary.sessionId),
      ]);
      if (_disposed) return;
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
          cacheHitRate: (m.role == 'agent' && i == snap.messages.length - 1)
              ? snap.cacheHitRate
              : null,
          cacheReadTokens: (m.role == 'agent' && i == snap.messages.length - 1)
              ? snap.cacheReadTokens
              : null,
          inputTokens: (m.role == 'agent' && i == snap.messages.length - 1)
              ? snap.inputTokens
              : null,
          outputTokens: (m.role == 'agent' && i == snap.messages.length - 1)
              ? snap.outputTokens
              : null,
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

      showScrollToBottom.value = false;
      _meta = snap.meta;
      if (snap.meta.workspace.isNotEmpty) {
        _workspace = snap.meta.workspace;
      }
      _currentSessionTitle = summary.title.isNotEmpty ? summary.title : null;
      _messages
        ..clear()
        ..addAll(converted);
      _fullHistoryOffset = 0;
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
      _stopping = false;
      _pendingPermission = null;
      _texture.reset();

      _stopPhaseTimer();
      _notify();
      _notifyAux();
      _syncKeepScreenOn();
      scrollToBottom();
      unawaited(refreshWorkspaceMeta());
    } catch (e) {
      showToast('加载历史记录失败: $e');
    } finally {
      if (!_disposed) {
        _loadingHistory = false;
        _notify();
      }
    }
  }

  /// Renders more older messages if any were windowed (up to 60 at a time).
  void revealMoreHistory() {
    if (_hiddenHistoryCount == null || _hiddenHistoryCount! <= 0) return;
    _fullHistoryOffset += 60;
    showToast('当前会话已加载最新 ${_messages.length} 条消息');
  }

  void navigateBack() {
    if (_activeSurface != MainSurfaceKind.chat) {
      _activeSurface = MainSurfaceKind.chat;
      _notify();
      return;
    }
    if (_navBackStack.isEmpty) return;
    final target = _navBackStack.removeLast();
    if (_meta.sessionId.isNotEmpty) {
      _navForwardStack.add(SessionSummary(
        sessionId: _meta.sessionId,
        title: resolveHeaderTitle(),
        cwd: _workspace,
        updatedAt: DateTime.now().toIso8601String(),
      ));
    }
    loadConversation(target, recordHistory: false);
  }

  void navigateForward() {
    if (_navForwardStack.isEmpty) return;
    final target = _navForwardStack.removeLast();
    if (_meta.sessionId.isNotEmpty) {
      _navBackStack.add(SessionSummary(
        sessionId: _meta.sessionId,
        title: resolveHeaderTitle(),
        cwd: _workspace,
        updatedAt: DateTime.now().toIso8601String(),
      ));
    }
    loadConversation(target, recordHistory: false);
  }

  // --- Side Panel & Detail Panel Management ---

  void openOrFocusSideTab(SidePanelTab newTab) {
    _sidePanelOpen = true;
    _detailTab = AgyDetailTab.workspace;
    _panelOpen = true;

    if (newTab.isPreview) {
      final prevIdx = _sideTabs.indexWhere((t) => t.isPreview);
      if (prevIdx >= 0) {
        _sideTabs[prevIdx] = newTab;
        _sideTabIndex = prevIdx;
        _notify();
        return;
      }
    }
    if (newTab.kind == SidePanelTabKind.review) {
      final existing =
          _sideTabs.indexWhere((t) => t.kind == SidePanelTabKind.review);
      if (existing >= 0) {
        _sideTabIndex = existing;
        _notify();
        return;
      }
    } else if (newTab.kind == SidePanelTabKind.fileView &&
        newTab.filePath != null) {
      final existing =
          _sideTabs.indexWhere((t) => t.filePath == newTab.filePath);
      if (existing >= 0) {
        _sideTabIndex = existing;
        _notify();
        return;
      }
    } else if (newTab.kind == SidePanelTabKind.artifact &&
        newTab.artifactPath != null) {
      final existing =
          _sideTabs.indexWhere((t) => t.artifactPath == newTab.artifactPath);
      if (existing >= 0) {
        _sideTabIndex = existing;
        _notify();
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
        _notify();
        return;
      }
    } else if (newTab.kind == SidePanelTabKind.sidecar &&
        newTab.sidecarId != null) {
      final existing = _sideTabs.indexWhere(
          (t) => t.kind == SidePanelTabKind.sidecar && t.sidecarId == newTab.sidecarId);
      if (existing >= 0) {
        _sideTabIndex = existing;
        _notify();
        return;
      }
    }
    _sideTabs.add(newTab);
    _sideTabIndex = _sideTabs.length - 1;
    _notify();
  }

  void addNewSideTab() {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.newTab,
      title: '新标签页',
    ));
  }

  void openReviewInSidePanel() {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.review,
      title: 'Git 变更',
    ));
  }

  void openFilesInSidePanel() {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.files,
      title: '文件',
    ));
  }

  void openTerminalInSidePanel() {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.terminal,
      title: '终端',
    ));
  }

  void openBrowserInSidePanel(String url) {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.browser,
      title: Uri.tryParse(url)?.host ?? '网页预览',
      url: url,
    ));
  }

  Future<void> openFileInSidePanel(String path, {bool preview = true}) async {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    final base = trimmed.split('/').last;
    final dotIdx = base.lastIndexOf('.');
    final ext = dotIdx >= 0 ? base.substring(dotIdx).toLowerCase() : '';

    final fileApp = _mcpApps
        .where((a) =>
            a.entrypoints.any((e) => e.type == 'file' && e.extensions.contains(ext)))
        .firstOrNull;
    if (fileApp != null) {
      try {
        final opaqueUri = await client.registerOpaqueFile(trimmed);
        if (_disposed) return;
        _sideTabSeq++;
        openOrFocusSideTab(SidePanelTab(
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
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.fileView,
      title: base.isNotEmpty ? base : trimmed,
      filePath: trimmed,
      isPreview: preview,
    ));
  }

  void openArtifactInSidePanel(ArtifactItem artifact) {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.artifact,
      title: artifact.title,
      artifactPath: artifact.path,
    ));
  }

  void openMcpAppInSidePanel(
    McpAppTool app, {
    Map<String, dynamic>? initialArgs,
    Map<String, dynamic>? initialResult,
  }) {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.mcpApp,
      title: app.labelFor('aux_pane'),
      mcpAppTool: app,
      mcpInitialArgs: initialArgs,
      mcpInitialResult: initialResult,
    ));
  }

  void openSidecarInSidePanel(
    InstalledPluginInfo plugin,
    PluginSidecarInfo sidecar,
    SidecarViewInfo view,
  ) {
    _sideTabSeq++;
    openOrFocusSideTab(SidePanelTab(
      id: 'tab_$_sideTabSeq',
      kind: SidePanelTabKind.sidecar,
      title: view.title.isNotEmpty ? view.title : sidecar.displayName,
      sidecarId: sidecar.id,
      sidecarDir: sidecar.sidecarDir,
      sidecarViewPath: view.path,
    ));
  }

  void selectSideTab(int index) {
    _sideTabIndex = index;
    _notify();
  }

  void closeSideTab(int index) {
    if (index < 0 || index >= _sideTabs.length) return;
    _sideTabs.removeAt(index);
    if (_sideTabs.isEmpty) {
      _sidePanelOpen = false;
      _sidePanelMaximized = false;
      _sideTabIndex = 0;
    } else if (_sideTabIndex >= _sideTabs.length) {
      _sideTabIndex = _sideTabs.length - 1;
    }
    _notify();
  }

  void promotePreviewSideTab(int index) {
    if (index >= 0 && index < _sideTabs.length) {
      _sideTabs[index].isPreview = false;
      _notify();
    }
  }

  void replaceActiveSideTab(SidePanelTab replacement) {
    if (_sideTabs.isEmpty) return;
    final idx = _sideTabIndex.clamp(0, _sideTabs.length - 1);
    _sideTabs[idx] = replacement;
    _notify();
  }

  void toggleSidePanelMaximized() {
    _sidePanelMaximized = !_sidePanelMaximized;
    _notify();
  }

  void closeSidePanel() {
    _sidePanelOpen = false;
    _sidePanelMaximized = false;
    _panelOpen = false;
    _notify();
  }

  void handleUriLink(String href) {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return;

    if (trimmed.startsWith('sidecar://')) {
      final rest = trimmed.substring('sidecar://'.length);
      final slashIdx = rest.indexOf('/');
      for (final pl in _customizations.plugins.where((p) => p.enabled)) {
        for (final sc in pl.sidecars) {
          if (rest.startsWith(sc.id)) {
            final viewPath =
                rest.length > sc.id.length ? rest.substring(sc.id.length) : '/';
            final view = sc.views.firstOrNull ??
                SidecarViewInfo(
                  path: viewPath,
                  entrypoint: 'SIDECAR_UI_ENTRYPOINT_AUX_PANE',
                  title: sc.displayName,
                );
            openSidecarInSidePanel(pl, sc, view);
            return;
          }
        }
      }
      final fallbackId = slashIdx > 0 ? rest.substring(0, slashIdx) : rest;
      showToast('未找到已启用的 Sidecar：$fallbackId');
      return;
    }

    if (trimmed.startsWith('customization://')) {
      final dir = trimmed.substring('customization://'.length).split('?').first;
      setActiveSurface(
        MainSurfaceKind.customizations,
        customizationsTab: 1,
        targetPluginId: dir,
      );
      return;
    }

    if (trimmed.startsWith('antigravity://')) {
      if (trimmed.contains('/marketplaces/')) {
        final after = trimmed.split('/marketplaces/').last;
        final segs = after.split('/');
        if (segs.length >= 3 && segs[1] == 'plugins') {
          final id = segs[2].split(RegExp(r'[?#]')).first;
          setActiveSurface(
            MainSurfaceKind.customizations,
            customizationsTab: 0,
            targetPluginId: id,
          );
          return;
        }
      }
      if (trimmed.startsWith('antigravity://plugin/')) {
        final id = trimmed
            .substring('antigravity://plugin/'.length)
            .split(RegExp(r'[?#]'))
            .first;
        setActiveSurface(
          MainSurfaceKind.customizations,
          customizationsTab: 0,
          targetPluginId: id,
        );
        return;
      }
      setActiveSurface(MainSurfaceKind.customizations, customizationsTab: 0);
      return;
    }

    if (trimmed.startsWith('file://')) {
      openFileInSidePanel(trimmed.substring('file://'.length));
      return;
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      openBrowserInSidePanel(trimmed);
      return;
    }

    if (trimmed.startsWith('/')) {
      openFileInSidePanel(trimmed);
    }
  }

  // --- Quote, Contexts & Attachments ---

  void setQuote(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    _quotedText = clean;
    promptFocus.requestFocus();
    _notify();
  }

  void clearQuote() {
    if (_quotedText == null) return;
    _quotedText = null;
    _notify();
  }

  void editAndResend(String text) {
    promptCtrl.text = text;
    promptCtrl.selection = TextSelection.fromPosition(
      TextPosition(offset: promptCtrl.text.length),
    );
    promptFocus.requestFocus();
    _notify();
  }

  void updateModelContext(String label, String text) {
    _attachedAppContexts.removeWhere((c) => c.label == label);
    if (text.isNotEmpty) {
      _attachedAppContexts.add(AttachedAppContext(
        serverKey: label,
        label: label,
        text: text,
      ));
    }
    _notify();
  }

  void removeAttachmentAt(int idx) {
    if (idx < 0 || idx >= _attachments.length) return;
    _attachments.removeAt(idx);
    _notify();
  }

  void removeAppContextAt(int idx) {
    if (idx < 0 || idx >= _attachedAppContexts.length) return;
    _attachedAppContexts.removeAt(idx);
    _notify();
  }

  Future<void> pickAttachments() async {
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
          if (_disposed) return;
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
        } else if (isTextExt && sizeBytes <= 256 * 1024) {
          final bytes =
              f.bytes ?? (hasFileOnDisk ? await File(srcPath).readAsBytes() : null);
          if (bytes == null) continue;
          if (_disposed) return;
          _attachments.add(PendingAttachment(
            name: f.name,
            mimeType: 'text/plain',
            base64Data: utf8.decode(bytes, allowMalformed: true),
            isImage: false,
            isBinary: false,
            sizeBytes: bytes.length,
            sourcePath: srcPath,
          ));
        } else {
          String b64 = '';
          if (!hasFileOnDisk) {
            final bytes = f.bytes;
            if (bytes == null) continue;
            sizeBytes = bytes.length;
            b64 = base64Encode(bytes);
          }
          if (_disposed) return;
          _attachments.add(PendingAttachment(
            name: f.name,
            mimeType: _inferMimeType(ext),
            base64Data: b64,
            isImage: false,
            isBinary: true,
            sizeBytes: sizeBytes,
            sourcePath: srcPath,
          ));
        }
      }
      _notify();
    } catch (e) {
      showToast('读取附件失败: $e');
    }
  }

  void addPastedImage(Uint8List bytes, {String? mimeType, String? uri}) {
    if (_disposed) return;
    if (bytes.isEmpty) {
      showToast('无法读取剪贴板图片');
      return;
    }
    final sniffed = _sniffImageMime(bytes);
    final resolvedMime = sniffed ??
        ((mimeType != null &&
                mimeType.startsWith('image/') &&
                mimeType != 'image/*')
            ? mimeType
            : 'image/png');
    final ext = switch (resolvedMime) {
      'image/jpeg' || 'image/jpg' => 'jpg',
      'image/gif' => 'gif',
      'image/webp' => 'webp',
      'image/bmp' => 'bmp',
      'image/heic' => 'heic',
      'image/heif' => 'heif',
      _ => 'png',
    };
    final stamp = DateTime.now().millisecondsSinceEpoch;
    _attachments.add(PendingAttachment(
      name: 'pasted_image_$stamp.$ext',
      mimeType: resolvedMime,
      base64Data: base64Encode(bytes),
      isImage: true,
      isBinary: false,
      sizeBytes: bytes.length,
      previewBytes: bytes,
      sourcePath: uri,
    ));
    Feel.tick();
    _notify();
  }

  String? _sniffImageMime(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 6 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return 'image/bmp';
    }
    return null;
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

  // --- Model, Mode & Workspace ---

  Future<void> selectModel(String id) async {
    try {
      final updated = await client.setModel(id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_model', id);
      _savedModel = id;
      if (!_disposed) {
        _meta = updated;
        _notify();
      }
    } catch (e) {
      showToast('切换模型失败: $e');
    }
  }

  Future<void> loadOrchestratorConfig() async {
    try {
      final cfg = await client.getOrchestratorConfig();
      if (!_disposed) {
        _orchestratorConfig = cfg;
        _notify();
      }
    } catch (_) {
      // Keep local defaults if core is still booting.
    }
  }

  Future<void> updateOrchestratorConfig(OrchestratorConfig cfg) async {
    try {
      final saved = await client.setOrchestratorConfig(cfg);
      if (!_disposed) {
        _orchestratorConfig = saved;
        _notify();
      }
      showToast('已更新执行端：${saved.executor.model} · ${saved.executor.effort}（新对话生效）');
    } catch (e) {
      showToast('保存 Orchestrator 配置失败: $e');
    }
  }

  Future<void> selectMode(String id) async {
    try {
      final updated = await client.setMode(id);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_mode', id);
      _savedMode = id;
      if (!_disposed) {
        _meta = updated;
        _notify();
      }
    } catch (e) {
      showToast('切换模式失败: $e');
    }
  }

  Future<void> setWorkspace(String ws, {bool startNewSession = true}) async {
    final trimmed = ws.trim();
    if (trimmed.isEmpty) return;
    _workspace = trimmed;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('workspace', trimmed);
    unawaited(refreshWorkspaceMeta());
    unawaited(refreshCustomizationsAndApps());
    if (startNewSession && _status.sessionActive) {
      await newConversation();
    }
  }

  Future<void> setSkipPermissions(bool v) async {
    _skipPermissions = v;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('skip_permissions', v);
  }

  Future<void> saveOverviewPrefs(OverviewSectionPrefs next) async {
    _overviewPrefs = next;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ov_artifacts', next.showArtifacts);
    await prefs.setBool('ov_steps', next.showSteps);
    await prefs.setBool('ov_modified', next.showModifiedFiles);
    await prefs.setBool('ov_tasks', next.showBackgroundTasks);
    await prefs.setBool('ov_uploads', next.showUploads);
  }

  void respondPermission(dynamic rpcId, String? optionId) {
    _pendingPermission = null;
    _notify();
    client.respondPermission(rpcId, optionId);
  }

  // --- Timers, Phase & Live Speed Telemetry ---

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

  double? currentLiveTokPerSec() {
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

  void _startPhase(String label, {bool resetIfSame = false}) {
    if (!resetIfSame && _activePhaseLabel == label && _phaseStartedAt != null) {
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
      if (_disposed || (!_isStreaming && _activeTimers.isEmpty)) {
        _clockTicker?.cancel();
        _clockTicker = null;
        return;
      }
      liveClockTick.value++;
      var changed = false;
      if (_activeTimers.isNotEmpty) {
        final now = DateTime.now();
        for (final t in _activeTimers) {
          if (t.isAgyTool &&
              !t.isCron &&
              t.fireAt != null &&
              !t.triggered &&
              !now.isBefore(t.fireAt!)) {
            t.triggered = true;
            changed = true;
          }
        }
      }
      if (changed) {
        _notifyAux();
        _notify();
      }
    });
  }

  void createLocalTimer(Duration dur, String prompt) {
    final now = DateTime.now();
    final id = 'local_${now.microsecondsSinceEpoch}';
    final timer = Timer(dur, () {
      if (_disposed) return;
      cancelTimer(id);
      sendPrompt(prompt);
    });
    _activeTimers.add(ActiveScheduleTimer(
      id: id,
      isAgyTool: false,
      prompt: prompt,
      durationSeconds: dur.inSeconds,
      createdAt: now,
      fireAt: now.add(dur),
      localTimer: timer,
    ));
    _syncClockTicker();
    _syncKeepScreenOn();
    _notifyAux();
    _notify();
    showToast('已创建 ${formatCountdown(dur)} 后触发的定时任务');
  }

  void cancelTimer(String id) {
    final idx = _activeTimers.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    _activeTimers[idx].localTimer?.cancel();
    _activeTimers.removeAt(idx);
    _syncClockTicker();
    _syncKeepScreenOn();
    _notifyAux();
    _notify();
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
      return '配置定时 · $title';
    }
    if (k.contains('bash') ||
        k.contains('exec') ||
        t.contains('command') ||
        t.contains('run')) {
      return '运行 · $title';
    }
    if (k.contains('read') || t.contains('read') || t.contains('view')) {
      return '读取 · $title';
    }
    if (k.contains('edit') ||
        k.contains('write') ||
        t.contains('edit') ||
        t.contains('write')) {
      return '编辑 · $title';
    }
    if (k.contains('search') || t.contains('search') || t.contains('grep')) {
      return '搜索 · $title';
    }
    return '工具 · $title';
  }

  // --- WebSocket Events & Streaming ---

  void _handleEvent(Map<String, dynamic> evt) {
    if (_disposed) return;
    final type = evt['type']?.toString() ?? '';
    switch (type) {
      case 'status_changed':
        _status = EnvStatus.fromJson(
            (evt['status'] as Map<String, dynamic>?) ?? const {});
        _notify();
        break;
      case 'setup_log':
        _appendLog((evt['line'] ?? '').toString());
        break;
      case 'login_url':
        _loginUrl = evt['url']?.toString();
        _notify();
        break;
      case 'session_started':
        _meta = SessionMeta.fromJson(
            (evt['meta'] as Map<String, dynamic>?) ?? const {});
        _status = _status.copyWith(
          sessionActive: true,
          sessionId: _meta.sessionId,
          workspace: _meta.workspace,
        );
        _notify();
        _notifyAux();
        break;
      case 'session_info_update':
        final nextTitle = (evt['title'] ?? '').toString().trim();
        if (nextTitle.isNotEmpty) {
          _currentSessionTitle = nextTitle;
          _notify();
          unawaited(refreshSessions());
        }
        break;
      case 'user_text_chunk':
        _flushStreamBuffers();
        final text = (evt['text'] ?? '').toString();
        if (_messages.isNotEmpty && _messages.last.role == 'user') {
          _messages.last.text += text;
        } else {
          _messages.add(ChatMessage(
            id: 'u_${DateTime.now().microsecondsSinceEpoch}',
            role: 'user',
            text: text,
          ));
        }
        _notify();
        break;
      case 'user_image_chunk':
        _flushStreamBuffers();
        final b64 = (evt['data'] ?? '').toString();
        if (b64.isNotEmpty) {
          try {
            final bytes = base64Decode(b64);
            if (_messages.isEmpty || _messages.last.role != 'user') {
              _messages.add(ChatMessage(
                id: 'u_${DateTime.now().microsecondsSinceEpoch}',
                role: 'user',
              ));
            }
            _messages.last.images.add(bytes);
            _notify();
          } catch (_) {}
        }
        break;
      case 'agent_text_chunk':
        if (_pendingThoughtBuf.isNotEmpty) _flushStreamBuffers();
        _startPhase('生成回复');
        final textChunk = (evt['text'] ?? '').toString();
        _recordLiveChunk(textChunk);
        _pendingTextBuf.write(textChunk);
        _scheduleFlush();
        break;
      case 'agent_thought_chunk':
        if (_pendingTextBuf.isNotEmpty) _flushStreamBuffers();
        _startPhase('思考中');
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
        _plan = steps;
        _notify();
        _notifyAux();
        break;
      case 'usage_update':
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
        _notify();
        _notifyAux();
        break;
      case 'permission_request':
        _pendingPermission = PendingPermission(
          rpcId: evt['rpc_id'],
          title: (evt['title'] ?? '请求工具执行权限').toString(),
          options: (evt['options'] as List? ?? const []),
        );
        Feel.moment(Haptic.approval, Cue.approval);
        _notify();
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
        _texture.reset();

        _isStreaming = false;
        _stopping = false;
        _queuedPrompt = null;
        if (hitRate != null) _lastCacheHitRate = hitRate;
        if (crTok != null) _lastCacheReadTokens = crTok;
        if (inTok != null) _lastInputTokens = inTok;
        if (outTok != null) _lastOutputTokens = outTok;
        if (tokPerSec != null) _lastOutputTokPerSec = tokPerSec;
        if (_messages.isNotEmpty && _messages.last.role == 'agent') {
          final lastMsg = _messages.last;
          lastMsg.isStreaming = false;
          if (turnElapsed != null) lastMsg.turnDuration = turnElapsed;
          if (tokPerSec != null && tokPerSec > 0) {
            lastMsg.outputTokPerSec = tokPerSec;
          }
          if (hitRate != null) lastMsg.cacheHitRate = hitRate;
          if (outTok != null) lastMsg.outputTokens = outTok;
          if (crTok != null) lastMsg.cacheReadTokens = crTok;
          if (inTok != null) lastMsg.inputTokens = inTok;
        }
        if (turnElapsed != null && turnElapsed >= const Duration(seconds: 10)) {
          Feel.moment(Haptic.success, Cue.done);
        } else {
          Feel.moment(Haptic.settle);
        }
        _notify();
        _syncClockTicker();
        _syncKeepScreenOn();
        _notifyAux();
        unawaited(refreshSessions());
        unawaited(refreshWorkspaceMeta());
        if (queued != null && queued.trim().isNotEmpty) {
          Future<void>.delayed(const Duration(milliseconds: 120), () {
            if (!_disposed && !_isStreaming) {
              unawaited(sendPrompt(queued));
            }
          });
        }
        break;
      case 'error':
        _flushStreamBuffers();
        _stopPhaseTimer();
        _turnStartedAt = null;
        _resetLiveMetrics();
        _texture.reset();
        final msg = (evt['message'] ?? '未知错误').toString();
        _appendLog('[error] $msg');
        _isStreaming = false;
        _stopping = false;
        _queuedPrompt = null;
        final lowerMsg = msg.toLowerCase();
        if (lowerMsg.contains('agy acp process exited') ||
            lowerMsg.contains('session not started')) {
          _status = _status.copyWith(sessionActive: false);
          showToast('ACP 引擎已断开，正在自动恢复连接…');
          _autoRecoverTimer?.cancel();
          _autoRecoverTimer = Timer(const Duration(milliseconds: 900), () {
            if (!_disposed && !_status.sessionActive) {
              unawaited(startAcpSession(silent: true));
            }
          });
        } else {
          Feel.moment(Haptic.error, Cue.error);
          showToast(msg);
        }
        _notify();
        _syncClockTicker();
        _syncKeepScreenOn();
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

    if (_disposed) return;
    _isStreaming = true;
    if (_messages.isEmpty || _messages.last.role != 'agent') {
      _messages.add(ChatMessage(
        id: 'a_${DateTime.now().microsecondsSinceEpoch}',
        role: 'agent',
        isStreaming: true,
      ));
      _texture.reset();
    }
    final last = _messages.last;
    last.isStreaming = true;
    if (addThought.isNotEmpty) {
      last.appendThought(addThought);
    }
    if (addText.isNotEmpty) {
      last.appendText(addText);
      final beat = _texture.next(last.text);
      if (beat != null) Feel.stream(beat);
    }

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
    _notify();
    _autoFollowBottom();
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
    final isFailed = lowerStatus == 'failed' ||
        lowerStatus == 'error' ||
        lowerStatus == 'cancelled';

    if (!isDone) {
      _pauseLiveBurst();
      _startPhase(_toolPhaseLabel(title, kind), resetIfSame: false);
    }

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
      final wasDone = tools[idx].isCompleted || tools[idx].isFailed;
      tools[idx].title = title;
      tools[idx].status = status;
      if (kind != null) tools[idx].kind = kind;
      if (rawInPreview != null) tools[idx].rawInputPreview = rawInPreview;
      if (rawOutPreview != null) tools[idx].rawOutputPreview = rawOutPreview;
      if (!wasDone && isDone) {
        Feel.tool(ok: !isFailed);
      }
    } else {
      if (!isDone) {
        _startPhase(_toolPhaseLabel(title, kind), resetIfSame: true);
        Feel.tool(ok: null);
      } else {
        Feel.tool(ok: !isFailed);
      }
      tools.add(ToolCallItem(
        id: id,
        title: title,
        status: status,
        kind: kind,
        rawInputPreview: rawInPreview,
        rawOutputPreview: rawOutPreview,
      ));
      _messages.last.addToolSegment(id);
    }
    _handleScheduleToolEvent(id, title, rawInVal, rawOutVal);
    _notify();
    _autoFollowBottom();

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
        openMcpAppInSidePanel(matched, initialArgs: args, initialResult: result);
      }
    }

    _notifyAux();
  }

  String _clip(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max)}\n… [已截断]';

  void _appendLog(String line) {
    if (_disposed) return;
    _logs.add(line);
    if (_logs.length > 250) {
      _logs.removeRange(0, _logs.length - 250);
    }
    _notify();
  }

  // --- Sending, Queuing, Canceling & Slash ---

  Future<void> sendPrompt([
    String? overrideText,
    VoidCallback? onOpenUsage,
    VoidCallback? onOpenModels,
  ]) async {
    var text = (overrideText ?? promptCtrl.text).trim();
    if (text.isEmpty &&
        _attachments.isEmpty &&
        _attachedAppContexts.isEmpty &&
        (_quotedText == null || _quotedText!.isEmpty)) {
      return;
    }

    if (text.startsWith('/') && overrideText == null) {
      final handled = await handleSlashCommand(
        text,
        onOpenUsage: onOpenUsage,
        onOpenModels: onOpenModels,
      );
      if (handled) {
        promptCtrl.clear();
        return;
      }
    }

    // Queue automatically if already streaming and user hits send
    if (_isStreaming && overrideText == null && _attachments.isEmpty) {
      queuePrompt();
      return;
    }

    if (!_status.sessionActive) {
      if (!_status.rootfsInstalled || !_status.agyInstalled) {
        showToast('请先前往设置完成 Ubuntu Rootfs 与 agy 初始化');
        return;
      }
      final booted = await startAcpSession(silent: true);
      if (!booted) {
        showToast('正在连接 ACP 引擎失败，请检查设置中的运行环境');
        return;
      }
    }

    if (_quotedText != null && _quotedText!.isNotEmpty && overrideText == null) {
      final quotedLines = _quotedText!
          .split('\n')
          .take(12)
          .map((l) => '> $l')
          .join('\n');
      text = text.isEmpty ? quotedLines : '$quotedLines\n\n$text';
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
    if (overrideText == null) {
      promptCtrl.clear();
      _quotedText = null;
    }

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

    Feel.moment(Haptic.send, Cue.send);

    _activeSurface = MainSurfaceKind.chat;
    _attachments.clear();
    _attachedAppContexts.clear();
    _showSlashMenu = false;
    _showMentionMenu = false;
    if (isPlanFinished) _plan = const [];
    _isStreaming = true;
    _stopping = false;
    _turnStartedAt = DateTime.now();
    _resetLiveMetrics();
    _texture.reset();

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
    _notify();

    unawaited(AttachmentCache.instance.recordUserMessage(
      sessionId: _meta.sessionId,
      userText: text,
      images: sentImageBytes,
      files: fileBadges,
    ));
    _startPhase('连接模型', resetIfSame: true);
    _notifyAux();
    scrollToBottom(animate: true);

    try {
      await client.sendPrompt(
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
      _isStreaming = false;
      _stopping = false;
      _syncClockTicker();
      _syncKeepScreenOn();
      Feel.moment(Haptic.error, Cue.error);
      _notify();
      showToast('发送失败: $e');
    }
  }

  Future<void> cancelTurn() async {
    if (!_isStreaming && !_stopping) return;
    _stopping = true;
    _notify();
    try {
      await client.cancelTurn();
    } catch (_) {}
    _stopPhaseTimer();
    _turnStartedAt = null;
    _isStreaming = false;
    _stopping = false;
    if (_messages.isNotEmpty && _messages.last.role == 'agent') {
      _messages.last.isStreaming = false;
    }
    _syncClockTicker();
    _syncKeepScreenOn();
    _notify();
  }

  void queuePrompt() {
    var draft = promptCtrl.text.trim();
    if (draft.isEmpty && (_quotedText == null || _quotedText!.isEmpty)) return;
    if (_quotedText != null && _quotedText!.isNotEmpty) {
      final quotedLines = _quotedText!
          .split('\n')
          .take(12)
          .map((l) => '> $l')
          .join('\n');
      draft = draft.isEmpty ? quotedLines : '$quotedLines\n\n$draft';
      _quotedText = null;
    }
    promptCtrl.clear();
    _queuedPrompt = draft;
    _notify();
    showToast('已加入发送队列，将在本轮结束后发送');
  }

  void sendQueuedNow() {
    final q = _queuedPrompt;
    if (q == null || q.trim().isEmpty) return;
    _queuedPrompt = null;
    client.cancelTurn();
    _stopPhaseTimer();
    _isStreaming = false;
    _turnStartedAt = null;
    _resetLiveMetrics();
    if (_messages.isNotEmpty && _messages.last.role == 'agent') {
      _messages.last.isStreaming = false;
    }
    _notify();
    _syncClockTicker();
    _syncKeepScreenOn();
    Future<void>.delayed(const Duration(milliseconds: 160), () {
      if (!_disposed && !_isStreaming) {
        unawaited(sendPrompt(q));
      }
    });
  }

  void recallQueued() {
    final q = _queuedPrompt;
    _queuedPrompt = null;
    if (q != null && q.isNotEmpty) {
      promptCtrl.text = q;
      promptCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: q.length),
      );
      promptFocus.requestFocus();
    }
    _notify();
  }

  Future<bool> handleSlashCommand(
    String raw, {
    VoidCallback? onOpenUsage,
    VoidCallback? onOpenModels,
  }) async {
    final parts = raw.split(RegExp(r'\s+'));
    final cmd = parts.first.toLowerCase();
    switch (cmd) {
      case '/new':
        await newConversation();
        return true;
      case '/clear':
        showScrollToBottom.value = false;
        _messages.clear();
        _notify();
        return true;
      case '/usage':
        onOpenUsage?.call();
        return true;
      case '/models':
        onOpenModels?.call();
        return true;
      case '/plugin':
      case '/plugins':
        setActiveSurface(MainSurfaceKind.customizations, customizationsTab: 1);
        return true;
      case '/plan':
        final planMode = _meta.modes
            .where((m) => m.id.toLowerCase().contains('plan'))
            .firstOrNull;
        if (planMode != null) {
          await selectMode(planMode.id);
          showToast('已切换为规划模式: ${planMode.name}');
        } else {
          showToast('当前会话暂不支持规划模式');
        }
        return true;
      case '/schedule':
        if (parts.length < 3) {
          showToast('用法: /schedule <30s|5m|1h> <提示词>');
          return true;
        }
        final dur = _parseDuration(parts[1]);
        if (dur == null) {
          showToast('无效时长: ${parts[1]}（请使用如 30s、5m、1h）');
          return true;
        }
        final prompt = parts.sublist(2).join(' ');
        createLocalTimer(dur, prompt);
        return true;
      case '/help':
        _messages.add(ChatMessage(
          id: 'help_${DateTime.now().microsecondsSinceEpoch}',
          role: 'agent',
          text:
              '### 可用斜杠命令\n\n${kSlashCommands.map((c) => '- `${c.command}` — ${c.description}').join('\n')}',
        ));
        _notify();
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

  void insertSlashCommand(String cmd) {
    if (cmd == '/schedule') {
      promptCtrl.text = '/schedule 5m ';
      promptCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: promptCtrl.text.length),
      );
      _showSlashMenu = false;
      _notify();
    } else if (cmd == '/compact') {
      promptCtrl.clear();
      _showSlashMenu = false;
      _notify();
      unawaited(sendPrompt('/compact'));
    } else {
      promptCtrl.text = '$cmd ';
      promptCtrl.selection = TextSelection.fromPosition(
        TextPosition(offset: promptCtrl.text.length),
      );
      _showSlashMenu = false;
      _notify();
    }
  }

  void insertMention(String insert) {
    final text = promptCtrl.text;
    final cursor = promptCtrl.selection.baseOffset;
    final safeCursor =
        (cursor >= 0 && cursor <= text.length) ? cursor : text.length;
    final before = text.substring(0, safeCursor);
    final after = text.substring(safeCursor);
    final updatedBefore = before.replaceFirst(RegExp(r'@[^\s]*$'), insert);
    promptCtrl.text = '$updatedBefore$after';
    promptCtrl.selection = TextSelection.fromPosition(
      TextPosition(offset: updatedBefore.length),
    );
    _showMentionMenu = false;
    _notify();
  }

  void dismissAutocomplete() {
    if (!_showSlashMenu && !_showMentionMenu) return;
    _showSlashMenu = false;
    _showMentionMenu = false;
    _notify();
  }

  void scrollToBottom({bool animate = false}) {
    _followBottom = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !scrollCtrl.hasClients) return;
      if (animate) {
        scrollCtrl.animateTo(
          scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      } else {
        scrollCtrl.jumpTo(scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  // --- Display helpers ---

  String resolveHeaderTitle() {
    if (_activeSurface == MainSurfaceKind.customizations) return '插件与自定义';
    if (_activeSurface == MainSurfaceKind.automations) return '定时任务';
    if (_activeSurface == MainSurfaceKind.globalPlugin &&
        _activeGlobalPlugin != null) {
      return _activeGlobalPlugin!.labelFor('global');
    }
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
      return 'Antigravity';
    }
    return '新对话';
  }

  String shortWorkspaceName() {
    final trimmed = _workspace.trim();
    if (trimmed.isEmpty || trimmed == '/') return '/';
    final parts = trimmed.split('/').where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? trimmed : parts.last;
  }

  String? compactQuotaSummary() {
    final activeItem =
        _quota.where((q) => !q.disabled && q.window == '5h').firstOrNull ??
            _quota.where((q) => !q.disabled).firstOrNull;
    if (activeItem == null || activeItem.percent == null) return null;
    final pct = (activeItem.percent!.clamp(0.0, 1.0) * 100).round();
    return '${activeItem.window == '5h' ? '5h ' : ''}$pct%';
  }

  String activeModelName() {
    return _meta.models
            .where((m) => m.id == _meta.currentModel)
            .map((m) => m.name)
            .firstOrNull ??
        (_meta.currentModel.isNotEmpty ? _meta.currentModel : '选择模型');
  }

  (double, double) densityMetrics() {
    switch (_chatDensity) {
      case 'compact':
        return (760.0, 4.0);
      case 'spacious':
        return (680.0, 11.0);
      default:
        return (720.0, 7.0);
    }
  }

  List<({InstalledPluginInfo plugin, PluginSidecarInfo sidecar, SidecarViewInfo view})>
      collectAuxPaneSidecars() {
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
}

class AgyScope extends InheritedNotifier<AgyController> {
  const AgyScope({
    super.key,
    required AgyController controller,
    required super.child,
  }) : super(notifier: controller);

  static AgyController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AgyScope>();
    assert(scope != null, 'AgyScope not found in widget tree');
    return scope!.notifier!;
  }

  static AgyController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AgyScope>()?.notifier;
  }

  static AgyController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AgyScope>();
    assert(scope != null, 'AgyScope not found in widget tree');
    return scope!.notifier!;
  }

  static AgyController? maybeRead(BuildContext context) {
    return context.getInheritedWidgetOfExactType<AgyScope>()?.notifier;
  }
}
