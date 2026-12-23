import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/media/domain/media_models.dart';
import '../theme/onda_colors.dart';
import 'content_type_pill.dart';

/// Resilient media thumbnail with a custom-painted studio acoustic sleeve
/// fallback when offline or loading.
class MediaArtwork extends StatelessWidget {
  const MediaArtwork({
    super.key,
    required this.url,
    required this.contentType,
    required this.seed,
    this.width,
    this.height,
    this.borderRadius = 12,
  });

  final String url;
  final ContentType contentType;
  final int seed;
  final double? width;
  final double? height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final tint = ContentTypePill.tintFor(contentType, c);

    Widget fallback() => RepaintBoundary(
          child: CustomPaint(
            painter: _AcousticSleevePainter(
              baseColor: c.surfaceSubtle,
              accentColor: tint,
              seed: seed,
            ),
          ),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: url.startsWith('http')
            ? CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (context, _) => fallback(),
                errorWidget: (context, _, _) => fallback(),
                fadeInDuration: const Duration(milliseconds: 200),
              )
            : fallback(),
      ),
    );
  }
}

class _AcousticSleevePainter extends CustomPainter {
  _AcousticSleevePainter({
    required this.baseColor,
    required this.accentColor,
    required this.seed,
  });

  final Color baseColor;
  final Color accentColor;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(baseColor, accentColor, 0.22)!,
          baseColor,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final ringPaint = Paint()
      ..color = accentColor.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final center = Offset(
      size.width * (0.35 + ((seed % 5) * 0.08)),
      size.height * 0.55,
    );
    final maxR = math.min(size.width, size.height) * 0.65;
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(center, maxR * (i / 3), ringPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _AcousticSleevePainter oldDelegate) =>
      oldDelegate.seed != seed || oldDelegate.accentColor != accentColor;
}
