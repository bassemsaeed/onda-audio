import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../providers/media_providers.dart';
import 'now_playing_sheet.dart';

/// Docked floating live-audio mini-player positioned cleanly above the nav pill.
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

    final c = context.onda;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: GestureDetector(
        onTap: () => showNowPlayingSheet(context),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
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
                        width: 42,
                        height: 42,
                        borderRadius: 10,
                      ),
                    ),
                    const SizedBox(width: 11),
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
                              const SizedBox(width: 5),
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
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: isPlaying ? 'Pause' : 'Play',
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        ref
                            .read(audioPlayerProvider.notifier)
                            .togglePlayPause();
                      },
                      icon: isBuffering
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.accent,
                              ),
                            )
                          : Icon(
                              isPlaying
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              size: 20,
                              color: c.inkPrimary,
                            ),
                    ),
                  ],
                ),
              ),
              LinearProgressIndicator(
                value: progress,
                minHeight: 2,
                backgroundColor: c.border,
                valueColor: AlwaysStoppedAnimation<Color>(c.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
