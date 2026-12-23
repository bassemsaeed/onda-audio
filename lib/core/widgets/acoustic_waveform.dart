import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/onda_colors.dart';

/// Custom-painted acoustic waveform bar visualization & interactive drag-to-seek
/// scrubber with A-B loop range highlighting. Isolated in [RepaintBoundary].
class AcousticWaveform extends StatefulWidget {
  const AcousticWaveform({
    super.key,
    required this.seed,
    required this.progress,
    this.bufferedProgress = 0.0,
    this.loopStartProgress,
    this.loopEndProgress,
    this.markerPositions = const [],
    this.isPlaying = false,
    this.barCount = 44,
    this.height = 48,
    this.onSeek,
  });

  final int seed;
  final double progress;
  final double bufferedProgress;
  final double? loopStartProgress;
  final double? loopEndProgress;
  final List<double> markerPositions;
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
      duration: const Duration(milliseconds: 1200),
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
                    loopStart: widget.loopStartProgress,
                    loopEnd: widget.loopEndProgress,
                    markerPositions: widget.markerPositions,
                    phase: _controller.value * 2 * math.pi,
                    isPlaying: widget.isPlaying,
                    barCount: widget.barCount,
                    activeColor: c.accent,
                    loopColor: c.live,
                    bufferedColor: c.inkMuted.withValues(alpha: 0.45),
                    inactiveColor: c.surfaceHighlight,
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
    required this.loopStart,
    required this.loopEnd,
    required this.markerPositions,
    required this.phase,
    required this.isPlaying,
    required this.barCount,
    required this.activeColor,
    required this.loopColor,
    required this.bufferedColor,
    required this.inactiveColor,
  });

  final int seed;
  final double progress;
  final double bufferedProgress;
  final double? loopStart;
  final double? loopEnd;
  final List<double> markerPositions;
  final double phase;
  final bool isPlaying;
  final int barCount;
  final Color activeColor;
  final Color loopColor;
  final Color bufferedColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (barCount <= 0 || size.width <= 0) return;

    // Optional A-B loop background band
    if (loopStart != null && loopEnd != null && loopEnd! > loopStart!) {
      final leftX = loopStart!.clamp(0.0, 1.0) * size.width;
      final rightX = loopEnd!.clamp(0.0, 1.0) * size.width;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(leftX, 0, rightX, size.height),
          const Radius.circular(10),
        ),
        Paint()..color = loopColor.withValues(alpha: 0.14),
      );
    }

    final spacing = size.width / barCount;
    final barWidth = (spacing * 0.56).clamp(2.5, 4.5);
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
      final waveA = math.sin((i * 0.48) + (seed % 17));
      final waveB = math.cos((i * 0.21) + (seed % 11) * 1.3);
      final baseAmp = (0.3 + 0.58 * ((waveA * 0.55 + waveB * 0.45 + 1) / 2))
          .clamp(0.2, 0.94);

      final isActive = norm <= progress;
      final isNearPlayhead = (norm - progress).abs() < 0.09;
      final livePulse = isPlaying && isNearPlayhead
          ? 0.16 * math.sin(phase + i * 0.72)
          : 0.0;

      final barHeight =
          ((baseAmp + livePulse).clamp(0.18, 1.0)) * (size.height - 6);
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

    // Subtle chapter boundary ticks along bottom edge
    if (markerPositions.isNotEmpty) {
      final markerPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.65)
        ..strokeWidth = 1.6;
      for (final ratio in markerPositions) {
        if (ratio <= 0.01 || ratio >= 0.99) continue;
        final x = ratio.clamp(0.0, 1.0) * size.width;
        canvas.drawLine(
          Offset(x, size.height - 9),
          Offset(x, size.height),
          markerPaint,
        );
      }
    }

    // Playhead indicator bar
    final playheadX = (progress.clamp(0.0, 1.0) * size.width)
        .clamp(2.0, size.width - 2.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(playheadX, midY),
          width: 4,
          height: size.height,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.bufferedProgress != bufferedProgress ||
        oldDelegate.loopStart != loopStart ||
        oldDelegate.loopEnd != loopEnd ||
        oldDelegate.markerPositions != markerPositions ||
        oldDelegate.phase != phase ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.seed != seed;
  }
}
