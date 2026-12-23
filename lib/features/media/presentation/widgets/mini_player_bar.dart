import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../providers/media_providers.dart';
import 'now_playing_sheet.dart';

/// Docked Material 3 Expressive Mini-Player with swipe-to-skip gesture,
/// morphing Play/Pause button, and thick gapped progress indicator.
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(audioPlayerProvider.select((s) => s.currentItem));
    if (item == null) return const SizedBox.shrink();

    final isPlaying = ref.watch(audioPlayerProvider.select((s) => s.isPlaying));
    final isBuffering =
        ref.watch(audioPlayerProvider.select((s) => s.isBuffering));
    final progress = ref.watch(audioPlayerProvider.select((s) => s.progress));
    final position = ref.watch(audioPlayerProvider.select((s) => s.position));
    final isOffline =
        ref.watch(audioPlayerProvider.select((s) => s.isOfflineSource));
    final hasNext = ref.watch(audioPlayerProvider.select((s) => s.hasNext));

    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: GestureDetector(
        onTap: () => showNowPlayingSheet(context),
        onHorizontalDragEnd: (details) {
          final vx = details.primaryVelocity ?? 0;
          if (vx < -280 && hasNext) {
            HapticFeedback.selectionClick();
            ref.read(audioPlayerProvider.notifier).skipNext();
          } else if (vx > 280) {
            HapticFeedback.selectionClick();
            ref.read(audioPlayerProvider.notifier).skipPrevious();
          }
        },
        child: Material(
          color: scheme.surfaceContainerHigh,
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                child: Row(
                  children: [
                    Hero(
                      tag: 'artwork_${item.id}',
                      child: MediaArtwork(
                        url: item.thumbnailUrl,
                        contentType: item.contentType,
                        seed: item.accentSeed,
                        width: 46,
                        height: 46,
                        borderRadius: 14,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isOffline ? c.inkMuted : c.live,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '${item.channel} · ${OndaFormatters.duration(position)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.labelMedium?.copyWith(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (hasNext)
                      IconButton(
                        tooltip: 'Next',
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          ref.read(audioPlayerProvider.notifier).skipNext();
                        },
                        icon: Icon(
                          LucideIcons.skipForward,
                          size: 18,
                          color: c.inkSecondary,
                        ),
                      ),
                    Tooltip(
                      message: isPlaying ? 'Pause' : 'Play',
                      child: ExpressivePlayButton(
                        isPlaying: isPlaying,
                        isBuffering: isBuffering,
                        size: 44,
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        onTap: () => ref
                            .read(audioPlayerProvider.notifier)
                            .togglePlayPause(),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
