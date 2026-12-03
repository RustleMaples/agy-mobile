import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Unified Obsidian Prism motion tokens inspired by DSH Go's calm, fast,
/// hand-aligned interaction physics. Respects OS "Remove Animations".
abstract final class PrismMotion {
  static const press = Duration(milliseconds: 90);
  static const quick = Duration(milliseconds: 160);
  static const standard = Duration(milliseconds: 240);
  static const collapse = Duration(milliseconds: 280);
  static const emphasized = Duration(milliseconds: 340);
  static const sheetIn = Duration(milliseconds: 360);
  static const sheetOut = Duration(milliseconds: 250);

  static const Curve std = Curves.easeInOutCubic;
  static const Curve collapseCurve = Curves.easeInOutCubic;
  static const Curve glide = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve sheetRise = Cubic(0.2, 0.9, 0.25, 1.0);
  static const Curve sheetFall = Curves.easeOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;

  static AnimationStyle sheetStyle(BuildContext context) {
    if (reduced(context)) return AnimationStyle.noAnimation;
    return const AnimationStyle(
      duration: sheetIn,
      reverseDuration: sheetOut,
      curve: sheetRise,
      reverseCurve: sheetFall,
    );
  }
}

/// Tactile press-scale spring wrapper for floating Islands, pills, and buttons.
/// Zero background controllers — runs on demand via implicit animations.
class SpringTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final bool haptic;

  const SpringTap({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.haptic = false,
  });

  @override
  State<SpringTap> createState() => _SpringTapState();
}

class _SpringTapState extends State<SpringTap> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed == v || !mounted) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: PrismMotion.of(
        context,
        _pressed ? PrismMotion.press : PrismMotion.quick,
      ),
      curve: Curves.easeOutCubic,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: widget.borderRadius,
          onTapDown: widget.onTap == null ? null : (_) => _setPressed(true),
          onTapCancel: () => _setPressed(false),
          onTap: widget.onTap == null
              ? null
              : () {
                  _setPressed(false);
                  if (widget.haptic) HapticFeedback.selectionClick();
                  widget.onTap?.call();
                },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Expand / collapse container with synchronized height glide and content fade.
/// Zero idle controller allocation when initially collapsed (`open == false`).
class SmoothReveal extends StatefulWidget {
  final bool open;
  final Widget child;
  final Duration duration;
  final Curve curve;

  const SmoothReveal({
    super.key,
    required this.open,
    required this.child,
    this.duration = PrismMotion.collapse,
    this.curve = PrismMotion.collapseCurve,
  });

  @override
  State<SmoothReveal> createState() => _SmoothRevealState();
}

class _SmoothRevealState extends State<SmoothReveal>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  CurvedAnimation? _size;
  CurvedAnimation? _fade;

  void _ensureController(double initialValue) {
    if (_ctrl != null) return;
    final ctrl = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: initialValue,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed && mounted) {
          setState(() {});
        }
      });
    _ctrl = ctrl;
    _size = CurvedAnimation(
      parent: ctrl,
      curve: widget.curve,
      reverseCurve: widget.curve.flipped,
    );
    _fade = CurvedAnimation(
      parent: ctrl,
      curve: const Interval(0.28, 1.0, curve: Curves.easeOut),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.open) {
      _ensureController(1.0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctrl != null) {
      _ctrl!.duration = PrismMotion.of(context, widget.duration);
    }
  }

  @override
  void didUpdateWidget(covariant SmoothReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    final dur = PrismMotion.of(context, widget.duration);
    if (widget.open != oldWidget.open) {
      if (dur == Duration.zero) {
        if (_ctrl != null) {
          _ctrl!.duration = Duration.zero;
          _ctrl!.value = widget.open ? 1.0 : 0.0;
        }
        if (mounted) setState(() {});
        return;
      }
      _ensureController(oldWidget.open ? 1.0 : 0.0);
      _ctrl!.duration = dur;
      if (widget.open) {
        _ctrl!.forward();
      } else {
        _ctrl!.reverse();
      }
    } else if (_ctrl != null) {
      _ctrl!.duration = dur;
    }
  }

  @override
  void dispose() {
    _fade?.dispose();
    _size?.dispose();
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.open && (_ctrl == null || _ctrl!.isDismissed)) {
      return const SizedBox.shrink();
    }
    if (widget.open && _ctrl == null) {
      return widget.child;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget inner = FadeTransition(opacity: _fade!, child: widget.child);
        if (constraints.hasBoundedWidth) {
          inner = SizedBox(width: constraints.maxWidth, child: inner);
        }
        return SizeTransition(
          sizeFactor: _size!,
          alignment: AlignmentDirectional.topStart,
          child: inner,
        );
      },
    );
  }
}

