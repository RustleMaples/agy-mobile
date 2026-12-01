import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core_client.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AgyMobileApp());
}

enum AppFont { googleSansFlex, system }

/// Helper to build Google Sans Flex variable-font styles using its `wght`, `ROND`, and `wdth` axes.
/// Always sets matching `fontWeight` so CJK fallback fonts (e.g. MiSans) render accurate boldness too.
TextStyle flexStyle({
  required bool useFlex,
  double? fontSize,
  double wght = 420,
  double rond = 40,
  double wdth = 100,
  Color? color,
  double? height,
  TextDecoration? decoration,
}) {
  final fw = wght >= 680
      ? FontWeight.w700
      : (wght >= 580 ? FontWeight.w600 : (wght >= 480 ? FontWeight.w500 : FontWeight.w400));
  if (!useFlex) {
    return TextStyle(
      fontSize: fontSize,
      fontWeight: fw,
      color: color,
      height: height,
      decoration: decoration,
    );
  }
  return TextStyle(
    fontFamily: 'GoogleSansFlex',
    fontSize: fontSize,
    fontWeight: fw,
    color: color,
    height: height,
    decoration: decoration,
    fontVariations: [
      FontVariation('wght', wght.clamp(100, 1000)),
      FontVariation('ROND', rond.clamp(0, 100)),
      FontVariation('wdth', wdth.clamp(25, 151)),
    ],
  );
}

class AgyMobileApp extends StatefulWidget {
  const AgyMobileApp({super.key});

  @override
  State<AgyMobileApp> createState() => _AgyMobileAppState();
}

class _AgyMobileAppState extends State<AgyMobileApp> {
  ThemeMode _themeMode = ThemeMode.system;
  AppFont _appFont = AppFont.googleSansFlex;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('theme_mode');
    final savedFont = prefs.getString('app_font');
    if (!mounted) return;
    setState(() {
      if (saved != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (m) => m.name == saved,
          orElse: () => ThemeMode.system,
        );
      }
      if (savedFont != null) {
        _appFont = AppFont.values.firstWhere(
          (f) => f.name == savedFont,
          orElse: () => AppFont.googleSansFlex,
        );
      }
    });
  }

  Future<void> _setTheme(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.name);
  }

  Future<void> _setAppFont(AppFont font) async {
    setState(() => _appFont = font);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_font', font.name);
  }

  ThemeData _buildExpressiveTheme(Brightness brightness) {
    final useFlex = _appFont == AppFont.googleSansFlex;
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF4285F4),
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.expressive,
    );
    final baseText = brightness == Brightness.dark
        ? Typography.material2021().white
        : Typography.material2021().black;
    final textTheme = useFlex
        ? baseText.apply(fontFamily: 'GoogleSansFlex').copyWith(
            displaySmall: flexStyle(useFlex: true, fontSize: 32, wght: 620, rond: 100, wdth: 104, color: scheme.onSurface),
            headlineSmall: flexStyle(useFlex: true, fontSize: 22, wght: 640, rond: 90, color: scheme.onSurface),
            titleMedium: flexStyle(useFlex: true, fontSize: 16, wght: 620, rond: 80, color: scheme.onSurface),
            titleSmall: flexStyle(useFlex: true, fontSize: 14, wght: 600, rond: 70, color: scheme.onSurface),
            bodyLarge: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 15,
              height: 1.5,
              color: scheme.onSurface,
              fontVariations: const [FontVariation('ROND', 25)],
            ),
            bodyMedium: TextStyle(
              fontFamily: 'GoogleSansFlex',
              fontSize: 14,
              height: 1.48,
              color: scheme.onSurface,
              fontVariations: const [FontVariation('ROND', 25)],
            ),
            labelLarge: flexStyle(useFlex: true, fontSize: 13.5, wght: 580, rond: 85, color: scheme.onSurface),
          )
        : baseText;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: useFlex ? 'GoogleSansFlex' : null,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        toolbarHeight: 48,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AGY Mobile',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildExpressiveTheme(Brightness.light),
      darkTheme: _buildExpressiveTheme(Brightness.dark),
      home: HomeShell(
        themeMode: _themeMode,
        onThemeChanged: _setTheme,
        appFont: _appFont,
        onAppFontChanged: _setAppFont,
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

/// Authentic Material 3 Expressive press-to-morph container:
/// Morphs corner radius (pill -> rounded square) + spring scale + Google Sans Flex weight/roundness on press!
class _M3EMorphSurface extends StatefulWidget {
  final Widget Function(BuildContext context, double pressT) builder;
  final VoidCallback? onTap;
  final Color color;
  final double restRadius;
  final double pressedRadius;
  final EdgeInsetsGeometry padding;
  final BorderSide side;

  const _M3EMorphSurface({
    required this.builder,
    required this.color,
    this.onTap,
    this.restRadius = 24,
    this.pressedRadius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.side = BorderSide.none,
  });

  @override
  State<_M3EMorphSurface> createState() => _M3EMorphSurfaceState();
}

class _M3EMorphSurfaceState extends State<_M3EMorphSurface> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _t = 0.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController.unbounded(vsync: this)
      ..addListener(() => setState(() => _t = _ctrl.value));
    _ctrl.value = 0.0;
  }

  void _springTo(double target) {
    final sim = SpringSimulation(
      const SpringDescription(mass: 1.0, stiffness: 420, damping: 22),
      _t,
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
    final clamped = _t.clamp(0.0, 1.0);
    final radius = widget.restRadius + (widget.pressedRadius - widget.restRadius) * clamped;
    final scale = 1.0 - 0.04 * _t;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _springTo(1.0),
      onTapUp: widget.onTap == null ? null : (_) => _springTo(0.0),
      onTapCancel: widget.onTap == null ? null : () => _springTo(0.0),
      onTap: widget.onTap == null
          ? null
          : () {
              _springTo(0.0);
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            },
      child: Transform.scale(
        scale: scale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: widget.padding,
          decoration: ShapeDecoration(
            color: widget.color,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius.clamp(6, 40)),
              side: widget.side,
            ),
          ),
          child: widget.builder(context, clamped),
        ),
      ),
    );
  }
}

