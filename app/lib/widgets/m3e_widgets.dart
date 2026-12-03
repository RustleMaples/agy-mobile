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
  static const Curve glide = Cubic(0.32, 0.72, 0.0, 1.0);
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