/// Silky 1-shot entrance glide for newly arrived live chat messages (`animate == true`).
/// History messages bypass animation and hold zero AnimationControllers.
class PrismMessageEntrance extends StatefulWidget {
  final bool animate;
  final Widget child;

  const PrismMessageEntrance({
    super.key,
    required this.animate,
    required this.child,
  });

  @override
  State<PrismMessageEntrance> createState() => _PrismMessageEntranceState();
}

class _PrismMessageEntranceState extends State<PrismMessageEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      final ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 220),
      );
      _ctrl = ctrl;
      final curve = CurvedAnimation(parent: ctrl, curve: PrismMotion.glide);
      _opacity = curve;
      _slide = Tween<Offset>(
        begin: const Offset(0, 0.03),
        end: Offset.zero,
      ).animate(curve);
      ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    if (ctrl == null || PrismMotion.reduced(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

/// Smooth value-interpolated progress bar with rounded caps so updates never snap awkwardly.
class SmoothProgressBar extends StatelessWidget {
  final double value;
  final double height;
  final Color color;
  final Color backgroundColor;
  final double radius;
  final Duration duration;
  final Curve curve;

  const SmoothProgressBar({
    super.key,
    required this.value,
    this.height = 5,
    required this.color,
    required this.backgroundColor,
    this.radius = 999,
    this.duration = const Duration(milliseconds: 420),
    this.curve = PrismMotion.glide,
  });

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: PrismMotion.of(context, duration),
      curve: curve,
      builder: (_, v, __) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: backgroundColor),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v.clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(radius),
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
}

/// Continuous frame-synced progress bar for live countdown timers — glides smoothly at
/// 60/120fps instead of ticking forward in 1-second jumps.
class SmoothTimerProgressBar extends StatefulWidget {
  final DateTime createdAt;
  final DateTime fireAt;
  final double height;
  final Color color;
  final Color backgroundColor;
  final double radius;

  const SmoothTimerProgressBar({
    super.key,
    required this.createdAt,
    required this.fireAt,
    this.height = 3.5,
    required this.color,
    required this.backgroundColor,
    this.radius = 999,
  });

  @override
  State<SmoothTimerProgressBar> createState() => _SmoothTimerProgressBarState();
}

class _SmoothTimerProgressBarState extends State<SmoothTimerProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this);
    _syncSchedule();
  }

  @override
  void didUpdateWidget(covariant SmoothTimerProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.createdAt != widget.createdAt ||
        oldWidget.fireAt != widget.fireAt) {
      _syncSchedule();
    }
  }

  void _syncSchedule() {
    final totalMs = widget.fireAt.difference(widget.createdAt).inMilliseconds;
    if (totalMs <= 0) {
      _ctrl.stop();
      _ctrl.value = 1.0;
      return;
    }
    final now = DateTime.now();
    final elapsedMs = now.difference(widget.createdAt).inMilliseconds;
    final initial = (elapsedMs / totalMs).clamp(0.0, 1.0);
    final rem = widget.fireAt.difference(now);
    _ctrl.stop();
    if (rem <= Duration.zero || initial >= 1.0) {
      _ctrl.value = 1.0;
      return;
    }
    _ctrl.duration = rem;
    _ctrl.forward(from: initial);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: widget.backgroundColor),
              AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: _ctrl.value.clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.circular(widget.radius),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tactile copy button that cross-fades to a check mark for 1.6s after copying.
class AnimatedCopyButton extends StatefulWidget {
  final VoidCallback onCopy;
  final double size;
  final Color? color;
  final Color? successColor;
  final String tooltip;
  final String? label;

  const AnimatedCopyButton({
    super.key,
    required this.onCopy,
    this.size = 14,
    this.color,
    this.successColor,
    this.tooltip = '复制',
    this.label,
  });

  @override
  State<AnimatedCopyButton> createState() => _AnimatedCopyButtonState();
}

class _AnimatedCopyButtonState extends State<AnimatedCopyButton> {
  bool _copied = false;
  Timer? _resetTimer;

