import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import 'now_playing_sheet.dart';

/// Crisp, solid docked Mini-Player strip sitting cleanly above the NavigationBar.
/// Supports swipe-to-skip and surfaces real playback errors with a Retry button.
class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(audioPlayerProvider.select((s) => s.currentItem));
    if (item == null) return const SizedBox.shrink();

    final status = ref.watch(audioPlayerProvider.select((s) => s.status));
    final errorMsg =
        ref.watch(audioPlayerProvider.select((s) => s.errorMessage));
    final progress = ref.watch(audioPlayerProvider.select((s) => s.progress));
    final position = ref.watch(audioPlayerProvider.select((s) => s.position));
    final isOffline =
        ref.watch(audioPlayerProvider.select((s) => s.isOfflineSource));
    final hasNext = ref.watch(audioPlayerProvider.select((s) => s.hasNext));

    final isPlaying = status == PlaybackStatus.playing;
    final isBuffering = status == PlaybackStatus.buffering;
    final isError = status == PlaybackStatus.error;

    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return GestureDetector(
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
      child: Container(
        color: scheme.surfaceContainer,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: Row(
                children: [
                  Hero(
                    tag: 'artwork_${item.id}',
                    child: MediaArtwork(
                      url: item.thumbnailUrl,
                      contentType: item.contentType,
                      seed: item.accentSeed,
                      width: 44,
                      height: 44,
                      borderRadius: 12,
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
                          style: text.titleSmall?.copyWith(
                            color: isError ? c.destructive : c.inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isError
                                    ? c.destructive
                                    : (isOffline ? c.inkMuted : c.live),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                isError
                                    ? (errorMsg ?? 'Playback error')
                                    : isBuffering
                                        ? '${item.channel} · Loading audio...'
                                        : '${item.channel} · ${OndaFormatters.duration(position)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelMedium?.copyWith(
                                  fontSize: 11,
                                  color: isError ? c.destructive : c.inkSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (isError)
                    IconButton.filledTonal(
                      tooltip: 'Retry',
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        ref.read(audioPlayerProvider.notifier).retryCurrent();
                      },
                      style: IconButton.styleFrom(
                        backgroundColor: c.destructiveSoft,
                        foregroundColor: c.destructive,
                        fixedSize: const Size(40, 40),
                      ),
                      icon: const Icon(LucideIcons.refreshCw, size: 17),
                    )
                  else ...[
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
                        size: 40,
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        onTap: () => ref
                            .read(audioPlayerProvider.notifier)
                            .togglePlayPause(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            LinearProgressIndicator(
              value: isBuffering ? null : progress,
              minHeight: 2.5,
              borderRadius: BorderRadius.zero,
              color: isError ? c.destructive : scheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}
