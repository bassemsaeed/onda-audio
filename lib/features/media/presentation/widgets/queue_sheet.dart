import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../providers/media_providers.dart';

Future<void> showQueueSheet(BuildContext context) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const QueueSheet(),
  );
}

class QueueSheet extends ConsumerWidget {
  const QueueSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final queue = ref.watch(audioPlayerProvider.select((s) => s.queue));
    final currentIndex =
        ref.watch(audioPlayerProvider.select((s) => s.queueIndex));

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Row(
                children: [
                  Text('Up Next', style: text.titleLarge),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2,
                    ),
                    decoration: ShapeDecoration(
                      color: scheme.primaryContainer,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      '${queue.length}',
                      style: text.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text('Drag to reorder', style: text.labelSmall),
                ],
              ),
            ),
            Expanded(
              child: queue.isEmpty
                  ? Center(
                      child: Text('Queue is empty', style: text.bodyMedium),
                    )
                  : ReorderableListView.builder(
                      scrollController: scrollController,
                      buildDefaultDragHandles: false,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: queue.length,
                      onReorderItem: (oldIdx, newIdx) {
                        HapticFeedback.selectionClick();
                        ref
                            .read(audioPlayerProvider.notifier)
                            .reorderQueue(oldIdx, newIdx);
                      },
                      itemBuilder: (context, index) {
                        final item = queue[index];
                        final isCurrent = index == currentIndex;

                        return Padding(
                          key: ValueKey('q_${item.id}_$index'),
                          padding: EdgeInsets.only(
                            bottom: index < queue.length - 1 ? 3 : 0,
                          ),
                          child: Material(
                            color: isCurrent
                                ? scheme.primaryContainer.withValues(alpha: 0.5)
                                : scheme.surfaceContainer,
                            borderRadius:
                                expressiveGroupRadius(index, queue.length),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(audioPlayerProvider.notifier)
                                    .playList(queue, startIndex: index);
                              },
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  10,
                                  8,
                                  10,
                                ),
                                child: Row(
                                  children: [
                                    MediaArtwork(
                                      url: item.thumbnailUrl,
                                      contentType: item.contentType,
                                      seed: item.accentSeed,
                                      width: 46,
                                      height: 46,
                                      borderRadius: 12,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.titleSmall?.copyWith(
                                              color: isCurrent
                                                  ? scheme.primary
                                                  : c.inkPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${item.channel} · ${OndaFormatters.durationSeconds(item.durationSeconds)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.labelSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!isCurrent)
                                      IconButton(
                                        tooltip: 'Remove',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          ref
                                              .read(
                                                audioPlayerProvider.notifier,
                                              )
                                              .removeFromQueue(index);
                                        },
                                        icon: Icon(
                                          LucideIcons.x,
                                          size: 16,
                                          color: c.inkMuted,
                                        ),
                                      ),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: Icon(
                                          LucideIcons.gripVertical,
                                          size: 18,
                                          color: c.inkMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
