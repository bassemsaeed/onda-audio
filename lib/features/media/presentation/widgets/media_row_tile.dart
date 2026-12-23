import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import 'add_to_list_sheet.dart';
import 'download_config_sheet.dart';

/// Material 3 Expressive grouped tonal media row.
/// Uses outer/inner sculpted radii inside `surfaceContainer` instead of thin hairlines.
class MediaRowTile extends ConsumerWidget {
  const MediaRowTile({
    super.key,
    required this.item,
    this.index = 0,
    this.count = 1,
    this.showDivider = false,
  });

  final MediaItem item;
  final int index;
  final int count;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final isCurrent = ref.watch(
      audioPlayerProvider.select((s) => s.currentItem?.id == item.id),
    );
    final isPlaying = ref.watch(
      audioPlayerProvider.select(
        (s) => s.currentItem?.id == item.id && s.isPlaying,
      ),
    );

    final radius = expressiveGroupRadius(index, count);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        index < count - 1 ? 3 : 0,
      ),
      child: Material(
        color: isCurrent ? scheme.primaryContainer.withValues(alpha: 0.42) : scheme.surfaceContainerLow,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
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
            padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
            child: Row(
              children: [
                Stack(
                  children: [
                    MediaArtwork(
                      url: item.thumbnailUrl,
                      contentType: item.contentType,
                      seed: item.accentSeed,
                      width: 66,
                      height: 66,
                      borderRadius: 18,
                    ),
                    if (isCurrent)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.canvas.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Center(
                            child: Icon(
                              isPlaying
                                  ? LucideIcons.audioLines
                                  : LucideIcons.play,
                              size: 24,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: ShapeDecoration(
                          color: c.canvas.withValues(alpha: 0.85),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          item.isLive
                              ? 'LIVE'
                              : OndaFormatters.durationSeconds(
                                  item.durationSeconds,
                                ),
                          style: text.labelSmall?.copyWith(
                            color: item.isLive ? c.live : c.inkPrimary,
                            fontSize: 9.5,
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
                          color: isCurrent ? scheme.primary : c.inkPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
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
                IconButton(
                  tooltip: 'Save to List',
                  onPressed: () => showAddToListSheet(context, item: item),
                  icon: Icon(
                    LucideIcons.listPlus,
                    size: 19,
                    color: c.inkSecondary,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Download',
                  onPressed: () => showDownloadConfigSheet(context, item: item),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                    foregroundColor: c.inkPrimary,
                    fixedSize: const Size(40, 40),
                  ),
                  icon: const Icon(LucideIcons.download, size: 17),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showQuickActions(BuildContext context, WidgetRef ref) {
    HapticFeedback.mediumImpact();
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              leading: Icon(LucideIcons.listEnd, color: scheme.primary),
              title: const Text('Play Next'),
              onTap: () {
                Navigator.of(ctx).pop();
                ref.read(audioPlayerProvider.notifier).enqueueNext(item);
              },
            ),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              leading: const Icon(LucideIcons.listPlus),
              title: const Text('Save to List'),
              onTap: () {
                Navigator.of(ctx).pop();
                showAddToListSheet(context, item: item);
              },
            ),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              leading: const Icon(LucideIcons.download),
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
