import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AgyMobileApp());
}

enum UiStyle { m3e, miuix }

class AgyMobileApp extends StatefulWidget {
  const AgyMobileApp({super.key});

  @override
  State<AgyMobileApp> createState() => _AgyMobileAppState();
}

class _AgyMobileAppState extends State<AgyMobileApp> {
  ThemeMode _themeMode = ThemeMode.system;
  UiStyle _uiStyle = UiStyle.m3e;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('theme_mode');
    final savedUi = prefs.getString('ui_style');
    if (!mounted) return;
    setState(() {
      if (saved != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (m) => m.name == saved,
          orElse: () => ThemeMode.system,
        );
      }
      if (savedUi != null) {
        _uiStyle = UiStyle.values.firstWhere(
          (u) => u.name == savedUi,
          orElse: () => UiStyle.m3e,
        );
      }
    });
  }

  Future<void> _setTheme(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.name);
  }

  Future<void> _setUiStyle(UiStyle style) async {
    setState(() => _uiStyle = style);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ui_style', style.name);
  }

  ThemeData _buildExpressiveTheme(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF4285F4),
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.expressive,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      appBarTheme: AppBarTheme(
        toolbarHeight: 46,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(0.45)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  ThemeData _buildMiuixTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF3482FF),
      brightness: brightness,
    ).copyWith(
      primary: const Color(0xFF3482FF),
      surface: isDark ? const Color(0xFF000000) : const Color(0xFFF7F7F7),
      surfaceContainerLowest: isDark ? const Color(0xFF0D0D0F) : const Color(0xFFFFFFFF),
      surfaceContainerLow: isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
      surfaceContainerHigh: isDark ? const Color(0xFF262629) : const Color(0xFFEFEFF2),
      surfaceContainerHighest: isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE5E5EA),
      primaryContainer: isDark ? const Color(0xFF16335F) : const Color(0xFFE3EEFF),
      onPrimaryContainer: isDark ? const Color(0xFFD6E6FF) : const Color(0xFF003B99),
      secondaryContainer: isDark ? const Color(0xFF242428) : const Color(0xFFE9E9EE),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        toolbarHeight: 46,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: const MiuixSquircleBorder(cornerRadius: 20),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(0.35)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lightTheme =
        _uiStyle == UiStyle.miuix ? _buildMiuixTheme(Brightness.light) : _buildExpressiveTheme(Brightness.light);
    final darkTheme =
        _uiStyle == UiStyle.miuix ? _buildMiuixTheme(Brightness.dark) : _buildExpressiveTheme(Brightness.dark);
    final platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final isDark = _themeMode == ThemeMode.dark ||
        (_themeMode == ThemeMode.system && platformBrightness == Brightness.dark);
    return MiuixTheme(
      data: isDark ? MiuixThemeData.dark() : MiuixThemeData.light(),
      child: MaterialApp(
        title: 'AGY Mobile',
        debugShowCheckedModeBanner: false,
        themeMode: _themeMode,
        theme: lightTheme,
        darkTheme: darkTheme,
        home: HomeShell(
          themeMode: _themeMode,
          onThemeChanged: _setTheme,
          uiStyle: _uiStyle,
          onUiStyleChanged: _setUiStyle,
        ),
      ),
    );
  }
}

/// CLI-style horizontal shimmer sweep for active tool calls and thinking status.
class ShimmerText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Color baseColor;
  final Color highlightColor;

  const ShimmerText({
    super.key,
    required this.text,
    required this.style,
    required this.baseColor,
    required this.highlightColor,
  });

  @override
  State<ShimmerText> createState() => _ShimmerTextState();
}

class _ShimmerTextState extends State<ShimmerText> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) {
        final slide = _ctrl.value * 2.4 - 0.7;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [widget.baseColor, widget.highlightColor, widget.baseColor],
              stops: [
                (slide - 0.35).clamp(0.0, 1.0),
                slide.clamp(0.0, 1.0),
                (slide + 0.35).clamp(0.0, 1.0),
              ],
            ).createShader(bounds);
          },
          child: child,
        );
      },
      child: Text(widget.text, style: widget.style, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  final bool pulse;

  const _PulseDot({required this.color, required this.pulse});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (widget.pulse) _ctrl.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulse && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.pulse && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = 0;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final scale = widget.pulse ? 0.85 + 0.35 * _ctrl.value : 1.0;
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
              boxShadow: widget.pulse
                  ? [
                      BoxShadow(
                        color: widget.color.withOpacity(0.45 * _ctrl.value),
                        blurRadius: 6,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          ),
        );
      },
    );
  }
}

class _AnimatedMessageEntry extends StatefulWidget {
  final Widget child;
  const _AnimatedMessageEntry({super.key, required this.child});

  @override
  State<_AnimatedMessageEntry> createState() => _AnimatedMessageEntryState();
}

class _AnimatedMessageEntryState extends State<_AnimatedMessageEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    final curve = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _fade = curve;
    _slide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(curve);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

class _SpringTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _SpringTap({required this.child, this.onTap});

  @override
  State<_SpringTap> createState() => _SpringTapState();
}

class _SpringTapState extends State<_SpringTap> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _scale = 1.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this)
      ..addListener(() => setState(() => _scale = _ctrl.value));
    _ctrl.value = 1.0;
  }

  void _animateTo(double target) {
    final sim = SpringSimulation(
      const SpringDescription(mass: 1.0, stiffness: 520, damping: 24),
      _scale,
      target,
      0.0,
    );
    _ctrl.animateWith(sim);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _animateTo(0.95),
      onTapUp: (_) {
        _animateTo(1.0);
        HapticFeedback.selectionClick();
        widget.onTap?.call();
      },
      onTapCancel: () => _animateTo(1.0),
      child: Transform.scale(scale: _scale, child: widget.child),
    );
  }
}

class ModelFamily {
  final String baseId;
  final String displayName;
  /// Ordered list of (effortKey, fullModelId), e.g. ('low', 'gemini-4-neon-low')
  final List<(String, String)> variants;

  const ModelFamily({
    required this.baseId,
    required this.displayName,
    required this.variants,
  });
}

class PendingAttachment {
  final String name;
  final String mimeType;
  final bool isImage;
  final Uint8List? previewBytes;
  final String dataPayload; // base64 for images, utf8 text (or base64 note) for files

  const PendingAttachment({
    required this.name,
    required this.mimeType,
    required this.isImage,
    required this.previewBytes,
    required this.dataPayload,
  });
}

class ChatMessage {
  final bool isUser;
  String text;
  String thought;
  final List<String> attachmentNames;
  final List<Uint8List> images;
  final List<ToolCallItem> tools;

  ChatMessage({
    required this.isUser,
    this.text = '',
    this.thought = '',
    List<String>? attachmentNames,
    List<Uint8List>? images,
    List<ToolCallItem>? tools,
  })  : attachmentNames = attachmentNames ?? [],
        images = images ?? [],
        tools = tools ?? [];
}

class ToolCallItem {
  final String id;
  String title;
  String status;
  String? kind;
  String? detail;
  ToolCallItem({
    required this.id,
    required this.title,
    required this.status,
    this.kind,
    this.detail,
  });
}

class PendingPermission {
  final dynamic rpcId;
  final String title;
  final List<PermissionOption> options;
  PendingPermission({required this.rpcId, required this.title, required this.options});
}

class ActiveScheduleTimer {
  final String toolCallId;
  String? taskId;
  String prompt;
  int? durationSeconds;
  String? cronExpression;
  final DateTime createdAt;
  DateTime? fireAt;
  bool triggered;

  ActiveScheduleTimer({
    required this.toolCallId,
    this.taskId,
    required this.prompt,
    this.durationSeconds,
    this.cronExpression,
    required this.createdAt,
    this.fireAt,
    this.triggered = false,
  });

  bool get isCron => cronExpression != null && cronExpression!.isNotEmpty;

  Duration get remaining {
    if (fireAt == null) return Duration.zero;
    final diff = fireAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  double? get progress {
    if (durationSeconds == null || durationSeconds! <= 0 || fireAt == null) return null;
    final elapsed = DateTime.now().difference(createdAt).inMilliseconds;
    return (elapsed / (durationSeconds! * 1000)).clamp(0.0, 1.0);
  }
}

class HomeShell extends StatefulWidget {
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final UiStyle uiStyle;
  final ValueChanged<UiStyle> onUiStyleChanged;

  const HomeShell({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    required this.uiStyle,
    required this.onUiStyleChanged,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  bool get _isMiuix => widget.uiStyle == UiStyle.miuix;

  ShapeBorder _panelShape(double radius, {BorderSide side = BorderSide.none}) {
    if (_isMiuix) {
      return MiuixSquircleBorder(cornerRadius: radius, side: side);
    }
    return RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: side);
  }

  MiuixBasicComponentColors? _miuixTitleColor(BuildContext ctx, bool active) {
    if (!active) return null;
    final p = MiuixTheme.of(ctx).colors.primary;
    return MiuixBasicComponentColors(color: p, disabledColor: p.withOpacity(0.4));
  }

  Widget _uiCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(14),
    VoidCallback? onTap,
    double miuixRadius = 16,
  }) {
    if (_isMiuix) {
      return MiuixCard(
        cornerRadius: miuixRadius,
        insideMargin: padding,
        onPressed: onTap,
        feedbackType: onTap != null ? MiuixPressFeedbackType.sink : MiuixPressFeedbackType.none,
        child: child,
      );
    }
    if (onTap != null) {
      return Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
    }
    return Card(child: Padding(padding: padding, child: child));
  }

