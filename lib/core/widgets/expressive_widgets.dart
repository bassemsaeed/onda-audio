import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/media/domain/media_models.dart';
import '../theme/onda_colors.dart';

/// Material 3 Expressive grouped container radii:
/// Top item has large top corners, bottom item has large bottom corners,
/// middle items have tight 8px inner corners for a cohesive sculpted group.
BorderRadius expressiveGroupRadius(int index, int count) {
  const outer = Radius.circular(24);
  const inner = Radius.circular(8);
  if (count <= 1) return BorderRadius.circular(24);
  if (index == 0) {
    return const BorderRadius.only(
      topLeft: outer,
      topRight: outer,
      bottomLeft: inner,
      bottomRight: inner,
    );
  }
  if (index == count - 1) {
    return const BorderRadius.only(
      topLeft: inner,
      topRight: inner,
      bottomLeft: outer,
      bottomRight: outer,
    );
  }
  return const BorderRadius.all(inner);
}

/// Morphing Material 3 Expressive Play/Pause button using [MaterialShapeBorder].
/// Smoothly morphs from a crisp circle when paused to a tactile 9-sided cookie
/// polygon while playing!
class ExpressivePlayButton extends StatelessWidget {
  const ExpressivePlayButton({
    super.key,
    required this.isPlaying,
    required this.onTap,
    this.isBuffering = false,
    this.size = 64,
    this.backgroundColor,
    this.foregroundColor,
  });

  final bool isPlaying;
  final bool isBuffering;
  final VoidCallback onTap;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = backgroundColor ?? scheme.primary;
    final fg = foregroundColor ?? scheme.onPrimary;

    final shape = isPlaying
        ? MaterialShapeBorder(shape: MaterialShapes.cookie9Sided)
        : MaterialShapeBorder(shape: MaterialShapes.circle);

    return Material(
      color: bg,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: isBuffering
                ? LoadingIndicator(
                    color: fg,
                    constraints: BoxConstraints.tight(
                      Size(size * 0.56, size * 0.56),
                    ),
                  )
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (child, anim) =>
                        ScaleTransition(scale: anim, child: child),
                    child: Icon(
                      isPlaying ? LucideIcons.pause : LucideIcons.play,
                      key: ValueKey(isPlaying),
                      size: size * 0.42,
                      color: fg,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Organic Material 3 Expressive shape emblem paired to each [ContentType].
class ExpressiveTypeEmblem extends StatelessWidget {
  const ExpressiveTypeEmblem({
    super.key,
    required this.type,
    this.size = 44,
    this.iconSize = 19,
  });

  final ContentType type;
  final double size;
  final double iconSize;

  static (Color tint, Color container, IconData icon) styleFor(
    ContentType type,
    OndaColors c,
  ) =>
      switch (type) {
        ContentType.lecture => (
            c.lectureTint,
            c.lectureContainer,
            LucideIcons.graduationCap,
          ),
        ContentType.podcast => (
            c.podcastTint,
            c.podcastContainer,
            LucideIcons.mic,
          ),
        ContentType.video => (
            c.videoTint,
            c.videoContainer,
            LucideIcons.play,
          ),
        ContentType.fun => (
            c.funTint,
            c.funContainer,
            LucideIcons.sparkles,
          ),
      };

  static RoundedPolygon shapeFor(ContentType type) => switch (type) {
        ContentType.lecture => MaterialShapes.cookie7Sided,
        ContentType.podcast => MaterialShapes.clover4Leaf,
        ContentType.video => MaterialShapes.gem,
        ContentType.fun => MaterialShapes.sunny,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final (tint, container, icon) = styleFor(type, c);
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        color: container,
        shape: MaterialShapeBorder(shape: shapeFor(type)),
      ),
      child: Center(
        child: Icon(icon, size: iconSize, color: tint),
      ),
    );
  }
}
