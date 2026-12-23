import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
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
            const SizedBox(height: 12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Text('Up Next', style: text.titleLarge),
                  const SizedBox(width: 8),
                  Text('${queue.length}', style: text.labelMedium),
                  const Spacer(),
                  Text('Drag to reorder', style: text.labelSmall),
                ],
              ),
            ),
            Divider(height: 1, color: c.border),
            Expanded(
              child: queue.isEmpty
                  ? Center(
                      child: Text('Queue is empty', style: text.bodyMedium),
                    )
                  : ReorderableListView.builder(
                      scrollController: scrollController,
                      buildDefaultDragHandles: false,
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

                        return Container(
                          key: ValueKey('q_${item.id}_$index'),
                          color: isCurrent
                              ? c.accentSoft.withValues(alpha: 0.5)
                              : Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(audioPlayerProvider.notifier)
                                  .playList(queue, startIndex: index);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  MediaArtwork(
                                    url: item.thumbnailUrl,
                                    contentType: item.contentType,
                                    seed: item.accentSeed,
                                    width: 44,
                                    height: 44,
                                    borderRadius: 9,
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
                                                ? c.accent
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
                                            .read(audioPlayerProvider.notifier)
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