  Widget _uiPrimaryButton({
    required Widget child,
    required VoidCallback? onPressed,
    double? minWidth,
  }) {
    if (_isMiuix) {
      return MiuixButton(
        onPressed: onPressed,
        enabled: onPressed != null,
        minWidth: minWidth ?? MiuixButtonDefaults.minWidth,
        colors: MiuixButtonDefaults.buttonColorsPrimary(context),
        child: child,
      );
    }
    return FilledButton(onPressed: onPressed, child: child);
  }

  Widget _uiSecondaryButton({
    required Widget child,
    required VoidCallback? onPressed,
  }) {
    if (_isMiuix) {
      return MiuixButton(
        onPressed: onPressed,
        enabled: onPressed != null,
        colors: MiuixButtonDefaults.buttonColors(context),
        child: child,
      );
    }
    return OutlinedButton(onPressed: onPressed, child: child);
  }

  Widget _uiIconButton({
    required IconData icon,
    required VoidCallback? onPressed,
    String? tooltip,
    double size = 19,
    Color? bgColor,
    Color? iconColor,
  }) {
    if (_isMiuix) {
      return MiuixIconButton(
        onPressed: onPressed,
        enabled: onPressed != null,
        backgroundColor: bgColor,
        minWidth: 36,
        minHeight: 36,
        child: Icon(icon, size: size, color: iconColor),
      );
    }
    return IconButton(
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: size, color: iconColor),
      tooltip: tooltip,
      onPressed: onPressed,
    );
  }

  Widget _uiProgressBar({
    required double value,
    Color? color,
    double height = 6,
  }) {
    if (_isMiuix) {
      final mc = MiuixTheme.of(context).colors;
      return MiuixLinearProgressIndicator(
        progress: value,
        height: height,
        colors: color != null
            ? MiuixProgressIndicatorColors(
                foregroundColor: color,
                disabledForegroundColor: color.withOpacity(0.4),
                backgroundColor: mc.tertiaryContainer,
              )
            : null,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LinearProgressIndicator(
          value: v,
          minHeight: height,
          color: color,
        ),
      ),
    );
  }
  static const _effortOrder = ['low', 'medium', 'high', 'xhigh', 'max'];
  static const _effortLabels = {
    'low': '低 (Low)',
    'medium': '中 (Medium)',
    'high': '高 (High)',
    'xhigh': '极高 (XHigh)',
    'max': '最大 (Max)',
  };

  final _core = CoreClient();
  final _inputCtrl = TextEditingController();
  final _cmdCtrl = TextEditingController();
  final _authCodeCtrl = TextEditingController();
  final _wsCtrl = TextEditingController(text: '/workspace');
  final _scrollCtrl = ScrollController();

  int _tab = 0;
  EnvStatus _status = const EnvStatus();
  SessionMeta? _meta;
  List<SessionSummary> _sessions = const [];
  List<QuotaItem> _quotas = const [];
  final List<PendingAttachment> _attachments = [];
  bool _loadingQuota = false;
  bool _autoConnecting = false;
  bool _showRightPane = true;
  List<PlanStep> _planSteps = const [];
  int? _ctxUsed;
  int? _ctxSize;
  bool _busy = false;
  bool _showSlashBar = false;
  bool _showScrollDown = false;
  bool _skipPermissions = false;
  String? _savedMode;
  String? _savedModel;
  String? _loginUrl;
  final List<ChatMessage> _messages = [];
  final List<String> _logs = [];
  final List<ActiveScheduleTimer> _activeTimers = [];
  Timer? _timerTicker;
  bool _isReplayingHistory = false;
  PendingPermission? _pendingPerm;
  StreamSubscription<Map<String, dynamic>>? _sub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scrollCtrl.addListener(_onChatScroll);
    _initCore();
  }

  void _onChatScroll() {
    if (!_scrollCtrl.hasClients) return;
    final distFromBottom = _scrollCtrl.position.maxScrollExtent - _scrollCtrl.offset;
    final show = distFromBottom > 180;
    if (show != _showScrollDown && mounted) {
      setState(() => _showScrollDown = show);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reconnectIfNeeded();
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final ws = prefs.getString('workspace');
    if (ws != null && ws.isNotEmpty) _wsCtrl.text = ws;
    _skipPermissions = prefs.getBool('skip_permissions') ?? false;
    _savedMode = prefs.getString('saved_mode');
    _savedModel = prefs.getString('saved_model');
  }

  Future<void> _savePref(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is String) await prefs.setString(key, value);
    if (value is bool) await prefs.setBool(key, value);
  }

  /// Re-apply user's persisted mode & model after session start/load/new so they never reset!
  Future<void> _applySavedPreferences(SessionMeta meta) async {
    var current = meta;
    if (_savedMode != null &&
        _savedMode!.isNotEmpty &&
        _savedMode != current.currentMode &&
        current.modes.any((m) => m.id == _savedMode)) {
      try {
        current = await _core.setMode(_savedMode!);
      } catch (_) {}
    }
    if (_savedModel != null &&
        _savedModel!.isNotEmpty &&
        _savedModel != current.currentModel &&
        current.models.any((m) => m.id == _savedModel)) {
      try {
        current = await _core.setModel(_savedModel!);
      } catch (_) {}
    }
    if (mounted) setState(() => _meta = current);
  }

  Future<void> _reconnectIfNeeded() async {
    await _refreshStatus();
    if (!_status.sessionActive &&
        _status.rootAvailable &&
        _status.rootfsInstalled &&
        _status.agyInstalled) {
      await _autoStartAndResume();
    } else if (_status.sessionActive && _meta == null) {
      final meta = await _core.getSessionMeta();
      if (mounted && meta != null) {
        setState(() => _meta = meta);
        await _refreshSessions();
      }
    }
  }

  Future<void> _initCore() async {
    await _loadPrefs();
    _sub = _core.events.listen(_onCoreEvent);
    await _core.startDaemon();
    await _refreshStatus();

    final existingMeta = await _core.getSessionMeta();
    if (mounted && existingMeta != null) {
      setState(() => _meta = existingMeta);
      await _applySavedPreferences(existingMeta);
      await _refreshSessions();
      if (_messages.isEmpty && existingMeta.sessionId.isNotEmpty) {
        _isReplayingHistory = true;
        try {
          await _core.loadSession(
            existingMeta.sessionId,
            cwd: existingMeta.workspace.isEmpty ? '/workspace' : existingMeta.workspace,
          );
        } catch (_) {
        } finally {
          _isReplayingHistory = false;
        }
      }
    } else if (_status.rootAvailable && _status.rootfsInstalled && _status.agyInstalled) {
      await _autoStartAndResume();
    }

    _refreshQuota();
  }

  Future<void> _autoStartAndResume() async {
    if (_autoConnecting) return;
    if (mounted) setState(() => _autoConnecting = true);
    try {
      final meta = await _core.startSession(
        workspace: _wsCtrl.text.trim().isEmpty ? '/workspace' : _wsCtrl.text.trim(),
        skipPermissions: _skipPermissions,
      );
      if (mounted) setState(() => _meta = meta);
      await _refreshStatus();
      await _refreshSessions();
      SessionMeta activeMeta = meta;
      if (_sessions.isNotEmpty && _messages.isEmpty) {
        final latest = _sessions.first;
        if (latest.sessionId.isNotEmpty && latest.sessionId != meta.sessionId) {
          _isReplayingHistory = true;
          try {
            activeMeta = await _core.loadSession(
              latest.sessionId,
              cwd: latest.cwd.isEmpty ? '/workspace' : latest.cwd,
            );
          } finally {
            _isReplayingHistory = false;
          }
        }
      }
      await _applySavedPreferences(activeMeta);
    } catch (e) {
      _appendLog('[auto-connect] $e');
    } finally {
      if (mounted) setState(() => _autoConnecting = false);
    }
  }

  Future<bool> _confirmInterruptIfNeeded(String actionLabel) async {
    if (!_busy && _activeTimers.isEmpty) return true;
    final reasons = <String>[];
    if (_busy) reasons.add('AI 正在生成/执行任务');
    if (_activeTimers.isNotEmpty) reasons.add('有 ${_activeTimers.length} 个定时任务正在运行');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('当前对话正在运行'),
        content: Text(
          '当前对话${reasons.join("，且")}。\n$actionLabel 会中断当前会话及后台定时器，确定继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('留在当前对话'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('强制切换'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _refreshQuota() async {
    if (_loadingQuota) return;
    if (mounted) setState(() => _loadingQuota = true);
    try {
      final items = await _core.getQuota();
      if (mounted) setState(() => _quotas = items);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingQuota = false);
    }
  }

  Future<void> _refreshSessions() async {
    try {
      final list = await _core.listSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (_) {}
  }

  Future<void> _createNewConversation() async {
    if (!await _confirmInterruptIfNeeded('新建对话')) return;
    final ws = _wsCtrl.text.trim().isEmpty ? '/workspace' : _wsCtrl.text.trim();
    try {
      final meta = _status.sessionActive
          ? await _core.newSession(workspace: ws)
          : await _core.startSession(workspace: ws, skipPermissions: _skipPermissions);
      setState(() {
        _meta = meta;
        _messages.clear();
        _planSteps = const [];
        _activeTimers.clear();
        _timerTicker?.cancel();
        _timerTicker = null;
        _ctxUsed = null;
        _ctxSize = null;
        _busy = false;
      });
      await _applySavedPreferences(meta);
      await _refreshStatus();
      await _refreshSessions();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('新建对话失败: $e')));
      }
    }
  }

  Future<void> _switchToSession(SessionSummary s) async {
    if (s.sessionId == _meta?.sessionId && _messages.isNotEmpty) return;
    if (!await _confirmInterruptIfNeeded('切换对话')) return;
    setState(() {
      _messages.clear();
      _planSteps = const [];
      _activeTimers.clear();
      _timerTicker?.cancel();
      _timerTicker = null;
      _ctxUsed = null;
      _ctxSize = null;
      _busy = false;
    });
    _isReplayingHistory = true;
    try {
      if (!_status.sessionActive) {
        await _core.startSession(
          workspace: s.cwd.isEmpty ? '/workspace' : s.cwd,
          skipPermissions: _skipPermissions,
        );
      }
      final meta = await _core.loadSession(
        s.sessionId,
        cwd: s.cwd.isEmpty ? '/workspace' : s.cwd,
      );
      await _applySavedPreferences(meta);
      await _refreshStatus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切换对话失败: $e')));
      }
    } finally {
      _isReplayingHistory = false;
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final st = await _core.getStatus();
      if (mounted) setState(() => _status = st);
    } catch (e) {
      _appendLog('Status error: $e');
    }
  }

  void _appendLog(String line) {
    if (!mounted) return;
    setState(() {
      _logs.add(line);
      if (_logs.length > 400) _logs.removeRange(0, _logs.length - 400);
    });
  }

  void _onCoreEvent(Map<String, dynamic> evt) {
    final type = evt['type']?.toString() ?? '';
    switch (type) {
      case 'status_changed':
        if (evt['status'] is Map<String, dynamic>) {
          setState(() => _status = EnvStatus.fromJson(evt['status']));
        }
        break;
      case 'setup_log':
        _appendLog((evt['line'] ?? '').toString());
        break;
      case 'login_url':
        setState(() => _loginUrl = (evt['url'] ?? '').toString());
        break;
      case 'session_started':
        if (evt['meta'] is Map<String, dynamic>) {
          setState(() => _meta = SessionMeta.fromJson(evt['meta']));
        }
        _refreshStatus();
        _refreshSessions();
        break;
      case 'user_text_chunk':
        setState(() {
          if (_messages.isEmpty || !_messages.last.isUser) {
            _messages.add(ChatMessage(isUser: true));
          }
          _messages.last.text += (evt['text'] ?? '').toString();
        });
        _scrollToBottom();
        break;
      case 'user_image_chunk':
        final b64 = (evt['data'] ?? '').toString();
        if (b64.isNotEmpty) {
          try {
            final bytes = base64Decode(b64);
            setState(() {
              if (_messages.isEmpty || !_messages.last.isUser) {
                _messages.add(ChatMessage(isUser: true));
              }
              _messages.last.images.add(bytes);
            });
            _scrollToBottom();
          } catch (_) {}
        }
        break;
      case 'plan_update':
        final steps = (evt['steps'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PlanStep.fromJson)
            .toList();
        setState(() => _planSteps = steps);
        break;
      case 'usage_update':
        setState(() {
          if (evt['used'] is num) _ctxUsed = (evt['used'] as num).toInt();
          if (evt['size'] is num) _ctxSize = (evt['size'] as num).toInt();
        });
        break;
      case 'agent_text_chunk':
        setState(() {
          if (_messages.isEmpty || _messages.last.isUser) {
            _messages.add(ChatMessage(isUser: false));
          }
          _messages.last.text += (evt['text'] ?? '').toString();
          // Clear one-shot timers that already fired once the wakeup turn replies
          _activeTimers.removeWhere(
            (t) => !t.isCron && t.fireAt != null && DateTime.now().isAfter(t.fireAt!.subtract(const Duration(seconds: 2))),
          );
          if (_activeTimers.isEmpty) {
            _timerTicker?.cancel();
            _timerTicker = null;
          }
        });
        _scrollToBottom();
        break;
      case 'agent_thought_chunk':
        setState(() {
          if (_messages.isEmpty || _messages.last.isUser) {
            _messages.add(ChatMessage(isUser: false));
          }
          _messages.last.thought += (evt['text'] ?? '').toString();
        });
        break;
      case 'tool_call':
        setState(() {
          if (_messages.isEmpty || _messages.last.isUser) {
            _messages.add(ChatMessage(isUser: false));
          }
          final id = (evt['id'] ?? '').toString();
          final title = (evt['title'] ?? 'Tool').toString();
          final status = (evt['status'] ?? 'in_progress').toString();
          final kind = evt['kind']?.toString();
          final rawIn = evt['raw_input'];
          final rawOut = evt['raw_output'];
          String? detail;
          if (rawIn != null || rawOut != null) {
            final buf = StringBuffer();
            if (rawIn != null) {
              buf.writeln('Input:\n${const JsonEncoder.withIndent('  ').convert(rawIn)}');
            }
            if (rawOut != null) {
              buf.writeln('Output:\n${const JsonEncoder.withIndent('  ').convert(rawOut)}');
            }
            detail = buf.toString().trim();
          }
          final idx = _messages.last.tools.indexWhere((t) => t.id == id);
          if (idx >= 0) {
            _messages.last.tools[idx].title = title;
            _messages.last.tools[idx].status = status;
            if (kind != null) _messages.last.tools[idx].kind = kind;
            if (detail != null) _messages.last.tools[idx].detail = detail;
          } else {
            _messages.last.tools.add(
              ToolCallItem(id: id, title: title, status: status, kind: kind, detail: detail),
            );
          }
          if (_busy && !_isReplayingHistory) {
            _handleScheduleToolEvent(id, title, rawIn, rawOut);
          }
        });
        _scrollToBottom();
        break;
      case 'permission_request':
        final opts = (evt['options'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PermissionOption.fromJson)
            .toList();
        setState(() {
          _pendingPerm = PendingPermission(
            rpcId: evt['rpc_id'],
            title: (evt['title'] ?? 'Permission requested').toString(),
            options: opts,
          );
        });
        break;
      case 'turn_complete':
        setState(() => _busy = false);
        _refreshQuota();
        break;
      case 'error':
        final msg = (evt['message'] ?? 'Unknown error').toString();
        _appendLog('[ERROR] $msg');
        setState(() => _busy = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
        break;
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  /// Group flat ACP model IDs (e.g. `gemini-4-neon-low/medium/high/xhigh`) into families + efforts.
  List<ModelFamily> _groupModels(List<ModelInfo> models) {
    final Map<String, List<(String, String)>> byBase = {};
    final Map<String, String> baseNames = {};
    final effortSuffix = RegExp(r'-(low|medium|high|xhigh|max)$');
    final nameParen = RegExp(r'\s*\((Low|Medium|High|XHigh|Max)\)\s*$', caseSensitive: false);

    for (final m in models) {
      final match = effortSuffix.firstMatch(m.id);
      final effort = match != null ? match.group(1)! : 'default';
      final baseId = match != null ? m.id.substring(0, match.start) : m.id;
      final cleanName = m.name.replaceFirst(nameParen, '').trim();
      byBase.putIfAbsent(baseId, () => []).add((effort, m.id));
      baseNames.putIfAbsent(baseId, () => cleanName.isEmpty ? baseId : cleanName);
    }

    final families = <ModelFamily>[];
    for (final entry in byBase.entries) {
      final variants = List<(String, String)>.from(entry.value);
      variants.sort((a, b) {
        final ia = _effortOrder.indexOf(a.$1);
        final ib = _effortOrder.indexOf(b.$1);
        return (ia == -1 ? 99 : ia).compareTo(ib == -1 ? 99 : ib);
      });
      families.add(ModelFamily(
        baseId: entry.key,
        displayName: baseNames[entry.key]!,
        variants: variants,
      ));
    }
    return families;
  }

  Future<void> _showModelPicker() async {
    final models = _meta?.models ?? const [];
    if (models.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('正在连接会话以加载模型列表…')),
      );
      return;
    }
    final families = _groupModels(models);
    String activeModelId = _meta?.currentModel ?? models.first.id;

    ModelFamily findFamily(String id) {
      for (final f in families) {
        if (f.variants.any((v) => v.$2 == id)) return f;
      }
      return families.first;
    }

    ModelFamily selectedFamily = findFamily(activeModelId);
    int effortIndex = selectedFamily.variants.indexWhere((v) => v.$2 == activeModelId);
    if (effortIndex < 0) effortIndex = 0;

    final pickedId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: _isMiuix ? MiuixTheme.of(context).colors.background : null,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final cs = Theme.of(ctx).colorScheme;
          final variants = selectedFamily.variants;
          final currentEffortKey = variants[effortIndex].$1;
          final currentEffortLabel = _effortLabels[currentEffortKey] ?? currentEffortKey;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('模型与思考强度', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                      if (_isMiuix)
                        MiuixButton(
                          colors: MiuixButtonDefaults.buttonColorsPrimary(ctx),
                          onPressed: () => Navigator.pop(ctx, variants[effortIndex].$2),
                          child: const Text('应用'),
                        )
                      else
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, variants[effortIndex].$2),
                          child: const Text('应用'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Effort Slider (official MiuixBasicComponent.bottomAction in Miuix mode; M3 Slider in M3E)
                  if (variants.length > 1)
                    if (_isMiuix)
                      MiuixCard(
                        cornerRadius: 16,
                        child: MiuixBasicComponent(
                          insideMargin: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                          title: '思考强度',
                          summary: currentEffortLabel,
                          bottomAction: MiuixSlider(
                            value: effortIndex.toDouble(),
                            min: 0,
                            max: (variants.length - 1).toDouble(),
                            steps: variants.length > 2 ? variants.length - 2 : 0,
                            showKeyPoints: true,
                            onValueChanged: (v) {
                              final next = v.round();
                              if (next != effortIndex) {
                                HapticFeedback.selectionClick();
                                setSheetState(() => effortIndex = next);
                              }
                            },
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                        decoration: ShapeDecoration(
                          color: cs.surfaceContainerHigh,
                          shape: _panelShape(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.psychology_alt_outlined, size: 16),
                                const SizedBox(width: 6),
                                const Text('思考强度', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                const Spacer(),
                                Text(
                                  currentEffortLabel,
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: cs.primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Slider(
                              value: effortIndex.toDouble(),
                              min: 0,
                              max: (variants.length - 1).toDouble(),
                              divisions: variants.length - 1,
                              label: currentEffortLabel,
                              onChanged: (v) {
                                final next = v.round();
                                if (next != effortIndex) {
                                  HapticFeedback.selectionClick();
                                  setSheetState(() => effortIndex = next);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: _isMiuix
                        ? MiuixCard(
                            cornerRadius: 16,
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: families.length,
                              separatorBuilder: (_, __) => const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16),
                                child: MiuixHorizontalDivider(),
                              ),
                              itemBuilder: (_, i) {
                                final f = families[i];
                                final selected = f.baseId == selectedFamily.baseId;
                                final mc = MiuixTheme.of(ctx).colors;
                                return MiuixBasicComponent(
                                  insideMargin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  title: f.displayName,
                                  titleColor: _miuixTitleColor(ctx, selected),
                                  summary: f.variants.length > 1
                                      ? '支持强度: ${f.variants.map((v) => v.$1).join(" / ")}'
                                      : f.baseId,
                                  holdDownState: selected,
                                  endActions: selected
                                      ? [Icon(Icons.check_rounded, size: 18, color: mc.primary)]
                                      : null,
                                  onClick: () {
                                    HapticFeedback.selectionClick();
                                    setSheetState(() {
                                      final prevEffort = selectedFamily.variants[effortIndex].$1;
                                      selectedFamily = f;
                                      final matchIdx = f.variants.indexWhere((v) => v.$1 == prevEffort);
                                      effortIndex = matchIdx >= 0 ? matchIdx : (f.variants.length ~/ 2);
                                    });
                                  },
                                );
                              },
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: families.length,
                            itemBuilder: (_, i) {
                              final f = families[i];
                              final selected = f.baseId == selectedFamily.baseId;
                              return ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                selected: selected,
                                selectedTileColor: cs.secondaryContainer.withOpacity(0.6),
                                title: Text(
                                  f.displayName,
                                  style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.normal),
                                ),
                                subtitle: Text(
                                  f.variants.length > 1
                                      ? '支持强度: ${f.variants.map((v) => v.$1).join(" / ")}'
                                      : f.baseId,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: selected ? Icon(Icons.check_circle, color: cs.primary) : null,
                                onTap: () {
                                  setSheetState(() {
                                    final prevEffort = selectedFamily.variants[effortIndex].$1;
                                    selectedFamily = f;
                                    final matchIdx = f.variants.indexWhere((v) => v.$1 == prevEffort);
                                    effortIndex = matchIdx >= 0 ? matchIdx : (f.variants.length ~/ 2);
                                  });
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (pickedId != null && pickedId != _meta?.currentModel) {
      try {
        final updated = await _core.setModel(pickedId);
        _savedModel = pickedId;
        await _savePref('saved_model', pickedId);
        setState(() => _meta = updated);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切换模型失败: $e')));
        }
      }
    }
  }

  Future<void> _showModePicker() async {
    final modes = _meta?.modes ?? const [];
    if (modes.isEmpty) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: _isMiuix ? MiuixTheme.of(context).colors.background : null,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 10, left: 4),
                child: Text('执行模式（自动记住）', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              if (_isMiuix)
                MiuixCard(
                  cornerRadius: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < modes.length; i++) ...[
                        if (i > 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16),
                            child: MiuixHorizontalDivider(),
                          ),
                        MiuixBasicComponent(
                          insideMargin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          title: modes[i].name,
                          titleColor: _miuixTitleColor(ctx, modes[i].id == _meta?.currentMode),
                          summary: modes[i].description,
                          holdDownState: modes[i].id == _meta?.currentMode,
                          endActions: modes[i].id == _meta?.currentMode
                              ? [Icon(Icons.check_rounded, size: 18, color: MiuixTheme.of(ctx).colors.primary)]
                              : null,
                          onClick: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(ctx, modes[i].id);
                          },
                        ),
                      ],
                    ],
                  ),
                )
              else
                for (final m in modes)
                  ListTile(
                    title: Text(m.name),
                    subtitle: Text(m.description, style: const TextStyle(fontSize: 12)),
                    trailing: m.id == _meta?.currentMode
                        ? Icon(Icons.check_circle, color: Theme.of(ctx).colorScheme.primary)
                        : null,
                    onTap: () => Navigator.pop(ctx, m.id),
                  ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && picked != _meta?.currentMode) {
      try {
        final updated = await _core.setMode(picked);
        _savedMode = picked;
        await _savePref('saved_mode', picked);
        setState(() => _meta = updated);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('切换模式失败: $e')));
        }
      }
    }
  }

  Future<void> _pickAttachments() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: true,
      );
      if (result == null) return;
      for (final f in result.files) {
        final bytes = f.bytes;
        if (bytes == null) continue;
        final ext = (f.extension ?? '').toLowerCase();
        final isImg = const {'png', 'jpg', 'jpeg', 'webp', 'gif'}.contains(ext);
        final mime = switch (ext) {
          'png' => 'image/png',
          'jpg' || 'jpeg' => 'image/jpeg',
          'webp' => 'image/webp',
          'gif' => 'image/gif',
          'json' => 'application/json',
          'md' => 'text/markdown',
          _ => isImg ? 'image/png' : 'text/plain',
        };
        final payload = isImg
            ? base64Encode(bytes)
            : utf8.decode(bytes, allowMalformed: true);
        setState(() {
          _attachments.add(PendingAttachment(
            name: f.name,
            mimeType: mime,
            isImage: isImg,
            previewBytes: isImg ? bytes : null,
            dataPayload: payload,
          ));
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('选择附件失败: $e')));
      }
    }
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if ((text.isEmpty && _attachments.isEmpty) || _busy) return;
    if (!_status.sessionActive) {
      await _autoStartAndResume();
      if (!_status.sessionActive) return;
    }
    final sentAttachments = List<PendingAttachment>.from(_attachments);
    _inputCtrl.clear();
    setState(() {
      _attachments.clear();
      _messages.add(ChatMessage(
        isUser: true,
        text: text,
        attachmentNames: sentAttachments.where((a) => !a.isImage).map((a) => a.name).toList(),
        images: sentAttachments
            .where((a) => a.isImage && a.previewBytes != null)
            .map((a) => a.previewBytes!)
            .toList(),
      ));
      _messages.add(ChatMessage(isUser: false));
      _busy = true;
    });
    _scrollToBottom();
    try {
      await _core.sendPrompt(
        text,
        attachments: sentAttachments
            .map((a) => AttachmentPayload(
                  name: a.name,
                  mimeType: a.mimeType,
                  base64Data: a.dataPayload,
                  isImage: a.isImage,
                ))
            .toList(),
      );
    } catch (e) {
      setState(() => _busy = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('发送失败: $e')));
      }
    }
  }

  String _currentModelLabel() {
    final cur = _meta?.currentModel ?? '';
    if (cur.isEmpty) return _autoConnecting ? '连接中…' : '选择模型';
    for (final m in _meta?.models ?? const []) {
      if (m.id == cur) return m.name;
    }
    return cur;
  }

  String _currentSessionTitle() {
    final sid = _meta?.sessionId;
    if (sid != null) {
      for (final s in _sessions) {
        if (s.sessionId == sid && s.title.isNotEmpty) return s.title;
      }
    }
    return _status.sessionActive ? '新对话' : 'AGY Mobile';
  }

  /// Detect AGY `schedule` and `manage_task` calls to render live countdown timers.
  void _handleScheduleToolEvent(String id, String title, dynamic rawIn, dynamic rawOut) {
    final lowerTitle = title.toLowerCase();
    final inMap = rawIn is Map ? rawIn : null;

    // Handle manage_task kill
    if ((lowerTitle.contains('manage_task') || (inMap != null && inMap['Action'] == 'kill')) &&
        inMap != null &&
        inMap['Action']?.toString() == 'kill') {
      final tid = inMap['TaskId']?.toString();
      if (tid != null && tid.isNotEmpty) {
        _activeTimers.removeWhere((t) => t.taskId == tid || t.toolCallId == tid);
        if (_activeTimers.isEmpty) {
          _timerTicker?.cancel();
          _timerTicker = null;
        }
      }
      return;
    }

    final isSchedule = lowerTitle.contains('schedule') ||
        (inMap != null &&
            (inMap.containsKey('DurationSeconds') || inMap.containsKey('CronExpression')));
    if (!isSchedule) return;

    int? durSec;
    String? cronExpr;
    String promptText = title;
    if (inMap != null) {
      final d = inMap['DurationSeconds'];
      if (d is num) durSec = d.toInt();
      final c = inMap['CronExpression']?.toString();
      if (c != null && c.isNotEmpty) cronExpr = c;
      final p = inMap['Prompt']?.toString();
      if (p != null && p.isNotEmpty) promptText = p;
    }

    String? parsedTaskId;
    if (rawOut != null) {
      final outStr = rawOut.toString();
      final match = RegExp(r'task id:\s*([^\s\\n"]+)', caseSensitive: false).firstMatch(outStr);
      if (match != null) parsedTaskId = match.group(1);
    }

    final existingIdx = _activeTimers.indexWhere((t) => t.toolCallId == id);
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
      _activeTimers.add(
        ActiveScheduleTimer(
          toolCallId: id,
          taskId: parsedTaskId,
          prompt: promptText,
          durationSeconds: durSec,
          cronExpression: cronExpr,
          createdAt: now,
          fireAt: durSec != null ? now.add(Duration(seconds: durSec)) : null,
        ),
      );
      _ensureTimerTicker();
    }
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
          if (!t.isCron && t.fireAt != null && !now.isBefore(t.fireAt!)) {
            t.triggered = true;
          }
        }
      });
    });
  }

  String _formatCountdown(Duration d) {
    final totalSec = d.inSeconds.clamp(0, 86400 * 30);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _formatLocalTime(String iso) {
    if (iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        return '今天 $hh:$mm';
      }
      final yesterday = now.subtract(const Duration(days: 1));
      if (dt.year == yesterday.year && dt.month == yesterday.month && dt.day == yesterday.day) {
        return '昨天 $hh:$mm';
      }
      final mo = dt.month.toString().padLeft(2, '0');
      final da = dt.day.toString().padLeft(2, '0');
      return '$mo-$da $hh:$mm';
    } catch (_) {
      return iso.length >= 16 ? iso.substring(5, 16).replaceFirst('T', ' ') : iso;
    }
  }

  /// Build concise categorized summary for completed tool calls (e.g. "2 次读取 · 1 次修改 · 3 次命令")
  String _summarizeTools(List<ToolCallItem> doneTools) {
    int read = 0, edit = 0, exec = 0, search = 0, sched = 0, other = 0;
    for (final t in doneTools) {
      final k = (t.kind ?? '').toLowerCase();
      final title = t.title.toLowerCase();
      if (title.contains('schedule') || title.contains('timer') || title.contains('cron')) {
        sched++;
      } else if (k == 'read' || title.contains('read') || title.contains('view') || title.contains('list')) {
        read++;
      } else if (k == 'edit' || k == 'delete' || k == 'move' || title.contains('edit') || title.contains('write')) {
        edit++;
      } else if (k == 'execute' || title.contains('run') || title.contains('command') || title.contains('bash')) {
        exec++;
      } else if (k == 'search' || k == 'fetch' || title.contains('search') || title.contains('grep')) {
        search++;
      } else {
        other++;
      }
    }
    final parts = <String>[];
    if (read > 0) parts.add('$read 次读取');
    if (edit > 0) parts.add('$edit 次修改');
    if (exec > 0) parts.add('$exec 次命令');
    if (search > 0) parts.add('$search 次搜索');
    if (sched > 0) parts.add('$sched 次定时');
    if (other > 0) parts.add('$other 次工具');
    return parts.isEmpty ? '已完成 ${doneTools.length} 次调用' : '已完成 · ${parts.join(" · ")}';
  }

  String _formatResetTime(String iso) {
    if (iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final m = dt.month.toString().padLeft(2, '0');
      final d = dt.day.toString().padLeft(2, '0');
      final h = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      final diff = dt.difference(now);
      if (diff.inMinutes > 0 && diff.inHours < 48) {
        final hrs = diff.inHours;
        final mins = diff.inMinutes % 60;
        final rel = hrs > 0 ? '$hrs小时$mins分后' : '$mins分钟后';
        return '$m-$d $h:$min 重置 ($rel)';
      }
      return '$m-$d $h:$min 重置';
    } catch (_) {
      return iso;
    }
  }

  void _showQuotaSheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_activeTimers.isNotEmpty) ...[
          _buildActiveTimersCard(),
          const SizedBox(height: 10),
        ],
        _buildQuotaCard(),
              if (_ctxUsed != null && _ctxSize != null && _ctxSize! > 0) ...[
                const SizedBox(height: 10),
                _buildContextCard(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showToolDetailSheet(ToolCallItem t) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (_, controller) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(height: 4),
              Text(
                '类型: ${t.kind ?? "tool"} · 状态: ${t.status}',
                style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.onSurfaceVariant),
              ),
              const Divider(),
              Expanded(
                child: SingleChildScrollView(
                  controller: controller,
                  child: SelectableText(
                    t.detail ?? '(无输入/输出详情)',
                    style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timerTicker?.cancel();
    _sub?.cancel();
    _core.dispose();
    _inputCtrl.dispose();
    _cmdCtrl.dispose();
    _authCodeCtrl.dispose();
    _wsCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 800;
    final canShowRight = width >= 1000;
    final cs = Theme.of(context).colorScheme;

    final bodyContent = isWide
          ? Row(
              children: [
                SizedBox(
                  width: 256,
                  child: Material(
                    color: _isMiuix ? MiuixTheme.of(context).colors.background : cs.surfaceContainerLowest,
                    child: _buildSidebarContent(inDrawer: false),
                  ),
                ),
                VerticalDivider(width: 1, color: cs.outlineVariant.withOpacity(0.35)),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutCubic,
                    child: KeyedSubtree(
                      key: ValueKey('wide_tab_$_tab'),
                      child: _tab == 0
                          ? _buildChatTab(hideInlinePlan: canShowRight && _showRightPane)
                          : _buildEnvTab(),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  width: (canShowRight && _showRightPane) ? 297 : 0,
                  clipBehavior: Clip.hardEdge,
                  decoration: const BoxDecoration(),
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 297,
                    maxWidth: 297,
                    child: Row(
                      children: [
                        VerticalDivider(width: 1, color: cs.outlineVariant.withOpacity(0.35)),
                        SizedBox(
                          width: 296,
                          child: Material(
                            color: _isMiuix ? MiuixTheme.of(context).colors.background : cs.surfaceContainerLowest,
                            child: _buildRightAuxPane(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              child: KeyedSubtree(
                key: ValueKey('narrow_tab_$_tab'),
                child: _tab == 0 ? _buildChatTab(hideInlinePlan: false) : _buildEnvTab(),
              ),
            );

    if (_isMiuix) {
      final mc = MiuixTheme.of(context).colors;
      return Scaffold(
        backgroundColor: mc.background,
        drawer: isWide ? null : Drawer(backgroundColor: mc.background, child: _buildSidebarContent(inDrawer: true)),
        body: Column(
          children: [
            Builder(
              builder: (barCtx) => MiuixSmallTopAppBar(
                title: _tab == 0 ? _currentSessionTitle() : '环境与设置',
                subtitle: _meta?.tierName ?? '',
                navigationIcon: isWide
                    ? Padding(
                        padding: const EdgeInsets.only(left: 12, right: 6),
                        child: _PulseDot(
                          color: _status.sessionActive
                              ? Colors.green
                              : (_autoConnecting ? Colors.amber : Colors.orange),
                          pulse: _busy || _autoConnecting,
                        ),
                      )
                    : MiuixIconButton(
                        onPressed: () => Scaffold.of(barCtx).openDrawer(),
                        child: const Icon(Icons.menu_rounded, size: 20),
                      ),
                actions: [
                  if (!canShowRight)
                    MiuixIconButton(
                      onPressed: () {
                        _refreshQuota();
                        _showQuotaSheet();
                      },
                      child: const Icon(Icons.pie_chart_outline, size: 19),
                    ),
                  if (canShowRight)
                    MiuixIconButton(
                      onPressed: () => setState(() => _showRightPane = !_showRightPane),
                      child: Icon(
                        _showRightPane ? Icons.view_sidebar : Icons.view_sidebar_outlined,
                        size: 19,
                      ),
                    ),
                  MiuixIconButton(
                    onPressed: () {
                      if (_status.sessionActive && !_busy) {
                        _inputCtrl.text = '/compact';
                        _send();
                      }
                    },
                    child: const Icon(Icons.compress, size: 19),
                  ),
                  MiuixIconButton(
                    onPressed: () {
                      _refreshStatus();
                      _refreshSessions();
                      _refreshQuota();
                    },
                    child: const Icon(Icons.refresh, size: 19),
                  ),
                ],
              ),
            ),
            const MiuixHorizontalDivider(),
            Expanded(child: bodyContent),
          ],
        ),
        bottomNavigationBar: isWide
            ? null
            : MiuixNavigationBar(
                children: [
                  MiuixNavigationBarItem(
                    selected: _tab == 0,
                    onPressed: () => setState(() => _tab = 0),
                    icon: const Icon(Icons.chat_bubble_outline, size: 22),
                    label: '对话',
                  ),
                  MiuixNavigationBarItem(
                    selected: _tab == 1,
                    onPressed: () => setState(() => _tab = 1),
                    icon: const Icon(Icons.tune, size: 22),
                    label: '环境与设置',
                  ),
                ],
              ),
      );
    }

    return Scaffold(
      drawer: isWide ? null : Drawer(child: _buildSidebarContent(inDrawer: true)),
      appBar: AppBar(
        toolbarHeight: 46,
        titleSpacing: isWide ? 16 : 6,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.6, color: cs.outlineVariant.withOpacity(0.35)),
        ),
        title: Row(
          children: [
            _PulseDot(
              color: _status.sessionActive
                  ? Colors.green
                  : (_autoConnecting ? Colors.amber : Colors.orange),
              pulse: _busy || _autoConnecting,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 160),
                layoutBuilder: (currentChild, _) => currentChild ?? const SizedBox.shrink(),
                child: Align(
                  key: ValueKey('${_tab}_${_currentSessionTitle()}'),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _tab == 0 ? _currentSessionTitle() : '环境与设置',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_meta?.tierName.isNotEmpty == true)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withOpacity(0.65),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _meta!.tierName,
                style: TextStyle(
                  fontSize: 10.5,
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (!canShowRight)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.pie_chart_outline, size: 19),
              tooltip: '配额与上下文',
              onPressed: () {
                _refreshQuota();
                _showQuotaSheet();
              },
            ),
          if (canShowRight)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(_showRightPane ? Icons.view_sidebar : Icons.view_sidebar_outlined, size: 19),
              tooltip: _showRightPane ? '收起右侧信息栏' : '展开右侧信息栏',
              onPressed: () => setState(() => _showRightPane = !_showRightPane),
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.compress, size: 19),
            tooltip: '压缩上下文 (/compact)',
            onPressed: () {
              if (_status.sessionActive && !_busy) {
                _inputCtrl.text = '/compact';
                _send();
              }
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.refresh, size: 19),
            tooltip: '刷新状态与配额',
            onPressed: () {
              _refreshStatus();
              _refreshSessions();
              _refreshQuota();
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: bodyContent,
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              height: 62,
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: '对话'),
                NavigationDestination(icon: Icon(Icons.tune), label: '环境与设置'),
              ],
            ),
    );
  }

  Widget _buildSidebarContent({required bool inDrawer}) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(
              children: [
                if (_isMiuix)
                  const Expanded(
                    child: MiuixSmallTitle(
                      '对话列表',
                      insideMargin: EdgeInsets.zero,
                    ),
                  )
                else
                  const Expanded(
                    child: Text('对话列表', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                _uiIconButton(
                  icon: Icons.refresh,
                  size: 18,
                  tooltip: '刷新对话',
                  onPressed: _refreshSessions,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              width: double.infinity,
              child: _uiPrimaryButton(
                onPressed: () {
                  if (inDrawer) Navigator.pop(context);
                  setState(() => _tab = 0);
                  _createNewConversation();
                },
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, size: 18),
                    SizedBox(width: 6),
                    Text('新建对话', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _sessions.isEmpty
                ? Center(
                    child: Text(
                      _autoConnecting ? '正在自动连接…' : '暂无历史对话',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  )
                : _isMiuix
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: MiuixCard(
                          cornerRadius: 16,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < _sessions.length; i++) ...[
                                if (i > 0)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 14),
                                    child: MiuixHorizontalDivider(),
                                  ),
                                Builder(
                                  builder: (ctx) {
                                    final s = _sessions[i];
                                    final active = s.sessionId == _meta?.sessionId;
                                    final mc = MiuixTheme.of(ctx).colors;
                                    return MiuixBasicComponent(
                                      insideMargin: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      title: s.title,
                                      titleColor: _miuixTitleColor(ctx, active),
                                      summary: '${s.cwd} · ${_formatLocalTime(s.updatedAt)}',
                                      holdDownState: active,
                                      startAction: Icon(
                                        active ? Icons.chat_bubble : Icons.chat_bubble_outline,
                                        size: 15,
                                        color: active ? mc.primary : mc.onSurfaceVariantSummary,
                                      ),
                                      endActions: active && (_busy || _activeTimers.isNotEmpty)
                                          ? [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: ShapeDecoration(
                                                  color: mc.primary.withOpacity(0.14),
                                                  shape: const MiuixSquircleBorder(cornerRadius: 8),
                                                ),
                                                child: Text(
                                                  _busy ? '运行中' : '定时中',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: mc.primary,
                                                  ),
                                                ),
                                              ),
                                            ]
                                          : null,
                                      onClick: () {
                                        if (inDrawer) Navigator.pop(context);
                                        setState(() => _tab = 0);
                                        _switchToSession(s);
                                      },
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: _sessions.length,
                        itemBuilder: (ctx, i) {
                          final s = _sessions[i];
                          final active = s.sessionId == _meta?.sessionId;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: _SpringTap(
                              onTap: () {
                                if (inDrawer) Navigator.pop(context);
                                setState(() => _tab = 0);
                                _switchToSession(s);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                decoration: ShapeDecoration(
                                  color: active ? cs.secondaryContainer : Colors.transparent,
                                  shape: _panelShape(16),
                                ),
                                child: ListTile(
                                  dense: true,
                                  leading: Icon(
                                    active ? Icons.chat_bubble : Icons.chat_bubble_outline,
                                    size: 15,
                                  ),
                                  title: Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${s.cwd} · ${_formatLocalTime(s.updatedAt)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  trailing: active && (_busy || _activeTimers.isNotEmpty)
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: cs.primaryContainer,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            _busy ? '运行中' : '定时中',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: cs.onPrimaryContainer,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
          if (!inDrawer) ...[
            if (_isMiuix) const MiuixHorizontalDivider() else const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(10),
              child: _isMiuix
                  ? MiuixCard(
                      cornerRadius: 16,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MiuixBasicComponent(
                            insideMargin: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            title: '对话界面',
                            titleColor: _miuixTitleColor(context, _tab == 0),
                            holdDownState: _tab == 0,
                            startAction: Icon(
                              Icons.chat_bubble_outline,
                              size: 18,
                              color: _tab == 0 ? MiuixTheme.of(context).colors.primary : null,
                            ),
                            onClick: () => setState(() => _tab = 0),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: MiuixHorizontalDivider(),
                          ),
                          MiuixBasicComponent(
                            insideMargin: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            title: '环境与设置',
                            titleColor: _miuixTitleColor(context, _tab == 1),
                            holdDownState: _tab == 1,
                            startAction: Icon(
                              Icons.tune,
                              size: 18,
                              color: _tab == 1 ? MiuixTheme.of(context).colors.primary : null,
                            ),
                            onClick: () => setState(() => _tab = 1),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        _SpringTap(
                          onTap: () => setState(() => _tab = 0),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            decoration: ShapeDecoration(
                              color: _tab == 0 ? cs.primaryContainer.withOpacity(0.65) : Colors.transparent,
                              shape: _panelShape(16),
                            ),
                            child: const ListTile(
                              dense: true,
                              leading: Icon(Icons.chat_bubble_outline, size: 18),
                              title: Text('对话界面'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        _SpringTap(
                          onTap: () => setState(() => _tab = 1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            decoration: ShapeDecoration(
                              color: _tab == 1 ? cs.primaryContainer.withOpacity(0.65) : Colors.transparent,
                              shape: _panelShape(16),
                            ),
                            child: const ListTile(
                              dense: true,
                              leading: Icon(Icons.tune, size: 18),
                              title: Text('环境与设置'),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRightAuxPane() {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (_activeTimers.isNotEmpty) ...[
          _buildActiveTimersCard(),
          const SizedBox(height: 10),
        ],
        _buildQuotaCard(),
        const SizedBox(height: 10),
        if (_ctxUsed != null && _ctxSize != null && _ctxSize! > 0) ...[
          _buildContextCard(),
          const SizedBox(height: 10),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.checklist, size: 16),
                    SizedBox(width: 6),
                    Text('执行步骤', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: 8),
                if (_planSteps.isEmpty)
                  Text('当前无进行中的分步计划', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))
                else
                  for (final step in _planSteps)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _stepIcon(step.status),
                          const SizedBox(width: 8),
                          Expanded(
                            child: step.status == 'in_progress'
                                ? ShimmerText(
                                    text: step.content,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                    baseColor: cs.primary,
                                    highlightColor: cs.onPrimaryContainer,
                                  )
                                : Text(
                                    step.content,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      decoration: step.status == 'completed'
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActiveTimersCard() {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.timer_outlined, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '定时任务 (${_activeTimers.length})',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final t in _activeTimers) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.prompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: t.triggered ? cs.tertiaryContainer : cs.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      t.isCron
                          ? 'Cron: ${t.cronExpression}'
                          : (t.triggered ? '已触发' : _formatCountdown(t.remaining)),
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: t.triggered ? cs.onTertiaryContainer : cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              if (t.progress != null && !t.triggered) ...[
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: t.progress, minHeight: 4),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTimersInlineBar() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: ShapeDecoration(
        color: cs.secondaryContainer.withOpacity(0.55),
        shape: _panelShape(18),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 112),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
          for (var i = 0; i < _activeTimers.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  _activeTimers[i].isCron ? Icons.repeat_rounded : Icons.timer_outlined,
                  size: 16,
                  color: cs.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _activeTimers[i].triggered
                      ? ShimmerText(
                          text: '定时器已触发，等待唤醒: ${_activeTimers[i].prompt}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          baseColor: cs.primary,
                          highlightColor: cs.onSurface,
                        )
                      : Text(
                          _activeTimers[i].prompt,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                ),
                const SizedBox(width: 8),
                Text(
                  _activeTimers[i].isCron
                      ? _activeTimers[i].cronExpression!
                      : (_activeTimers[i].triggered
                          ? '00:00'
                          : _formatCountdown(_activeTimers[i].remaining)),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    setState(() {
                      _activeTimers.removeAt(i);
                      if (_activeTimers.isEmpty) {
                        _timerTicker?.cancel();
                        _timerTicker = null;
                      }
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close, size: 15, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            if (_activeTimers[i].progress != null && !_activeTimers[i].triggered) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _activeTimers[i].progress,
                  minHeight: 3,
                ),
              ),
            ],
          ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContextCard() {
    final cs = Theme.of(context).colorScheme;
    final ctxRatio = (_ctxUsed! / _ctxSize!).clamp(0.0, 1.0);
    return _uiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.memory, size: 16),
              SizedBox(width: 6),
              Text('上下文窗口', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 8),
          _uiProgressBar(value: ctxRatio, height: 7),
          const SizedBox(height: 6),
          Text(
            '${(_ctxUsed! / 1000).toStringAsFixed(1)}k / ${(_ctxSize! / 1000).toStringAsFixed(0)}k (${(ctxRatio * 100).toStringAsFixed(0)}%)',
            style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaCard() {
    final cs = Theme.of(context).colorScheme;
    return _uiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.pie_chart_outline, size: 16),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('配额与限额 (Quota)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              if (_loadingQuota)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              else
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _refreshQuota,
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.refresh, size: 16),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_quotas.isEmpty)
            Text(
              _loadingQuota ? '正在获取配额…' : '暂无配额数据（点击右上角刷新）',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            )
          else
            for (final q in _quotas)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${q.group} · ${q.limitName.replaceAll(' Limit Remaining', '')}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          q.remaining,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: q.percent == null
                                ? cs.onSurfaceVariant
                                : (q.percent! > 0.4
                                    ? Colors.green
                                    : (q.percent! > 0.15 ? Colors.orange : Colors.red)),
                          ),
                        ),
                      ],
                    ),
                    if (q.percent != null) ...[
                      const SizedBox(height: 4),
                      _uiProgressBar(
                        value: q.percent!,
                        height: 6,
                        color: q.percent! > 0.4
                            ? Colors.green
                            : (q.percent! > 0.15 ? Colors.orange : Colors.red),
                      ),
                    ],
                    if (q.resetAt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _formatResetTime(q.resetAt),
                          style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildChatTab({required bool hideInlinePlan}) {
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        if (_planSteps.isNotEmpty && !hideInlinePlan)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: ExpansionTile(
              initiallyExpanded: true,
              dense: true,
              shape: const Border(),
              leading: const Icon(Icons.checklist, size: 18),
              title: Text(
                '执行步骤 (${_planSteps.where((s) => s.status == 'completed').length}/${_planSteps.length})',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              children: [
                for (final step in _planSteps)
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    leading: _stepIcon(step.status),
                    title: step.status == 'in_progress'
                        ? ShimmerText(
                            text: step.content,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            baseColor: cs.primary,
                            highlightColor: cs.onPrimaryContainer,
                          )
                        : Text(
                            step.content,
                            style: TextStyle(
                              fontSize: 13,
                              decoration:
                                  step.status == 'completed' ? TextDecoration.lineThrough : null,
                            ),
                          ),
                  ),
              ],
            ),
          ),
        // Clean full-bleed chat canvas + floating scroll-to-bottom pill
        Expanded(
          child: Stack(
            children: [
              _messages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome, size: 36, color: cs.primary.withOpacity(0.7)),
                          const SizedBox(height: 10),
                          if (_autoConnecting)
                            ShimmerText(
                              text: '正在自动接回最近的会话…',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              baseColor: cs.primary,
                              highlightColor: cs.onSurface,
                            )
                          else
                            Text(
                              '原生中文输入 · Root chroot + agy acp\n直接输入消息或添加图片/附件开始对话',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => RepaintBoundary(
                        child: _AnimatedMessageEntry(
                          key: ValueKey('msg_${i}_${_messages[i].isUser}'),
                          child: _buildMessageItem(_messages[i], i == _messages.length - 1),
                        ),
                      ),
                    ),
              Positioned(
                right: 16,
                bottom: 12,
                child: AnimatedScale(
                  scale: _showScrollDown ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: AnimatedOpacity(
                    opacity: _showScrollDown ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    child: FloatingActionButton.small(
                      heroTag: 'scroll_bottom',
                      elevation: 2,
                      onPressed: _scrollToBottom,
                      tooltip: '回到底部',
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Inline active AGY timers bar
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _activeTimers.isNotEmpty ? _buildActiveTimersInlineBar() : const SizedBox.shrink(),
        ),
        // Inline permission approval bar
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _pendingPerm != null
              ? Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer.withOpacity(0.6),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('权限请求: ${_pendingPerm!.title}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final opt in _pendingPerm!.options)
                      FilledButton.tonal(
                        onPressed: () {
                          final perm = _pendingPerm!;
                          setState(() => _pendingPerm = null);
                          _core.respondPermission(perm.rpcId, opt.optionId);
                        },
                        child: Text(opt.name),
                      ),
                    OutlinedButton(
                      onPressed: () {
                        final perm = _pendingPerm!;
                        setState(() => _pendingPerm = null);
                        _core.respondPermission(perm.rpcId, null);
                      },
                      child: const Text('拒绝'),
                    ),
                  ],
                ),
              ],
            ),
          )
              : const SizedBox.shrink(),
        ),
        // Slash commands quick bar
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: _showSlashBar
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      for (final cmd in const [
                        '/compact',
                        '/plan',
                        '/grill-me',
                        '/goal',
                        '/boost',
                        '/schedule'
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(cmd, style: const TextStyle(fontSize: 12)),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              _inputCtrl.text = '$cmd ';
                              _inputCtrl.selection =
                                  TextSelection.collapsed(offset: _inputCtrl.text.length);
                              setState(() => _showSlashBar = false);
                            },
                          ),
                        ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
        // Expressive floating bottom composer with Attachment previews + Model/Mode pills
        SafeArea(
          top: false,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: ShapeDecoration(
              color: cs.surfaceContainerHigh,
              shape: _panelShape(
                28,
                side: BorderSide(
                  color: _busy ? cs.primary.withOpacity(0.55) : Colors.transparent,
                  width: 1.4,
                ),
              ),
              shadows: _busy
                  ? [
                      BoxShadow(
                        color: cs.primary.withOpacity(0.14),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: _attachments.isNotEmpty
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.only(bottom: 6),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (var i = 0; i < _attachments.length; i++)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: InputChip(
                                      avatar: _attachments[i].previewBytes != null
                                          ? ClipRRect(
                                              borderRadius: BorderRadius.circular(4),
                                              child: Image.memory(
                                                _attachments[i].previewBytes!,
                                                width: 22,
                                                height: 22,
                                                fit: BoxFit.cover,
                                              ),
                                            )
                                          : const Icon(Icons.insert_drive_file, size: 16),
                                      label: Text(
                                        _attachments[i].name,
                                        style: const TextStyle(fontSize: 11.5),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onDeleted: () => setState(() => _attachments.removeAt(i)),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.attach_file_rounded, size: 20),
                      tooltip: '添加图片或文件',
                      onPressed: _pickAttachments,
                    ),
                    IconButton(
                      icon: Icon(_showSlashBar ? Icons.close : Icons.bolt, size: 20),
                      tooltip: '斜杠命令',
                      onPressed: () => setState(() => _showSlashBar = !_showSlashBar),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        decoration: const InputDecoration(
                          hintText: '输入中文指令…',
                          filled: false,
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutBack,
                      switchOutCurve: Curves.easeIn,
                      transitionBuilder: (child, anim) => ScaleTransition(
                        scale: anim,
                        child: FadeTransition(opacity: anim, child: child),
                      ),
                      child: _busy
                          ? IconButton.filledTonal(
                              key: const ValueKey('stop_btn'),
                              onPressed: () => _core.cancelTurn(),
                              icon: const Icon(Icons.stop_rounded),
                              tooltip: '停止',
                            )
                          : IconButton.filled(
                              key: const ValueKey('send_btn'),
                              onPressed: _send,
                              icon: const Icon(Icons.arrow_upward_rounded),
                              tooltip: '发送',
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _SpringTap(
                              onTap: _showModelPicker,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: cs.secondaryContainer.withOpacity(0.75),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.auto_awesome, size: 13, color: cs.onSecondaryContainer),
                                    const SizedBox(width: 4),
                                    Text(
                                      _currentModelLabel(),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSecondaryContainer,
                                      ),
                                    ),
                                    Icon(Icons.arrow_drop_down, size: 15, color: cs.onSecondaryContainer),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (_meta != null)
                              _SpringTap(
                                onTap: _showModePicker,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.shield_outlined, size: 13, color: cs.onSurfaceVariant),
                                      const SizedBox(width: 4),
                                      Text(
                                        _meta!.currentMode,
                                        style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                                      ),
                                      Icon(Icons.arrow_drop_down, size: 15, color: cs.onSurfaceVariant),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (_meta != null)
                      Text(
                        _meta!.workspace,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepIcon(String status) {
    switch (status) {
      case 'completed':
        return const Icon(Icons.check_circle, size: 17, color: Colors.green);
      case 'in_progress':
        return const SizedBox(
          width: 15,
          height: 15,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      default:
        return const Icon(Icons.radio_button_unchecked, size: 17, color: Colors.grey);
    }
  }

  void _showImageLightbox(Uint8List bytes) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton.filledTonal(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// User messages use an expressive right-aligned pill; AI replies render cleanly without card background shading.
  Widget _buildMessageItem(ChatMessage m, bool isLast) {
    final cs = Theme.of(context).colorScheme;
    if (m.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(22),
              bottomLeft: Radius.circular(22),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m.images.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final img in m.images)
                        GestureDetector(
                          onTap: () => _showImageLightbox(img),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              img,
                              width: 110,
                              height: 110,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (m.attachmentNames.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final name in m.attachmentNames)
                        Chip(
                          avatar: const Icon(Icons.attach_file, size: 13),
                          label: Text(name, style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              if (m.text.isNotEmpty) SelectableText(m.text),
            ],
          ),
        ),
      );
    }

    // Borderless AI reply directly on canvas for maximum information density
    final activeTools = m.tools.where((t) => t.status != 'completed' && t.status != 'failed').toList();
    final doneTools = m.tools.where((t) => t.status == 'completed' || t.status == 'failed').toList();

    final mdStyle = MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
      code: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 12.5,
        backgroundColor: cs.surfaceContainerHighest.withOpacity(0.75),
        color: cs.onSurface,
      ),
      codeblockDecoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.35)),
      ),
      codeblockPadding: const EdgeInsets.all(12),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: cs.primary, width: 3)),
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final t in activeTools)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showToolDetailSheet(t),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withOpacity(0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: ShimmerText(
                        text: '正在执行: ${t.title}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        baseColor: cs.primary,
                        highlightColor: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (doneTools.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                dense: true,
                collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                collapsedBackgroundColor: cs.surfaceContainerLow,
                backgroundColor: cs.surfaceContainerLow,
                leading: Icon(Icons.check_circle_outline, size: 15, color: cs.primary),
                title: Text(
                  _summarizeTools(doneTools),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontWeight: FontWeight.w500),
                ),
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final t in doneTools)
                        ActionChip(
                          avatar: Icon(
                            t.status == 'failed' ? Icons.error_outline : Icons.check,
                            size: 13,
                            color: t.status == 'failed' ? Colors.red : Colors.green,
                          ),
                          label: Text(t.title, style: const TextStyle(fontSize: 11.5)),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showToolDetailSheet(t),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (m.thought.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              dense: true,
              shape: const Border(),
              title: (isLast && _busy && m.text.isEmpty)
                  ? ShimmerText(
                      text: '正在思考…',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      baseColor: cs.primary,
                      highlightColor: cs.onSurface,
                    )
                  : Text('思考过程', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              children: [
                SelectableText(
                  m.thought,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          if (m.text.isEmpty && isLast && _busy && activeTools.isEmpty && m.thought.isEmpty)
            ShimmerText(
              text: '正在响应…',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              baseColor: cs.primary,
              highlightColor: cs.onSurface,
            )
          else if (m.text.isNotEmpty)
            MarkdownBody(
              data: m.text,
              selectable: true,
              styleSheet: mdStyle,
            ),
        ],
      ),
    );
  }

  Widget _buildEnvTab() {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (_isMiuix) const MiuixSmallTitle('外观与设计语言', insideMargin: EdgeInsets.fromLTRB(8, 2, 8, 6)),
        _uiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('界面设计语言（双组件库独立切换）', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                _isMiuix
                    ? '当前: 纯 HyperOS Miuix 组件库 (MiuixTopAppBar / MiuixCard / MiuixTabRow / MiuixSwitch / MiuixSlider / MiuixButton)'
                    : '当前: 纯 Material 3 Expressive 组件库',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              if (_isMiuix)
                MiuixTabRow(
                  tabs: const ['Material 3 Expressive', 'HyperOS Miuix'],
                  selectedTabIndex: _isMiuix ? 1 : 0,
                  onTabSelected: (idx) {
                    HapticFeedback.selectionClick();
                    widget.onUiStyleChanged(idx == 1 ? UiStyle.miuix : UiStyle.m3e);
                  },
                )
              else
                SegmentedButton<UiStyle>(
                  segments: const [
                    ButtonSegment(
                      value: UiStyle.m3e,
                      label: Text('Material 3 Expressive'),
                      icon: Icon(Icons.auto_awesome, size: 16),
                    ),
                    ButtonSegment(
                      value: UiStyle.miuix,
                      label: Text('HyperOS Miuix'),
                      icon: Icon(Icons.phone_android_rounded, size: 16),
                    ),
                  ],
                  selected: {widget.uiStyle},
                  onSelectionChanged: (s) {
                    HapticFeedback.selectionClick();
                    widget.onUiStyleChanged(s.first);
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _uiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _isMiuix ? '显示主题 (HyperOS Miuix)' : '显示主题 (Material 3 Expressive)',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (_isMiuix)
                MiuixTabRow(
                  tabs: const ['跟随系统', '浅色', '深色'],
                  selectedTabIndex: switch (widget.themeMode) {
                    ThemeMode.system => 0,
                    ThemeMode.light => 1,
                    ThemeMode.dark => 2,
                  },
                  onTabSelected: (idx) {
                    HapticFeedback.selectionClick();
                    widget.onThemeChanged([ThemeMode.system, ThemeMode.light, ThemeMode.dark][idx]);
                  },
                )
              else
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(value: ThemeMode.system, label: Text('跟随系统'), icon: Icon(Icons.brightness_auto, size: 16)),
                    ButtonSegment(value: ThemeMode.light, label: Text('浅色'), icon: Icon(Icons.light_mode, size: 16)),
                    ButtonSegment(value: ThemeMode.dark, label: Text('深色'), icon: Icon(Icons.dark_mode, size: 16)),
                  ],
                  selected: {widget.themeMode},
                  onSelectionChanged: (s) => widget.onThemeChanged(s.first),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_isMiuix) const MiuixSmallTitle('运行环境', insideMargin: EdgeInsets.fromLTRB(8, 2, 8, 6)),
        _uiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('环境状态（Root 原生 chroot）', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              _statusRow('Rust Core (:18421)', _core.coreOnline),
              _statusRow('Android Root (su -M)', _status.rootAvailable, detail: _status.rootId),
              _statusRow('ARM64 Rootfs', _status.rootfsInstalled, detail: _status.rootfsPath),
              _statusRow('Chroot 挂载 (/dev & /sdcard)', _status.chrootMounted),
              _statusRow('agy CLI', _status.agyInstalled, detail: _status.agyVersion),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _uiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('一键初始化与 CLI 工具箱', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _uiPrimaryButton(
                    onPressed: () => _core.bootstrapRootfs(),
                    child: const Text('1. 部署 Ubuntu 24.04'),
                  ),
                  _uiSecondaryButton(
                    onPressed: () async {
                      await _core.mountChroot();
                      await _refreshStatus();
                    },
                    child: const Text('2. 挂载 Chroot'),
                  ),
                  _uiSecondaryButton(
                    onPressed: () => _core.execInChroot(
                      'apt-get update && apt-get install -y ca-certificates curl git',
                    ),
                    child: const Text('3. 装基础工具'),
                  ),
                  _uiSecondaryButton(
                    onPressed: () => _core.execInChroot(
                      'curl -fsSL https://antigravity.google/cli/install.sh | bash',
                    ),
                    child: const Text('4. 安装 agy CLI'),
                  ),
                  _uiPrimaryButton(
                    onPressed: () async {
                      setState(() => _loginUrl = null);
                      await _core.startGoogleLogin();
                    },
                    child: const Text('5. 登录 Google'),
                  ),
                ],
              ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('MCP 列表', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy mcp list'),
                    ),
                    ActionChip(
                      label: const Text('插件列表', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy plugins list'),
                    ),
                    ActionChip(
                      label: const Text('Agents', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy agents'),
                    ),
                    ActionChip(
                      label: const Text('历史对话占用', style: TextStyle(fontSize: 12)),
                      onPressed: () => _core.execInChroot('agy conversations list'),
                    ),
                  ],
                ),
                if (_loginUrl != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withOpacity(0.4),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: cs.primary.withOpacity(0.4)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text('Google OAuth 登录已就绪',
                                  style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                            FilledButton.tonal(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _loginUrl!));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('已复制登录链接，请粘贴到浏览器打开')),
                                );
                              },
                              child: const Text('复制链接'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _authCodeCtrl,
                                decoration: const InputDecoration(
                                  hintText: '粘贴浏览器里的授权码或完整回调链接',
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () async {
                                final code = _authCodeCtrl.text.trim();
                                if (code.isEmpty) return;
                                await _core.submitGoogleAuthCode(code);
                                _authCodeCtrl.clear();
                                setState(() => _loginUrl = null);
                              },
                              child: const Text('提交'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (_isMiuix)
                  MiuixTextField(
                    controller: _wsCtrl,
                    label: '默认工作目录 (chroot 内路径)',
                    onChanged: (v) => _savePref('workspace', v.trim()),
                  )
                else
                  TextField(
                    controller: _wsCtrl,
                    onChanged: (v) => _savePref('workspace', v.trim()),
                    decoration: const InputDecoration(
                      labelText: '默认工作目录 (chroot 内路径)',
                      isDense: true,
                    ),
                  ),
                const SizedBox(height: 6),
                if (_isMiuix)
                  MiuixSwitchPreference(
                    insideMargin: const EdgeInsets.symmetric(vertical: 10),
                    title: '自动批准工具权限',
                    summary: '--dangerously-skip-permissions',
                    value: _skipPermissions,
                    onChanged: (v) {
                      setState(() => _skipPermissions = v);
                      _savePref('skip_permissions', v);
                    },
                  )
                else
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('自动批准工具权限 (--dangerously-skip-permissions)'),
                    value: _skipPermissions,
                    onChanged: (v) {
                      setState(() => _skipPermissions = v);
                      _savePref('skip_permissions', v);
                    },
                  ),
              ],
            ),
        ),
        const SizedBox(height: 10),
        _uiCard(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('在 Chroot 内执行命令', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _isMiuix
                          ? MiuixTextField(
                              controller: _cmdCtrl,
                              label: '例如: agy --version 或 adb devices',
                            )
                          : TextField(
                              controller: _cmdCtrl,
                              decoration: const InputDecoration(
                                hintText: '例如: agy --version 或 adb devices',
                                isDense: true,
                              ),
                            ),
                    ),
                    const SizedBox(width: 8),
                    _uiPrimaryButton(
                      onPressed: () {
                        final c = _cmdCtrl.text.trim();
                        if (c.isNotEmpty) _core.execInChroot(c);
                      },
                      child: const Text('运行'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 220,
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _logs.isEmpty ? '(日志输出将显示在这里)' : _logs.join('\n'),
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
        ),
      ],
    );
  }

  Widget _statusRow(String label, bool ok, {String detail = ''}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle : Icons.cancel,
              size: 16, color: ok ? Colors.green : Colors.red),
          const SizedBox(width: 8),
          Text(label),
          if (detail.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                detail,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
