import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../data/curated_catalog.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';

/// Personal Library tab: custom playlists/lists & saved timestamped moments.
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Row(
                  children: [
                    Text('Library', style: text.headlineMedium),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: () => _showCreateListDialog(context, ref),
                      style: FilledButton.styleFrom(
                        backgroundColor: c.surfaceSubtle,
                        foregroundColor: c.inkPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                          side: BorderSide(color: c.border),
                        ),
                      ),
                      icon: Icon(LucideIcons.plus, size: 16, color: c.accent),
                      label: Text('New List', style: text.labelLarge),
                    ),
                  ],
                ),
              ),
            ),

            // Pinned Lists Bento Grid
            if (pinned.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text('PINNED', style: text.labelSmall),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.25,
                  ),
                  itemCount: pinned.length,
                  itemBuilder: (context, index) =>
                      _PinnedListCard(list: pinned[index]),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],

            // Saved Timestamped Moments
            if (bookmarks.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: Text('PINNED MOMENTS', style: text.labelSmall),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 76,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: bookmarks.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final bm = bookmarks[index];
                      return _BookmarkPillCard(bookmark: bm);
                    },
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],

            // All Lists Editorial Section
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Row(
                  children: [
                    Text('ALL LISTS', style: text.labelSmall),
                    const Spacer(),
                    Text('${lists.length}', style: text.labelSmall),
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
                      Icon(LucideIcons.listMusic, size: 32, color: c.inkMuted),
                      const SizedBox(height: 10),
                      Text('No lists yet', style: text.titleMedium),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () => _showCreateListDialog(context, ref),
                        child: const Text('Create First List'),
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
                  showDivider: index < lists.length - 1,
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 168)),
          ],
        ),
      ),
    );
  }

  void _showCreateListDialog(BuildContext context, WidgetRef ref) {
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
    final tint = ContentTypePill.tintFor(list.accentType, c);

    return GestureDetector(
      onTap: () => _openListDetail(context, list.id),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(LucideIcons.listMusic, size: 17, color: tint),
                ),
                const Spacer(),
                if (list.items.isNotEmpty)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      ref
                          .read(audioPlayerProvider.notifier)
                          .playList(list.items);
                    },
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: c.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.play,
                        size: 15,
                        color: c.canvas,
                      ),
                    ),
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
              style: text.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _BookmarkPillCard extends ConsumerWidget {
  const _BookmarkPillCard({required this.bookmark});

  final AudioBookmark bookmark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;

    return GestureDetector(
      onTap: () async {
        HapticFeedback.lightImpact();
        final item = CuratedCatalog.items
            .where((i) => i.id == bookmark.trackId)
            .firstOrNull;
        final notifier = ref.read(audioPlayerProvider.notifier);
        if (item != null &&
            ref.read(audioPlayerProvider).currentItem?.id != item.id) {
          await notifier.playLiveAudio(item);
        }
        await notifier.seekTo(bookmark.position);
      },
      child: Container(
        width: 174,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Icon(LucideIcons.bookmark, size: 13, color: c.accent),
                const SizedBox(width: 6),
                Text(
                  OndaFormatters.duration(bookmark.position),
                  style: text.labelMedium?.copyWith(color: c.accent),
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
    );
  }
}

class _ListRowTile extends ConsumerWidget {
  const _ListRowTile({
    required this.list,
    required this.showDivider,
  });

  final MediaList list;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final tint = ContentTypePill.tintFor(list.accentType, c);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => _openListDetail(context, list.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(
              children: [
                if (list.items.isNotEmpty)
                  MediaArtwork(
                    url: list.items.first.thumbnailUrl,
                    contentType: list.accentType,
                    seed: list.name.hashCode.abs(),
                    width: 54,
                    height: 54,
                    borderRadius: 12,
                  )
                else
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(LucideIcons.listMusic, size: 22, color: tint),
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
                      const SizedBox(height: 4),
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
                IconButton(
                  tooltip: 'Play List',
                  onPressed: list.items.isEmpty
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          ref
                              .read(audioPlayerProvider.notifier)
                              .playList(list.items);
                        },
                  icon: Icon(
                    LucideIcons.play,
                    size: 18,
                    color: list.items.isEmpty ? c.inkMuted : c.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 88,
            endIndent: 20,
            color: c.border.withValues(alpha: 0.7),
          ),
      ],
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
    final text = Theme.of(context).textTheme;
    final list = ref
        .watch(mediaListsProvider)
        .where((l) => l.id == listId)
        .firstOrNull;

    if (list == null) return const SizedBox.shrink();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.92,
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
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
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
                  IconButton(
                    tooltip: list.pinned ? 'Unpin' : 'Pin',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(mediaListsProvider.notifier)
                          .togglePin(list.id);
                    },
                    icon: Icon(
                      LucideIcons.pin,
                      size: 19,
                      color: list.pinned ? c.accent : c.inkMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete List',
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref
                          .read(mediaListsProvider.notifier)
                          .deleteList(list.id);
                      Navigator.of(context).pop();
                    },
                    icon: Icon(
                      LucideIcons.trash2,
                      size: 19,
                      color: c.destructive,
                    ),
                  ),
                ],
              ),
            ),
            if (list.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref
                          .read(audioPlayerProvider.notifier)
                          .playList(list.items);
                      Navigator.of(context).pop();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: c.accent,
                      foregroundColor: c.canvas,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(LucideIcons.play, size: 17),
                    label: Text(
                      'Play All Audio',
                      style: text.labelLarge?.copyWith(
                        color: c.canvas,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            Divider(height: 1, color: c.border),
            Expanded(
              child: list.items.isEmpty
                  ? Center(
                      child: Text('Empty list', style: text.bodyMedium),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      itemCount: list.items.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 76,
                        endIndent: 20,
                        color: c.border,
                      ),
                      itemBuilder: (context, index) {
                        final item = list.items[index];
                        return InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            ref
                                .read(audioPlayerProvider.notifier)
                                .playList(list.items, startIndex: index);
                            Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                MediaArtwork(
                                  url: item.thumbnailUrl,
                                  contentType: item.contentType,
                                  seed: item.accentSeed,
                                  width: 46,
                                  height: 46,
                                  borderRadius: 10,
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
                                        .removeItemFromList(list.id, item.id);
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
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New List', style: text.titleLarge),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: c.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: TextField(
              controller: _controller,
              autofocus: true,
              style: text.bodyLarge,
              cursorColor: c.accent,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'e.g. Weekend Study, Gym Mix...',
                hintStyle: text.bodyMedium?.copyWith(color: c.inkMuted),
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: ContentType.values.map((t) {
              final selected = t == _type;
              final tint = ContentTypePill.tintFor(t, c);
              return GestureDetector(
                onTap: () => setState(() => _type = t),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? tint.withValues(alpha: 0.16)
                        : c.surfaceSubtle,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: selected ? tint : c.border),
                  ),
                  child: Text(
                    t.label,
                    style: text.labelLarge?.copyWith(
                      color: selected ? tint : c.inkSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: c.accent,
                foregroundColor: c.canvas,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Create List',
                style: text.labelLarge?.copyWith(
                  color: c.canvas,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
