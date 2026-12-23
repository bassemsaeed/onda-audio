import 'package:material_ui/material_ui.dart';

import '../../features/media/domain/media_models.dart';
import '../theme/onda_colors.dart';

/// Crisp 1-word semantic badge for Lecture / Podcast / Video / Fun.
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

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final tint = tintFor(type, c);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2 : 3.5,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: tint.withValues(alpha: 0.28),
          width: 0.8,
        ),
      ),
      child: Text(
        type.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: tint,
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
      ),
    );
  }
}
