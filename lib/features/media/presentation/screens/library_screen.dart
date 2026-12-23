import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';

/// Personal Library tab in Material 3 Expressive style:
/// tonal pinned bento grid, working cross-track bookmarks, and grouped lists.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final lists = ref.watch(mediaListsProvider);
    final bookmarks = ref.watch(bookmarksProvider);

    final pinned = lists.where((l) => l.pinned).toList(growable: false);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 18),
                child: Row(
                  children: [
                    Text('Library', style: text.headlineMedium),
                    const Spacer(),
                    FilledButton.tonalIcon(
                      onPressed: () => _showCreateListSheet(context),
                      icon: const Icon(LucideIcons.plus, size: 17),
                      label: const Text('New List'),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Settings',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      },
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
                        foregroundColor: c.inkPrimary,
                      ),
                      icon: const Icon(LucideIcons.settings, size: 19),
                    ),
                  ],
                ),
              ),
            ),

            // Pinned Lists Tonal Bento Grid
            if (pinned.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text('Pinned', style: text.titleLarge),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.18,
                  ),
                  itemCount: pinned.length,
                  itemBuilder: (context, index) =>
                      _PinnedListCard(list: pinned[index]),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 26)),
            ],

            // Pinned Moments Bookmarks Rail (works for live-searched tracks too!)
            if (bookmarks.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text('Moments', style: text.titleLarge),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 82,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: bookmarks.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) =>
                        _BookmarkCard(bookmark: bookmarks[index]),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 26)),
            ],

            // Grouped All Lists Section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Row(
                  children: [
                    Text('All lists', style: text.titleLarge),
                    const Spacer(),
                    Text('${lists.length}', style: text.labelMedium),
                  ],
                ),
              ),
            ),
            if (lists.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.listMusic, size: 36, color: c.inkMuted),
                      const SizedBox(height: 12),
                      Text('No lists yet', style: text.titleMedium),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: () => _showCreateListSheet(context),
                        child: const Text('Create List'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: lists.length,
                itemBuilder: (context, index) => _ListRowTile(
                  list: lists[index],
                  index: index,
                  count: lists.length,
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  void _showCreateListSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CreateListSheet(),
    );
  }
}

class _PinnedListCard extends ConsumerWidget {
  const _PinnedListCard({required this.list});

  final MediaList list;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final (tint, container, _) =
        ExpressiveTypeEmblem.styleFor(list.accentType, c);

