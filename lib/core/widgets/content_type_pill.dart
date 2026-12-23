import 'package:material_ui/material_ui.dart';

import '../../features/media/domain/media_models.dart';
import '../theme/onda_colors.dart';

/// Tonal Material 3 Expressive category pill (borderless container shift).
class ContentTypePill extends StatelessWidget {
  const ContentTypePill({
    super.key,
    required this.type,
    this.compact = false,
  });

  final ContentType type;
  final bool compact;

  static Color tintFor(ContentType type, OndaColors colors) => switch (type) {
        ContentType.lecture => colors.lectureTint,
        ContentType.podcast => colors.podcastTint,
        ContentType.video => colors.videoTint,
        ContentType.fun => colors.funTint,
      };

  static Color containerFor(ContentType type, OndaColors colors) =>
      switch (type) {
        ContentType.lecture => colors.lectureContainer,
        ContentType.podcast => colors.podcastContainer,
        ContentType.video => colors.videoContainer,
        ContentType.fun => colors.funContainer,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final tint = tintFor(type, c);
    final container = containerFor(type, c);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 2.5 : 4,
      ),
      decoration: ShapeDecoration(
        color: container.withValues(alpha: 0.78),
        shape: const StadiumBorder(),
      ),
      child: Text(
        type.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tint,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.15,
            ),
      ),
    );
  }
}
