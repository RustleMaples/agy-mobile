import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/shapes.dart';

/// Smoothly animated linear progress bar so progress changes glide instead of jumping.
class SmoothProgressBar extends StatelessWidget {
  final double value;
  final double height;
  final Color? color;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;

  const SmoothProgressBar({
    super.key,
    required this.value,
    this.height = 4,
    this.color,
    this.backgroundColor,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clamped = value.clamp(0.0, 1.0);
    final fill = color ?? scheme.primary;
    final track = backgroundColor ?? scheme.primary.withValues(alpha: 0.16);
    final radius = borderRadius ?? AppShape.radiusXs;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      builder: (_, val, __) => ClipRRect(
        borderRadius: radius,
        child: SizedBox(
          height: height,
          child: ColoredBox(
            color: track,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: val.clamp(0.0, 1.0),
                heightFactor: 1.0,
                child: ColoredBox(color: fill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Continuously-ticking frame-synced progress bar for active countdown timers.
class SmoothTimerProgressBar extends StatefulWidget {
  final DateTime createdAt;
  final DateTime fireAt;
  final double height;
  final Color? color;
  final Color? backgroundColor;

  const SmoothTimerProgressBar({
    super.key,
    required this.createdAt,
    required this.fireAt,
    this.height = 3,
    this.color,
    this.backgroundColor,
  });

  @override
  State<SmoothTimerProgressBar> createState() => _SmoothTimerProgressBarState();
}

class _SmoothTimerProgressBarState extends State<SmoothTimerProgressBar>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _progress = _computeProgress();
    _ticker = createTicker(_onTick)..start();
  }

  double _computeProgress() {
    final totalUs = widget.fireAt.difference(widget.createdAt).inMicroseconds;
    if (totalUs <= 0) return 1.0;
    final elapsedUs = DateTime.now().difference(widget.createdAt).inMicroseconds;
    return (elapsedUs / totalUs).clamp(0.0, 1.0);
  }

  void _onTick(Duration _) {
    final next = _computeProgress();
    if ((next - _progress).abs() > 0.0005 || next >= 1.0) {
      if (!mounted) return;
      setState(() => _progress = next);
    }
    if (next >= 1.0 && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void didUpdateWidget(covariant SmoothTimerProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.createdAt != widget.createdAt ||
        oldWidget.fireAt != widget.fireAt) {
      _progress = _computeProgress();
      if (_progress < 1.0 && !_ticker.isActive) {
        _ticker.start();
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = color ?? scheme.primary;
    final track = backgroundColor ?? scheme.primary.withValues(alpha: 0.16);
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.height),
      child: SizedBox(
        height: widget.height,
        child: ColoredBox(
          color: track,
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: _progress,
              heightFactor: 1.0,
              child: ColoredBox(color: fill),
            ),
          ),
        ),
      ),
    );
  }

  Color? get color => widget.color;
  Color? get backgroundColor => widget.backgroundColor;
}