    return Material(
      color: container.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openListDetail(context, list.id),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExpressiveTypeEmblem(
                    type: list.accentType,
                    size: 40,
                    iconSize: 17,
                  ),
                  const Spacer(),
                  if (list.items.isNotEmpty)
                    ExpressivePlayButton(
                      isPlaying: false,
                      size: 38,
                      backgroundColor: tint,
                      foregroundColor: c.canvas,
                      onTap: () => ref
                          .read(audioPlayerProvider.notifier)
                          .playList(list.items),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                list.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium,
              ),
              const SizedBox(height: 3),
              Text(
                '${list.items.length} tracks · ${OndaFormatters.durationSeconds(list.totalDurationSeconds)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.labelSmall?.copyWith(color: tint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookmarkCard extends ConsumerWidget {
  const _BookmarkCard({required this.bookmark});

  final AudioBookmark bookmark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return SizedBox(
      width: 196,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            HapticFeedback.lightImpact();
            final targetTrack = bookmark.track;
            final notifier = ref.read(audioPlayerProvider.notifier);
            if (targetTrack != null) {
              if (ref.read(audioPlayerProvider).currentItem?.id !=
                  targetTrack.id) {
                await notifier.playLiveAudio(
                  targetTrack,
                  startAt: bookmark.position,
                );
              } else {
                await notifier.seekTo(bookmark.position);
              }
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.bookmark,
                            size: 13,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            OndaFormatters.duration(bookmark.position),
                            style: text.labelMedium?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        bookmark.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete bookmark',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref
                        .read(bookmarksProvider.notifier)
                        .deleteBookmark(bookmark.id);
                  },
                  icon: Icon(
                    LucideIcons.x,
                    size: 15,
                    color: c.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListRowTile extends ConsumerWidget {
  const _ListRowTile({
    required this.list,
    required this.index,
    required this.count,
  });

  final MediaList list;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, index < count - 1 ? 3 : 0),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: expressiveGroupRadius(index, count),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openListDetail(context, list.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
            child: Row(
              children: [
                if (list.items.isNotEmpty)
                  MediaArtwork(
                    url: list.items.first.thumbnailUrl,
                    contentType: list.accentType,
                    seed: list.name.hashCode.abs(),
                    width: 54,
                    height: 54,
                    borderRadius: 16,
                  )
                else
                  ExpressiveTypeEmblem(
                    type: list.accentType,
                    size: 54,
                    iconSize: 22,
                  ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        list.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          ContentTypePill(
                            type: list.accentType,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${list.items.length} tracks · ${OndaFormatters.durationSeconds(list.totalDurationSeconds)}',
                            style: text.labelSmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Play List',
                  onPressed: list.items.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          ref
                              .read(audioPlayerProvider.notifier)
                              .playList(list.items);
                        },
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHigh,
                    foregroundColor: scheme.primary,
                  ),
                  icon: Icon(
                    LucideIcons.play,
                    size: 18,
                    color: list.items.isEmpty ? c.inkMuted : scheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _openListDetail(BuildContext context, String listId) {
  HapticFeedback.lightImpact();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ListDetailSheet(listId: listId),
  );
}

class _ListDetailSheet extends ConsumerWidget {
  const _ListDetailSheet({required this.listId});

  final String listId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final list = ref
        .watch(mediaListsProvider)
        .where((l) => l.id == listId)
        .firstOrNull;

    if (list == null) return const SizedBox.shrink();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 14, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(list.name, style: text.headlineSmall),
                        const SizedBox(height: 3),
                        Text(
                          '${list.items.length} tracks · ${OndaFormatters.durationSeconds(list.totalDurationSeconds)}',
                          style: text.labelMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: list.pinned ? 'Unpin' : 'Pin',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(mediaListsProvider.notifier)
                          .togglePin(list.id);
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: list.pinned
                          ? scheme.primaryContainer
                          : scheme.surfaceContainer,
                      foregroundColor: list.pinned
                          ? scheme.onPrimaryContainer
                          : c.inkMuted,
                    ),
                    icon: const Icon(LucideIcons.pin, size: 18),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'Delete List',
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref
                          .read(mediaListsProvider.notifier)
                          .deleteList(list.id);
                      Navigator.of(context).pop();
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: c.destructiveSoft,
                      foregroundColor: c.destructive,
                    ),
                    icon: const Icon(LucideIcons.trash2, size: 18),
                  ),
                ],
              ),
            ),
            if (list.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref
                          .read(audioPlayerProvider.notifier)
                          .playList(list.items);
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(LucideIcons.play, size: 18),
                    label: const Text('Play All Audio'),
                  ),
                ),
              ),
            Expanded(
              child: list.items.isEmpty
                  ? Center(child: Text('Empty list', style: text.bodyMedium))
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: list.items.length,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemBuilder: (context, index) {
                        final item = list.items[index];
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: index < list.items.length - 1 ? 3 : 0,
                          ),
                          child: Material(
                            color: scheme.surfaceContainer,
                            borderRadius:
                                expressiveGroupRadius(index, list.items.length),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(audioPlayerProvider.notifier)
                                    .playList(list.items, startIndex: index);
                                Navigator.of(context).pop();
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
                                      width: 48,
                                      height: 48,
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
                                            style: text.titleSmall,
                                          ),
                                          Text(
                                            '${item.channel} · ${OndaFormatters.durationSeconds(item.durationSeconds)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: text.labelSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove from list',
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(mediaListsProvider.notifier)
                                            .removeItemFromList(
                                              list.id,
                                              item.id,
                                            );
                                      },
                                      icon: Icon(
                                        LucideIcons.minusCircle,
                                        size: 18,
                                        color: c.inkMuted,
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

class _CreateListSheet extends ConsumerStatefulWidget {
  const _CreateListSheet();

  @override
  ConsumerState<_CreateListSheet> createState() => _CreateListSheetState();
}

class _CreateListSheetState extends ConsumerState<_CreateListSheet> {
  final TextEditingController _controller = TextEditingController();
  ContentType _type = ContentType.lecture;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    HapticFeedback.mediumImpact();
    ref
        .read(mediaListsProvider.notifier)
        .createList(name: name, accentType: _type);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New List', style: text.titleLarge),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            style: text.bodyLarge,
            cursorColor: scheme.primary,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'Weekend Study, Gym Mix...',
              filled: true,
              fillColor: scheme.surfaceContainer,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: ContentType.values.map((t) {
              final selected = t == _type;
              final tint = ContentTypePill.tintFor(t, c);
              final container = ContentTypePill.containerFor(t, c);
              return ChoiceChip(
                label: Text(t.label),
                selected: selected,
                selectedColor: container,
                labelStyle: text.labelMedium?.copyWith(
                  color: selected ? tint : c.inkSecondary,
                ),
                onSelected: (_) => setState(() => _type = t),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _submit,
              child: const Text('Create List'),
            ),
          ),
        ],
      ),
    );
  }
}