  void _trigger() {
    HapticFeedback.selectionClick();
    widget.onCopy();
    _resetTimer?.cancel();
    setState(() => _copied = true);
    _resetTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fg = _copied
        ? (widget.successColor ?? const Color(0xFF50A37B))
        : (widget.color ?? Theme.of(context).iconTheme.color ?? Colors.grey);

    return Tooltip(
      message: _copied ? '已复制' : widget.tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: _trigger,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: PrismMotion.of(context, PrismMotion.quick),
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: anim,
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(
                  _copied ? Icons.check_rounded : Icons.copy_rounded,
                  key: ValueKey(_copied),
                  size: widget.size,
                  color: fg,
                ),
              ),
              if (widget.label != null) ...[
                const SizedBox(width: 4),
                AnimatedSwitcher(
                  duration: PrismMotion.of(context, PrismMotion.quick),
                  child: Text(
                    _copied ? '已复制' : widget.label!,
                    key: ValueKey(_copied),
                    style: TextStyle(
                      color: fg,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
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

class _ShimmerTextState extends State<ShimmerText>
    with SingleTickerProviderStateMixin {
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
        final v = _ctrl.value * 2.0 - 0.5;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [widget.baseColor, widget.highlightColor, widget.baseColor],
            stops: [
              (v - 0.25).clamp(0.0, 1.0),
              v.clamp(0.0, 1.0),
              (v + 0.25).clamp(0.0, 1.0),
            ],
          ).createShader(bounds),
          child: child,
        );
      },
      child: Text(
        widget.text,
        style: widget.style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class PulseDot extends StatefulWidget {
  final Color color;
  final bool pulse;
  final double size;

  const PulseDot({
    super.key,
    required this.color,
    required this.pulse,
    this.size = 7,
  });

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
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
  void didUpdateWidget(covariant PulseDot oldWidget) {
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
        final scale = widget.pulse ? 0.85 + 0.30 * _ctrl.value : 1.0;
        return Transform.scale(
          scale: scale,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
              boxShadow: widget.pulse
                  ? [
                      BoxShadow(
                        color: widget.color.withAlpha((110 * _ctrl.value).round()),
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

/// Silky 1-shot entrance glide for newly arrived live chat messages (`animate == true`).
/// History messages bypass animation and hold zero AnimationControllers.
class PrismMessageEntrance extends StatefulWidget {
  final bool animate;
  final Widget child;

  const PrismMessageEntrance({
    super.key,
    required this.animate,
    required this.child,
  });

  @override
  State<PrismMessageEntrance> createState() => _PrismMessageEntranceState();
}

class _PrismMessageEntranceState extends State<PrismMessageEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      final ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 220),
      );
      _ctrl = ctrl;
      final curve = CurvedAnimation(parent: ctrl, curve: PrismMotion.glide);
      _opacity = curve;
      _slide = Tween<Offset>(
        begin: const Offset(0, 0.03),
        end: Offset.zero,
      ).animate(curve);
      ctrl.forward();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    if (ctrl == null || PrismMotion.reduced(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

/// Smooth value-interpolated progress bar with rounded caps so updates never snap awkwardly.
class SmoothProgressBar extends StatelessWidget {
  final double value;
  final double height;
  final Color color;
  final Color backgroundColor;
  final double radius;
  final Duration duration;
  final Curve curve;

  const SmoothProgressBar({
    super.key,
    required this.value,
    this.height = 5,
    required this.color,
    required this.backgroundColor,
    this.radius = 999,
    this.duration = const Duration(milliseconds: 420),
    this.curve = PrismMotion.glide,
  });

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: PrismMotion.of(context, duration),
      curve: curve,
      builder: (_, v, __) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: backgroundColor),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v.clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(radius),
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
}

/// Continuous frame-synced progress bar for live countdown timers — glides smoothly at
/// 60/120fps instead of ticking forward in 1-second jumps.
class SmoothTimerProgressBar extends StatefulWidget {
  final DateTime createdAt;
  final DateTime fireAt;
  final double height;
  final Color color;
  final Color backgroundColor;
  final double radius;

  const SmoothTimerProgressBar({
    super.key,
    required this.createdAt,
    required this.fireAt,
    this.height = 3.5,
    required this.color,
    required this.backgroundColor,
    this.radius = 999,
  });

  @override
  State<SmoothTimerProgressBar> createState() => _SmoothTimerProgressBarState();
}

class _SmoothTimerProgressBarState extends State<SmoothTimerProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this);
    _syncSchedule();
  }

  @override
  void didUpdateWidget(covariant SmoothTimerProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.createdAt != widget.createdAt ||
        oldWidget.fireAt != widget.fireAt) {
      _syncSchedule();
    }
  }

  void _syncSchedule() {
    final totalMs = widget.fireAt.difference(widget.createdAt).inMilliseconds;
    if (totalMs <= 0) {
      _ctrl.stop();
      _ctrl.value = 1.0;
      return;
    }
    final now = DateTime.now();
    final elapsedMs = now.difference(widget.createdAt).inMilliseconds;
    final initial = (elapsedMs / totalMs).clamp(0.0, 1.0);
    final rem = widget.fireAt.difference(now);
    _ctrl.stop();
    if (rem <= Duration.zero || initial >= 1.0) {
      _ctrl.value = 1.0;
      return;
    }
    _ctrl.duration = rem;
    _ctrl.forward(from: initial);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: widget.backgroundColor),
              AnimatedBuilder(
                animation: _ctrl,
                builder: (_, __) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: _ctrl.value.clamp(0.0, 1.0),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.circular(widget.radius),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
