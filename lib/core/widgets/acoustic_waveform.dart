import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/onda_colors.dart';

/// Custom-painted acoustic waveform bar visualization & optional interactive
/// drag-to-seek scrubber. Wrapped in [RepaintBoundary] for 60/120fps fluidity.
class AcousticWaveform extends StatefulWidget {
  const AcousticWaveform({
    super.key,
    required this.seed,
    required this.progress,
    this.bufferedProgress = 0.0,
    this.isPlaying = false,
    this.barCount = 44,
    this.height = 44,
    this.onSeek,
  });

  final int seed;
  final double progress;
  final double bufferedProgress;
  final bool isPlaying;
  final int barCount;
  final double height;
  final ValueChanged<double>? onSeek;

  @override
  State<AcousticWaveform> createState() => _AcousticWaveformState();
}

class _AcousticWaveformState extends State<AcousticWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double? _dragProgress;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AcousticWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.isPlaying && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTouch(Offset localPosition, double width, {bool isEnd = false}) {
    if (widget.onSeek == null || width <= 0) return;
    final ratio = (localPosition.dx / width).clamp(0.0, 1.0);
    if (isEnd) {
      HapticFeedback.selectionClick();
      widget.onSeek!(ratio);
      setState(() => _dragProgress = null);
    } else {
      setState(() => _dragProgress = ratio);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final effectiveProgress = _dragProgress ?? widget.progress;

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final canvas = SizedBox(
            width: width,
            height: widget.height,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return CustomPaint(
                  painter: _WaveformPainter(
                    seed: widget.seed,
                    progress: effectiveProgress,
                    bufferedProgress: widget.bufferedProgress,
                    phase: _controller.value * 2 * math.pi,
                    isPlaying: widget.isPlaying,
                    barCount: widget.barCount,
                    activeColor: c.accent,
                    bufferedColor: c.inkMuted.withValues(alpha: 0.55),
                    inactiveColor: c.border,
                  ),
                );
              },
            ),
          );

          if (widget.onSeek == null) return canvas;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) =>
                _handleTouch(d.localPosition, width, isEnd: true),
            onHorizontalDragUpdate: (d) =>
                _handleTouch(d.localPosition, width),
            onHorizontalDragEnd: (_) {
              final target = _dragProgress;
              if (target != null) {
                HapticFeedback.selectionClick();
                widget.onSeek!(target);
                setState(() => _dragProgress = null);
              }
            },
            child: canvas,
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.seed,
    required this.progress,
    required this.bufferedProgress,
    required this.phase,
    required this.isPlaying,
    required this.barCount,
    required this.activeColor,
    required this.bufferedColor,
    required this.inactiveColor,
  });

  final int seed;
  final double progress;
  final double bufferedProgress;
  final double phase;
  final bool isPlaying;
  final int barCount;
  final Color activeColor;
  final Color bufferedColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (barCount <= 0 || size.width <= 0) return;

    final spacing = size.width / barCount;
    final barWidth = (spacing * 0.52).clamp(2.0, 4.0);
    final midY = size.height / 2;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.fill;
    final bufferedPaint = Paint()
      ..color = bufferedColor
      ..style = PaintingStyle.fill;
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..style = PaintingStyle.fill;

    for (var i = 0; i < barCount; i++) {
      final norm = i / barCount;
      // Deterministic organic envelope per track seed
      final waveA = math.sin((i * 0.48) + (seed % 17));
      final waveB = math.cos((i * 0.21) + (seed % 11) * 1.3);
      final baseAmp = (0.28 + 0.58 * ((waveA * 0.55 + waveB * 0.45 + 1) / 2))
          .clamp(0.18, 0.94);

      final isActive = norm <= progress;
      final isNearPlayhead = (norm - progress).abs() < 0.08;
      final livePulse = isPlaying && isNearPlayhead
          ? 0.14 * math.sin(phase + i * 0.7)
          : 0.0;

      final barHeight =
          ((baseAmp + livePulse).clamp(0.16, 1.0)) * size.height;
      final left = i * spacing + (spacing - barWidth) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, midY - barHeight / 2, barWidth, barHeight),
        Radius.circular(barWidth / 2),
      );

      final paint = isActive
          ? activePaint
          : (norm <= bufferedProgress ? bufferedPaint : inactivePaint);
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.bufferedProgress != bufferedProgress ||
        oldDelegate.phase != phase ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.seed != seed;
  }
}
