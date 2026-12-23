import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import 'add_to_list_sheet.dart';
import 'download_config_sheet.dart';

/// Editorial, hairline-separated media row — tap to stream live audio,
/// tap Download to save Audio/Video, or tap + to add to List / Play Next.
class MediaRowTile extends ConsumerWidget {
  const MediaRowTile({
    super.key,
    required this.item,
    this.showDivider = true,
  });

  final MediaItem item;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;

    final isCurrent = ref.watch(
      audioPlayerProvider.select((s) => s.currentItem?.id == item.id),
    );
    final isPlaying = ref.watch(
      audioPlayerProvider.select(
        (s) => s.currentItem?.id == item.id && s.isPlaying,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            if (isCurrent) {
              ref.read(audioPlayerProvider.notifier).togglePlayPause();
            } else {
              ref.read(audioPlayerProvider.notifier).playLiveAudio(item);
            }
          },
          onLongPress: () => _showQuickActions(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Stack(
                  children: [
                    MediaArtwork(
                      url: item.thumbnailUrl,
                      contentType: item.contentType,
                      seed: item.accentSeed,
                      width: 66,
                      height: 66,
                      borderRadius: 12,
                    ),
                    if (isCurrent)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.canvas.withValues(alpha: 0.62),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Icon(
                              isPlaying
                                  ? LucideIcons.audioLines
                                  : LucideIcons.play,
                              size: 22,
                              color: c.accent,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.canvas.withValues(alpha: 0.84),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          OndaFormatters.durationSeconds(item.durationSeconds),
                          style: text.labelSmall?.copyWith(
                            color: c.inkPrimary,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          color: isCurrent ? c.accent : c.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          ContentTypePill(
                            type: item.contentType,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              item.channel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Save to List',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showAddToListSheet(context, item: item),
                  icon: Icon(
                    LucideIcons.listPlus,
                    size: 18,
                    color: c.inkSecondary,
                  ),
                ),
                IconButton(
                  tooltip: 'Download',
                  onPressed: () => showDownloadConfigSheet(context, item: item),
                  style: IconButton.styleFrom(
                    backgroundColor: c.surfaceSubtle,
                    foregroundColor: c.inkSecondary,
                    fixedSize: const Size(36, 36),
                  ),
                  icon: const Icon(LucideIcons.download, size: 16),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 100,
            endIndent: 20,
            color: c.border.withValues(alpha: 0.7),
          ),
      ],
    );
  }

  void _showQuickActions(BuildContext context, WidgetRef ref) {
    HapticFeedback.mediumImpact();
    final c = context.onda;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 14),
            ListTile(
              leading: Icon(LucideIcons.listEnd, color: c.accent),
              title: const Text('Play Next'),
              onTap: () {
                Navigator.of(ctx).pop();
                ref.read(audioPlayerProvider.notifier).enqueueNext(item);
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.listPlus, color: c.inkPrimary),
              title: const Text('Save to List'),
              onTap: () {
                Navigator.of(ctx).pop();
                showAddToListSheet(context, item: item);
              },
            ),
            ListTile(
              leading: Icon(LucideIcons.download, color: c.inkPrimary),
              title: const Text('Download Audio / Video'),
              onTap: () {
                Navigator.of(ctx).pop();
                showDownloadConfigSheet(context, item: item);
              },
            ),
          ],
        ),
      ),
    );
  }
}