/// Smooth M3E expandable card replacing jerky default ExpansionTile (unified AnimatedSize + rotating chevron).
class _M3EExpandable extends StatefulWidget {
  final Widget leading;
  final Widget title;
  final Widget body;
  final bool initiallyExpanded;
  final Color? backgroundColor;
  final double borderRadius;
  final EdgeInsetsGeometry headerPadding;
  final EdgeInsetsGeometry bodyPadding;

  const _M3EExpandable({
    required this.leading,
    required this.title,
    required this.body,
    this.initiallyExpanded = false,
    this.backgroundColor,
    this.borderRadius = 18,
    this.headerPadding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.bodyPadding = const EdgeInsets.fromLTRB(12, 0, 12, 10),
  });

  @override
  State<_M3EExpandable> createState() => _M3EExpandableState();
}

class _M3EExpandableState extends State<_M3EExpandable> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: widget.backgroundColor ?? cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(_expanded ? widget.borderRadius : widget.borderRadius + 4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _expanded = !_expanded);
            },
            child: Padding(
              padding: widget.headerPadding,
              child: Row(
                children: [
                  widget.leading,
                  const SizedBox(width: 8),
                  Expanded(child: widget.title),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    child: Icon(Icons.expand_more_rounded, size: 18, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Padding(
                    padding: widget.bodyPadding,
                    child: widget.body,
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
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
  final bool isBinary;
  final Uint8List? previewBytes;
  final String dataPayload; // base64 for images/binary, utf8 text for text/code files

  const PendingAttachment({
    required this.name,
    required this.mimeType,
    required this.isImage,
    this.isBinary = false,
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
  dynamic rawInput;
  dynamic rawOutput;
  String? _cachedDetail;

  ToolCallItem({
    required this.id,
    required this.title,
    required this.status,
    this.kind,
    this.rawInput,
    this.rawOutput,
  });

  void updatePayload(dynamic input, dynamic output) {
    if (input != null) {
      rawInput = input;
      _cachedDetail = null;
    }
    if (output != null) {
      rawOutput = output;
      _cachedDetail = null;
    }
  }

  String? get detail {
    if (_cachedDetail != null) return _cachedDetail;
    if (rawInput == null && rawOutput == null) return null;
    final buf = StringBuffer();
    if (rawInput != null) {
      buf.writeln('Input:\n${const JsonEncoder.withIndent('  ').convert(rawInput)}');
    }
    if (rawOutput != null) {
      buf.writeln('Output:\n${const JsonEncoder.withIndent('  ').convert(rawOutput)}');
    }
    final res = buf.toString().trim();
    _cachedDetail = res.isEmpty ? null : res;
    return _cachedDetail;
  }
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
  final AppFont appFont;
  final ValueChanged<AppFont> onAppFontChanged;

  const HomeShell({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    required this.appFont,
    required this.onAppFontChanged,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  bool get _useFlex => widget.appFont == AppFont.googleSansFlex;

  TextStyle _flex({
    double? fontSize,
    double wght = 420,
    double rond = 40,
    double wdth = 100,
    Color? color,
    double? height,
    TextDecoration? decoration,
  }) =>
      flexStyle(
        useFlex: _useFlex,
        fontSize: fontSize,
        wght: wght,
        rond: rond,
        wdth: wdth,
        color: color,
        height: height,
        decoration: decoration,
      );

  Widget _uiCard({
    required Widget child,
    EdgeInsetsGeometry padding = const EdgeInsets.all(14),
    VoidCallback? onTap,
  }) {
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
  }) =>
      FilledButton(onPressed: onPressed, child: child);

  Widget _uiSecondaryButton({
    required Widget child,
    required VoidCallback? onPressed,
  }) =>
      OutlinedButton(onPressed: onPressed, child: child);

  Widget _uiIconButton({
    required IconData icon,
    required VoidCallback? onPressed,
    String? tooltip,
    double size = 19,
    Color? iconColor,
  }) =>
      IconButton(
        visualDensity: VisualDensity.compact,
        icon: Icon(icon, size: size, color: iconColor),
        tooltip: tooltip,
        onPressed: onPressed,
      );

  Widget _uiProgressBar({
    required double value,
    Color? color,
    double height = 6,
  }) {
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
  Timer? _uiFlushTimer;
  bool _pendingScroll = false;
  bool _pendingJump = false;
  bool _scrollCallbackQueued = false;
  bool _isReplayingHistory = false;
  PendingPermission? _pendingPerm;
  StreamSubscription<Map<String, dynamic>>? _sub;

  void _scheduleUiFlush({bool scroll = false, bool jump = false}) {
    if (scroll) _pendingScroll = true;
    if (jump) _pendingJump = true;
    if (_isReplayingHistory) return;
    if (_uiFlushTimer?.isActive == true) return;
    _uiFlushTimer = Timer(const Duration(milliseconds: 60), () {
      _uiFlushTimer = null;
      _flushUiNow();
    });
  }

  void _flushUiNow({bool? scroll, bool? jump}) {
    _uiFlushTimer?.cancel();
    _uiFlushTimer = null;
    if (_messages.length > 60) {
      _messages.removeRange(0, _messages.length - 60);
    }
    final doScroll = scroll ?? _pendingScroll;
    final doJump = jump ?? _pendingJump;
    _pendingScroll = false;
    _pendingJump = false;
    if (!mounted) return;
    setState(() {});
    if (doScroll) {
      _scrollToBottom(jump: doJump);
    }
  }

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
          _flushUiNow(scroll: true, jump: true);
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
            _flushUiNow(scroll: true, jump: true);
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
      _flushUiNow(scroll: true, jump: true);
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
        if (_messages.isEmpty || !_messages.last.isUser) {
          _messages.add(ChatMessage(isUser: true));
        }
        _messages.last.text += (evt['text'] ?? '').toString();
        _scheduleUiFlush(scroll: !_isReplayingHistory);
        break;
      case 'user_image_chunk':
        final b64 = (evt['data'] ?? '').toString();
        if (b64.isNotEmpty) {
          try {
            final bytes = base64Decode(b64);
            if (_messages.isEmpty || !_messages.last.isUser) {
              _messages.add(ChatMessage(isUser: true));
            }
            _messages.last.images.add(bytes);
            _scheduleUiFlush(scroll: !_isReplayingHistory);
          } catch (_) {}
        }
        break;
      case 'plan_update':
        final steps = (evt['steps'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PlanStep.fromJson)
            .toList();
        _planSteps = steps;
        _scheduleUiFlush();
        break;
      case 'usage_update':
        if (evt['used'] is num) _ctxUsed = (evt['used'] as num).toInt();
        if (evt['size'] is num) _ctxSize = (evt['size'] as num).toInt();
        _scheduleUiFlush();
        break;
      case 'agent_text_chunk':
        if (_messages.isEmpty || _messages.last.isUser) {
          _messages.add(ChatMessage(isUser: false));
        }
        _messages.last.text += (evt['text'] ?? '').toString();
        if (!_isReplayingHistory) {
          _activeTimers.removeWhere(
            (t) => !t.isCron && t.fireAt != null && DateTime.now().isAfter(t.fireAt!.subtract(const Duration(seconds: 2))),
          );
          if (_activeTimers.isEmpty) {
            _timerTicker?.cancel();
            _timerTicker = null;
          }
        }
        _scheduleUiFlush(scroll: !_isReplayingHistory);
        break;
      case 'agent_thought_chunk':
        if (_messages.isEmpty || _messages.last.isUser) {
          _messages.add(ChatMessage(isUser: false));
        }
        _messages.last.thought += (evt['text'] ?? '').toString();
        _scheduleUiFlush();
        break;
      case 'tool_call':
        if (_messages.isEmpty || _messages.last.isUser) {
          _messages.add(ChatMessage(isUser: false));
        }
        final id = (evt['id'] ?? '').toString();
        final title = (evt['title'] ?? 'Tool').toString();
        final status = (evt['status'] ?? 'in_progress').toString();
        final kind = evt['kind']?.toString();
        final rawIn = evt['raw_input'];
        final rawOut = evt['raw_output'];
        final idx = _messages.last.tools.indexWhere((t) => t.id == id);
        if (idx >= 0) {
          _messages.last.tools[idx].title = title;
          _messages.last.tools[idx].status = status;
          if (kind != null) _messages.last.tools[idx].kind = kind;
          _messages.last.tools[idx].updatePayload(rawIn, rawOut);
        } else {
          _messages.last.tools.add(
            ToolCallItem(
              id: id,
              title: title,
              status: status,
              kind: kind,
              rawInput: rawIn,
              rawOutput: rawOut,
            ),
          );
        }
        if (_busy && !_isReplayingHistory) {
          _handleScheduleToolEvent(id, title, rawIn, rawOut);
        }
        _scheduleUiFlush(scroll: !_isReplayingHistory);
        break;
      case 'permission_request':
        final opts = (evt['options'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PermissionOption.fromJson)
            .toList();
        _pendingPerm = PendingPermission(
          rpcId: evt['rpc_id'],
          title: (evt['title'] ?? 'Permission requested').toString(),
          options: opts,
        );
        _flushUiNow(scroll: true);
        break;
      case 'turn_complete':
        _busy = false;
        _flushUiNow(scroll: true);
        _refreshQuota();
        break;
      case 'error':
        final msg = (evt['message'] ?? 'Unknown error').toString();
        _appendLog('[ERROR] $msg');
        _busy = false;
        _flushUiNow();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        }
        break;
    }
  }

  void _scrollToBottom({bool jump = false}) {
    if (_scrollCallbackQueued) return;
    _scrollCallbackQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollCallbackQueued = false;
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (jump) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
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
                      Expanded(
                        child: Text(
                          '模型与思考强度',
                          style: _flex(fontSize: 17, wght: 660, rond: 90),
                        ),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, variants[effortIndex].$2),
                        child: const Text('应用'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (variants.length > 1)
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.psychology_alt_outlined, size: 17),
                              const SizedBox(width: 6),
                              Text('思考强度', style: _flex(fontSize: 13.5, wght: 600, rond: 75)),
                              const Spacer(),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 160),
                                layoutBuilder: (cur, _) => cur ?? const SizedBox.shrink(),
                                child: Text(
                                  currentEffortLabel,
                                  key: ValueKey(currentEffortLabel),
                                  style: _flex(
                                    fontSize: 13,
                                    wght: 680,
                                    rond: 100,
                                    color: cs.primary,
                                  ),
                                ),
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
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: families.length,
                      itemBuilder: (_, i) {
                        final f = families[i];
                        final selected = f.baseId == selectedFamily.baseId;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: _M3EMorphSurface(
                            color: selected ? cs.secondaryContainer.withOpacity(0.85) : Colors.transparent,
                            restRadius: selected ? 18 : 22,
                            pressedRadius: 12,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            onTap: () {
                              setSheetState(() {
                                final prevEffort = selectedFamily.variants[effortIndex].$1;
                                selectedFamily = f;
                                final matchIdx = f.variants.indexWhere((v) => v.$1 == prevEffort);
                                effortIndex = matchIdx >= 0 ? matchIdx : (f.variants.length ~/ 2);
                              });
                            },
                            builder: (_, pressT) => Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        f.displayName,
                                        style: _flex(
                                          fontSize: 14,
                                          wght: selected ? 660 : (460 + 160 * pressT),
                                          rond: selected ? 90 : (40 + 50 * pressT),
                                          color: selected ? cs.onSecondaryContainer : cs.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        f.variants.length > 1
                                            ? '支持强度: ${f.variants.map((v) => v.$1).join(" / ")}'
                                            : f.baseId,
                                        style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected) Icon(Icons.check_circle_rounded, color: cs.primary, size: 20),
                              ],
                            ),
                          ),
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
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 10, left: 4),
                  child: Text('执行模式（自动记住）', style: _flex(fontSize: 17, wght: 660, rond: 90)),
                ),
                for (final m in modes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: _M3EMorphSurface(
                      color: m.id == _meta?.currentMode
                          ? cs.secondaryContainer.withOpacity(0.85)
                          : Colors.transparent,
                      restRadius: m.id == _meta?.currentMode ? 18 : 22,
                      pressedRadius: 12,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      onTap: () => Navigator.pop(ctx, m.id),
                      builder: (_, pressT) => Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  m.name,
                                  style: _flex(
                                    fontSize: 14,
                                    wght: m.id == _meta?.currentMode ? 660 : (480 + 140 * pressT),
                                    rond: m.id == _meta?.currentMode ? 90 : (45 + 45 * pressT),
                                  ),
                                ),
                                if (m.description.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    m.description,
                                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (m.id == _meta?.currentMode)
                            Icon(Icons.check_circle_rounded, color: cs.primary, size: 20),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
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
        const textExts = {
          'txt', 'md', 'json', 'yaml', 'yml', 'toml', 'xml', 'html', 'css', 'js', 'ts',
          'dart', 'rs', 'py', 'sh', 'bash', 'zsh', 'c', 'cpp', 'h', 'hpp', 'kt', 'java',
          'go', 'sql', 'csv', 'log', 'conf', 'ini', 'env', 'gradle', 'kts', 'properties',
        };
        final isBinary = !isImg && !textExts.contains(ext);
        final mime = switch (ext) {
          'png' => 'image/png',
          'jpg' || 'jpeg' => 'image/jpeg',
          'webp' => 'image/webp',
          'gif' => 'image/gif',
          'mp4' => 'video/mp4',
          'mov' => 'video/quicktime',
          'mkv' => 'video/x-matroska',
          'pdf' => 'application/pdf',
          'zip' => 'application/zip',
          'json' => 'application/json',
          'md' => 'text/markdown',
          _ => isImg ? 'image/png' : (isBinary ? 'application/octet-stream' : 'text/plain'),
        };
        final payload = (isImg || isBinary)
            ? base64Encode(bytes)
            : utf8.decode(bytes, allowMalformed: true);
        setState(() {
          _attachments.add(PendingAttachment(
            name: f.name,
            mimeType: mime,
            isImage: isImg,
            isBinary: isBinary,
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
                  isBinary: a.isBinary,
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

  (IconData, String, Color) _toolCategoryMeta(ToolCallItem t, ColorScheme cs) {
    final k = (t.kind ?? '').toLowerCase();
    final title = t.title.toLowerCase();
    if (title.contains('schedule') || title.contains('timer') || title.contains('cron')) {
      return (Icons.timer_outlined, '定时', cs.tertiary);
    }
    if (k == 'read' || title.contains('read') || title.contains('view') || title.contains('list')) {
      return (Icons.description_outlined, '读取', cs.primary);
    }
    if (k == 'edit' || k == 'delete' || k == 'move' || title.contains('edit') || title.contains('write')) {
      return (Icons.edit_note_rounded, '修改', Colors.orange);
    }
    if (k == 'execute' || title.contains('run') || title.contains('command') || title.contains('bash')) {
      return (Icons.terminal_rounded, '命令', cs.secondary);
    }
    if (k == 'search' || k == 'fetch' || title.contains('search') || title.contains('grep')) {
      return (Icons.search_rounded, '搜索', cs.primary);
    }
    return (Icons.build_outlined, '工具', cs.onSurfaceVariant);
  }

  /// Extract a concise 1-line JetBrainsMono preview from tool detail (e.g. Path, CommandLine, query).
  String? _toolPreviewLine(ToolCallItem t) {
    final d = t.detail;
    if (d == null || d.isEmpty) return null;
    final keyMatch = RegExp(
      r'"(?:Path|CommandLine|query|Prompt|url|Target)"\s*:\s*"([^"\n]{1,120})"',
      caseSensitive: false,
    ).firstMatch(d);
    if (keyMatch != null) {
      return keyMatch.group(1)!.replaceAll(r'\"', '"').replaceAll(r'\n', ' ').trim();
    }
    for (final raw in d.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line == 'Input:' || line == 'Output:' || line == '{' || line == '}') continue;
      return line.length > 96 ? '${line.substring(0, 96)}…' : line;
    }
    return null;
  }

  void _showToolDetailSheet(ToolCallItem t) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        final (icon, tag, accent) = _toolCategoryMeta(t, cs);
        final failed = t.status == 'failed';
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.92,
          builder: (_, controller) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 14, color: accent),
                          const SizedBox(width: 4),
                          Text(tag, style: _flex(fontSize: 11.5, wght: 640, rond: 85, color: accent)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (failed ? Colors.red : Colors.green).withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        failed ? '失败' : (t.status == 'completed' ? '已完成' : t.status),
                        style: _flex(
                          fontSize: 11,
                          wght: 620,
                          rond: 85,
                          color: failed ? Colors.red : Colors.green,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (t.detail != null && t.detail!.isNotEmpty)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        tooltip: '复制详情',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: t.detail!));
                          HapticFeedback.selectionClick();
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('已复制工具调用详情')),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(t.title, style: _flex(fontSize: 15.5, wght: 660, rond: 80)),
                const SizedBox(height: 10),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: SingleChildScrollView(
                      controller: controller,
                      child: SelectableText(
                        t.detail ?? '(历史会话回放未包含此次调用的输入/输出原文)',
                        style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11.5, height: 1.45),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _uiFlushTimer?.cancel();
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
                  width: 260,
                  child: Material(
                    color: cs.surfaceContainerLowest,
                    child: _buildSidebarContent(inDrawer: false),
                  ),
                ),
                VerticalDivider(width: 1, color: cs.outlineVariant.withOpacity(0.32)),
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
                  duration: const Duration(milliseconds: 280),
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
                        VerticalDivider(width: 1, color: cs.outlineVariant.withOpacity(0.32)),
                        SizedBox(
                          width: 296,
                          child: Material(
                            color: cs.surfaceContainerLowest,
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

    return Scaffold(
      drawer: isWide ? null : Drawer(child: _buildSidebarContent(inDrawer: true)),
      appBar: AppBar(
        toolbarHeight: 48,
        titleSpacing: isWide ? 16 : 6,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.6, color: cs.outlineVariant.withOpacity(0.32)),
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
                duration: const Duration(milliseconds: 180),
                layoutBuilder: (currentChild, _) => currentChild ?? const SizedBox.shrink(),
                child: Align(
                  key: ValueKey('${_tab}_${_currentSessionTitle()}'),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _tab == 0 ? _currentSessionTitle() : '环境与设置',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _flex(fontSize: 15, wght: 640, rond: 85),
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
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withOpacity(0.75),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _meta!.tierName,
                style: _flex(
                  fontSize: 10.5,
                  wght: 640,
                  rond: 95,
                  color: cs.onPrimaryContainer,
                ),
              ),
            ),
          if (!canShowRight)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.pie_chart_outline, size: 19),
              tooltip: '配额与上下文',
              onPressed: () {
                HapticFeedback.selectionClick();
                _refreshQuota();
                _showQuotaSheet();
              },
            ),
          if (canShowRight)
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(_showRightPane ? Icons.view_sidebar : Icons.view_sidebar_outlined, size: 19),
              tooltip: _showRightPane ? '收起右侧信息栏' : '展开右侧信息栏',
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _showRightPane = !_showRightPane);
              },
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.compress, size: 19),
            tooltip: '压缩上下文 (/compact)',
            onPressed: () {
              if (_status.sessionActive && !_busy) {
                HapticFeedback.selectionClick();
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
              HapticFeedback.selectionClick();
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
              height: 64,
              selectedIndex: _tab,
              onDestinationSelected: (i) {
                HapticFeedback.selectionClick();
                setState(() => _tab = i);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.chat_bubble_outline),
                  selectedIcon: Icon(Icons.chat_bubble),
                  label: '对话',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune),
                  label: '环境与设置',
                ),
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
                Expanded(
                  child: Text('对话列表', style: _flex(fontSize: 15, wght: 660, rond: 85)),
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
            child: _M3EMorphSurface(
              color: cs.primary,
              restRadius: 24,
              pressedRadius: 14,
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 16),
              onTap: () {
                if (inDrawer) Navigator.pop(context);
                setState(() => _tab = 0);
                _createNewConversation();
              },
              builder: (_, pressT) => Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_rounded, size: 19, color: cs.onPrimary),
                  const SizedBox(width: 6),
                  Text(
                    '新建对话',
                    style: _flex(
                      fontSize: 14,
                      wght: 600 + 100 * pressT,
                      rond: 85 + 15 * pressT,
                      color: cs.onPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _sessions.isEmpty
                ? Center(
                    child: Text(
                      _autoConnecting ? '正在自动连接…' : '暂无历史对话',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    itemCount: _sessions.length,
                    itemBuilder: (ctx, i) {
                      final s = _sessions[i];
                      final active = s.sessionId == _meta?.sessionId;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        child: _M3EMorphSurface(
                          color: active ? cs.secondaryContainer : Colors.transparent,
                          restRadius: active ? 18 : 22,
                          pressedRadius: 12,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          onTap: () {
                            if (inDrawer) Navigator.pop(context);
                            setState(() => _tab = 0);
                            _switchToSession(s);
                          },
                          builder: (_, pressT) => Row(
                            children: [
                              Icon(
                                active ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                                size: 15,
                                color: active ? cs.onSecondaryContainer : cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _flex(
                                        fontSize: 13,
                                        wght: active ? 640 : (450 + 150 * pressT),
                                        rond: active ? 85 : (40 + 45 * pressT),
                                        color: active ? cs.onSecondaryContainer : cs.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${s.cwd} · ${_formatLocalTime(s.updatedAt)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              if (active && (_busy || _activeTimers.isNotEmpty))
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: cs.primaryContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _busy ? '运行中' : '定时中',
                                    style: _flex(
                                      fontSize: 10,
                                      wght: 640,
                                      rond: 90,
                                      color: cs.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (!inDrawer) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  _M3EMorphSurface(
                    color: _tab == 0 ? cs.primaryContainer.withOpacity(0.75) : Colors.transparent,
                    restRadius: _tab == 0 ? 18 : 22,
                    pressedRadius: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    onTap: () => setState(() => _tab = 0),
                    builder: (_, pressT) => Row(
                      children: [
                        Icon(
                          _tab == 0 ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                          size: 18,
                          color: _tab == 0 ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '对话界面',
                          style: _flex(
                            fontSize: 13.5,
                            wght: _tab == 0 ? 640 : (460 + 140 * pressT),
                            rond: _tab == 0 ? 90 : (45 + 45 * pressT),
                            color: _tab == 0 ? cs.onPrimaryContainer : cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  _M3EMorphSurface(
                    color: _tab == 1 ? cs.primaryContainer.withOpacity(0.75) : Colors.transparent,
                    restRadius: _tab == 1 ? 18 : 22,
                    pressedRadius: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    onTap: () => setState(() => _tab = 1),
                    builder: (_, pressT) => Row(
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 18,
                          color: _tab == 1 ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '环境与设置',
                          style: _flex(
                            fontSize: 13.5,
                            wght: _tab == 1 ? 640 : (460 + 140 * pressT),
                            rond: _tab == 1 ? 90 : (45 + 45 * pressT),
                            color: _tab == 1 ? cs.onPrimaryContainer : cs.onSurface,
                          ),
                        ),
                      ],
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
      decoration: BoxDecoration(
        color: cs.secondaryContainer.withOpacity(0.55),
        borderRadius: BorderRadius.circular(20),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: _M3EExpandable(
                  initiallyExpanded: true,
                  leading: Icon(Icons.checklist_rounded, size: 18, color: cs.primary),
                  title: Text(
                    '执行步骤 (${_planSteps.where((s) => s.status == 'completed').length}/${_planSteps.length})',
                    style: _flex(fontSize: 13.5, wght: 640, rond: 85),
                  ),
                  body: Column(
                    children: [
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
                                        style: _flex(fontSize: 13, wght: 620, rond: 80),
                                        baseColor: cs.primary,
                                        highlightColor: cs.onPrimaryContainer,
                                      )
                                    : Text(
                                        step.content,
                                        style: _flex(
                                          fontSize: 13,
                                          wght: 430,
                                          rond: 30,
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
            ),
          ),
        // Clean Gemini-style centered chat canvas + floating scroll-to-bottom pill
        Expanded(
          child: Stack(
            children: [
              _messages.isEmpty
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [cs.primary, cs.tertiary],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Icon(Icons.auto_awesome_rounded, size: 28, color: cs.onPrimary),
                              ),
                              const SizedBox(height: 16),
                              if (_autoConnecting)
                                ShimmerText(
                                  text: '正在自动接回最近的会话…',
                                  style: _flex(fontSize: 16, wght: 620, rond: 95),
                                  baseColor: cs.primary,
                                  highlightColor: cs.onSurface,
                                )
                              else ...[
                                Text(
                                  '你好，今天想做点什么？',
                                  textAlign: TextAlign.center,
                                  style: _flex(
                                    fontSize: 26,
                                    wght: 620,
                                    rond: 100,
                                    wdth: 104,
                                    color: cs.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Material 3 Expressive · Root chroot + agy acp',
                                  textAlign: TextAlign.center,
                                  style: _flex(
                                    fontSize: 12.5,
                                    wght: 460,
                                    rond: 60,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 22),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (final s in const [
                                      ('查看工作区与 Git 状态', Icons.folder_open_rounded),
                                      ('检查当前设备连接与环境', Icons.devices_rounded),
                                      ('帮我分析一段代码或日志', Icons.code_rounded),
                                    ])
                                      _M3EMorphSurface(
                                        color: cs.surfaceContainerLow,
                                        restRadius: 22,
                                        pressedRadius: 12,
                                        side: BorderSide(color: cs.outlineVariant.withOpacity(0.4)),
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                        onTap: () {
                                          _inputCtrl.text = s.$1;
                                          _send();
                                        },
                                        builder: (_, pressT) => Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(s.$2, size: 16, color: cs.primary),
                                            const SizedBox(width: 6),
                                            Text(
                                              s.$1,
                                              style: _flex(
                                                fontSize: 12.5,
                                                wght: 500 + 140 * pressT,
                                                rond: 60 + 40 * pressT,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 840),
                          child: RepaintBoundary(
                            child: _AnimatedMessageEntry(
                              key: ValueKey('msg_${i}_${_messages[i].isUser}'),
                              child: _buildMessageItem(_messages[i], i == _messages.length - 1),
                            ),
                          ),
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
        // Expressive Gemini-style floating bottom composer (centered maxWidth 840)
        SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: _busy ? cs.primary.withOpacity(0.55) : cs.outlineVariant.withOpacity(0.28),
                    width: _busy ? 1.5 : 0.8,
                  ),
                  boxShadow: _busy
                      ? [
                          BoxShadow(
                            color: cs.primary.withOpacity(0.14),
                            blurRadius: 16,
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
                    // Expressive M3E morphing Send (Circle) <-> Stop (Rounded Square)
                    _M3EMorphSurface(
                      color: _busy ? cs.tertiaryContainer : cs.primary,
                      restRadius: _busy ? 13 : 22,
                      pressedRadius: 10,
                      padding: const EdgeInsets.all(10),
                      onTap: _busy ? () => _core.cancelTurn() : _send,
                      builder: (_, __) => AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        switchInCurve: Curves.easeOutBack,
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale: anim,
                          child: FadeTransition(opacity: anim, child: child),
                        ),
                        child: _busy
                            ? Icon(
                                Icons.stop_rounded,
                                key: const ValueKey('stop_icon'),
                                size: 20,
                                color: cs.onTertiaryContainer,
                              )
                            : Icon(
                                Icons.arrow_upward_rounded,
                                key: const ValueKey('send_icon'),
                                size: 20,
                                color: cs.onPrimary,
                              ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _M3EMorphSurface(
                              color: cs.secondaryContainer.withOpacity(0.8),
                              restRadius: 18,
                              pressedRadius: 10,
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              onTap: _showModelPicker,
                              builder: (_, pressT) => Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.auto_awesome_rounded, size: 13.5, color: cs.onSecondaryContainer),
                                  const SizedBox(width: 5),
                                  Text(
                                    _currentModelLabel(),
                                    style: _flex(
                                      fontSize: 11.5,
                                      wght: 580 + 140 * pressT,
                                      rond: 75 + 25 * pressT,
                                      color: cs.onSecondaryContainer,
                                    ),
                                  ),
                                  Icon(Icons.arrow_drop_down_rounded, size: 16, color: cs.onSecondaryContainer),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (_meta != null)
                              _M3EMorphSurface(
                                color: cs.surfaceContainerHighest,
                                restRadius: 18,
                                pressedRadius: 10,
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                onTap: _showModePicker,
                                builder: (_, pressT) => Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.shield_outlined, size: 13.5, color: cs.onSurfaceVariant),
                                    const SizedBox(width: 5),
                                    Text(
                                      _meta!.currentMode,
                                      style: _flex(
                                        fontSize: 11.5,
                                        wght: 520 + 140 * pressT,
                                        rond: 65 + 35 * pressT,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    Icon(Icons.arrow_drop_down_rounded, size: 16, color: cs.onSurfaceVariant),
                                  ],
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
      strong: _flex(wght: 700, rond: 45, color: cs.onSurface),
      h1: _flex(fontSize: 22, wght: 720, rond: 85, color: cs.onSurface, height: 1.35),
      h2: _flex(fontSize: 19, wght: 700, rond: 80, color: cs.onSurface, height: 1.35),
      h3: _flex(fontSize: 16.5, wght: 680, rond: 75, color: cs.onSurface, height: 1.35),
      h4: _flex(fontSize: 15, wght: 660, rond: 70, color: cs.onSurface, height: 1.35),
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
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Builder(
                builder: (_) {
                  final (icon, tag, accent) = _toolCategoryMeta(t, cs);
                  return _M3EMorphSurface(
                    color: cs.primaryContainer.withOpacity(0.52),
                    restRadius: 18,
                    pressedRadius: 11,
                    side: BorderSide(color: cs.primary.withOpacity(0.22)),
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    onTap: () => _showToolDetailSheet(t),
                    builder: (_, __) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                        ),
                        const SizedBox(width: 8),
                        Icon(icon, size: 14, color: accent),
                        const SizedBox(width: 5),
                        Flexible(
                          child: ShimmerText(
                            text: '$tag · ${t.title}',
                            style: _flex(fontSize: 12.5, wght: 620, rond: 85),
                            baseColor: cs.primary,
                            highlightColor: cs.onSurface,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right_rounded, size: 16, color: cs.onPrimaryContainer.withOpacity(0.7)),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (doneTools.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Builder(
                builder: (_) {
                  final hasFailed = doneTools.any((t) => t.status == 'failed');
                  return _M3EExpandable(
                    borderRadius: 18,
                    backgroundColor: cs.surfaceContainerLow,
                    headerPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    bodyPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    leading: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: (hasFailed ? Colors.orange : cs.primary).withOpacity(0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        hasFailed ? Icons.warning_amber_rounded : Icons.check_rounded,
                        size: 14,
                        color: hasFailed ? Colors.orange : cs.primary,
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _summarizeTools(doneTools),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _flex(fontSize: 12.5, wght: 560, rond: 75, color: cs.onSurface),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${doneTools.length}',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    body: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var idx = 0; idx < doneTools.length; idx++)
                          Builder(
                            builder: (_) {
                              final t = doneTools[idx];
                              final (icon, tag, accent) = _toolCategoryMeta(t, cs);
                              final failed = t.status == 'failed';
                              final preview = _toolPreviewLine(t);
                              return Padding(
                                padding: EdgeInsets.only(top: idx == 0 ? 2 : 5),
                                child: _M3EMorphSurface(
                                  color: cs.surface,
                                  restRadius: 14,
                                  pressedRadius: 9,
                                  side: BorderSide(
                                    color: failed
                                        ? Colors.red.withOpacity(0.35)
                                        : cs.outlineVariant.withOpacity(0.28),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  onTap: () => _showToolDetailSheet(t),
                                  builder: (_, pressT) => Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: accent.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(9),
                                        ),
                                        child: Icon(icon, size: 15, color: accent),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                  decoration: BoxDecoration(
                                                    color: accent.withOpacity(0.12),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    tag,
                                                    style: _flex(
                                                      fontSize: 10,
                                                      wght: 620,
                                                      rond: 85,
                                                      color: accent,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    t.title,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: _flex(
                                                      fontSize: 12.5,
                                                      wght: 560 + 120 * pressT,
                                                      rond: 70 + 25 * pressT,
                                                      color: cs.onSurface,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (preview != null) ...[
                                              const SizedBox(height: 3),
                                              Text(
                                                preview,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily: 'JetBrainsMono',
                                                  fontSize: 10.5,
                                                  color: cs.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        failed ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                                        size: 16,
                                        color: failed ? Colors.red : Colors.green,
                                      ),
                                      const SizedBox(width: 2),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: cs.onSurfaceVariant.withOpacity(0.6),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          if (m.thought.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _M3EExpandable(
                borderRadius: 16,
                backgroundColor: cs.surfaceContainerLowest,
                headerPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                leading: Icon(Icons.psychology_alt_outlined, size: 15, color: cs.primary),
                title: (isLast && _busy && m.text.isEmpty)
                    ? ShimmerText(
                        text: '正在思考…',
                        style: _flex(fontSize: 12, wght: 620, rond: 85),
                        baseColor: cs.primary,
                        highlightColor: cs.onSurface,
                      )
                    : Text(
                        '思考过程',
                        style: _flex(fontSize: 12, wght: 520, rond: 70, color: cs.onSurfaceVariant),
                      ),
                body: SelectableText(
                  m.thought,
                  style: _flex(fontSize: 12, wght: 400, rond: 20, color: cs.onSurfaceVariant, height: 1.45),
                ),
              ),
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
        _uiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('字体与可变排版 (Variable Font)', style: _flex(fontSize: 14.5, wght: 640, rond: 85)),
              const SizedBox(height: 4),
              Text(
                _useFlex
                    ? '当前: Google Sans Flex（动态启用 wght 字重与 ROND 圆润度可变轴）'
                    : '当前: 系统默认字体',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              SegmentedButton<AppFont>(
                segments: const [
                  ButtonSegment(
                    value: AppFont.googleSansFlex,
                    label: Text('Google Sans Flex'),
                    icon: Icon(Icons.font_download_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: AppFont.system,
                    label: Text('系统默认'),
                    icon: Icon(Icons.text_fields_rounded, size: 16),
                  ),
                ],
                selected: {widget.appFont},
                onSelectionChanged: (s) {
                  HapticFeedback.selectionClick();
                  widget.onAppFontChanged(s.first);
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
              Text('显示主题 (Material 3 Expressive)', style: _flex(fontSize: 14.5, wght: 640, rond: 85)),
              const SizedBox(height: 10),
              SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('跟随系统'), icon: Icon(Icons.brightness_auto, size: 16)),
                  ButtonSegment(value: ThemeMode.light, label: Text('浅色'), icon: Icon(Icons.light_mode, size: 16)),
                  ButtonSegment(value: ThemeMode.dark, label: Text('深色'), icon: Icon(Icons.dark_mode, size: 16)),
                ],
                selected: {widget.themeMode},
                onSelectionChanged: (s) {
                  HapticFeedback.selectionClick();
                  widget.onThemeChanged(s.first);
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
                TextField(
                  controller: _wsCtrl,
                  onChanged: (v) => _savePref('workspace', v.trim()),
                  decoration: const InputDecoration(
                    labelText: '默认工作目录 (chroot 内路径)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动批准工具权限 (--dangerously-skip-permissions)'),
                  value: _skipPermissions,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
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
                      child: TextField(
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
