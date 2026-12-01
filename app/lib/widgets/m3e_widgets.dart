import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      child: Text(widget.text, style: widget.style, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

class PulseDot extends StatefulWidget {
  final Color color;
  final bool pulse;

  const PulseDot({super.key, required this.color, required this.pulse});

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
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

/// Lightweight Material 3 Expressive press-to-morph container using implicit animations
/// (zero per-item AnimationController allocation during fast scrolling).
class M3EMorphSurface extends StatefulWidget {
  final Widget Function(BuildContext context, double pressT) builder;
  final VoidCallback? onTap;
  final Color color;
  final double restRadius;
  final double pressedRadius;
  final EdgeInsetsGeometry padding;
  final BorderSide side;

  const M3EMorphSurface({
    super.key,
    required this.builder,
    required this.color,
    this.onTap,
    this.restRadius = 24,
    this.pressedRadius = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.side = BorderSide.none,
  });

  @override
  State<M3EMorphSurface> createState() => _M3EMorphSurfaceState();
}

class _M3EMorphSurfaceState extends State<M3EMorphSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = _pressed ? 1.0 : 0.0;
    final radius = _pressed ? widget.pressedRadius : widget.restRadius;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (_pressed) setState(() => _pressed = false);
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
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
          child: widget.builder(context, t),
        ),
      ),
    );
  }
}

/// Smooth M3E expandable card with AnimatedSize + rotating chevron.
class M3EExpandable extends StatefulWidget {
  final Widget leading;
  final Widget title;
  final Widget body;
  final bool initiallyExpanded;
  final Color? backgroundColor;
  final double borderRadius;
  final EdgeInsetsGeometry headerPadding;
  final EdgeInsetsGeometry bodyPadding;

  const M3EExpandable({
    super.key,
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
  State<M3EExpandable> createState() => _M3EExpandableState();
}

class _M3EExpandableState extends State<M3EExpandable> {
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
      duration: const Duration(milliseconds: 220),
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
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(Icons.expand_more_rounded, size: 18, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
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
