import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../../settings/domain/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import 'channel_screen.dart';
import 'following_feed_screen.dart';

/// Personal Library tab in Material 3 Expressive style:
/// instant search across lists/history/channels/moments+notes, unified
/// following feed, tonal pinned bento grid, and grouped lists.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final allLists = ref.watch(mediaListsProvider);
    final allBookmarks = ref.watch(bookmarksProvider);
    final allHistory = ref.watch(watchHistoryProvider);
    final allFollowed = ref.watch(followedChannelsProvider);
    final batch = ref.watch(listBatchProvider);

    final q = _query.trim().toLowerCase();
    final lists = q.isEmpty
        ? allLists
        : allLists
            .where(
              (l) =>
                  l.name.toLowerCase().contains(q) ||
                  l.items.any(
                    (it) =>
                        it.title.toLowerCase().contains(q) ||
                        it.channel.toLowerCase().contains(q),
                  ),
            )
            .toList(growable: false);
    final bookmarks = q.isEmpty
        ? allBookmarks
        : allBookmarks
            .where(
              (b) =>
                  b.label.toLowerCase().contains(q) ||
                  b.note.toLowerCase().contains(q) ||
                  (b.track?.title.toLowerCase().contains(q) ?? false),
            )
            .toList(growable: false);
    final history = q.isEmpty
        ? allHistory
        : allHistory
            .where(
              (h) =>
                  h.item.title.toLowerCase().contains(q) ||
                  h.item.channel.toLowerCase().contains(q),
            )
            .toList(growable: false);
    final followed = q.isEmpty
        ? allFollowed
        : allFollowed
            .where((ch) => ch.name.toLowerCase().contains(q))
            .toList(growable: false);

    final pinned = lists.where((l) => l.pinned).toList(growable: false);
    final hasAnyLibraryContent = allLists.isNotEmpty ||
        allBookmarks.isNotEmpty ||
        allHistory.isNotEmpty ||
        allFollowed.isNotEmpty;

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
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
                child: Row(
                  children: [
                    Text('Library', style: text.headlineMedium),
                    const Spacer(),
                    IconButton.filledTonal(
                      tooltip: 'Import Playlist URL',
                      onPressed: () => _showImportPlaylistSheet(context),
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.surfaceContainer,
                        foregroundColor: c.inkPrimary,
                      ),
                      icon: const Icon(LucideIcons.link, size: 18),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      onPressed: () => _showCreateListSheet(context),
                      icon: const Icon(LucideIcons.plus, size: 17),
                      label: const Text('New List'),
                    ),
                    const SizedBox(width: 6),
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
                        backgroundColor: scheme.surfaceContainer,
                        foregroundColor: c.inkPrimary,
                      ),
                      icon: const Icon(LucideIcons.settings, size: 19),
                    ),
                  ],
                ),
              ),
            ),

            // Library Search Bar (shown once user has saved content)
            if (hasAnyLibraryContent)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (val) => setState(() => _query = val),
                    decoration: InputDecoration(
                      hintText: 'Filter lists, history, notes…',
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear filter',
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(LucideIcons.x, size: 16),
                            )
                          : null,
                      isDense: true,
                      filled: true,
                      fillColor: scheme.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),

            // Active / Recent Full-List Folder Download Banner
            if (batch != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  child: _ListBatchBanner(batch: batch),
                ),
              ),

            // Locally Followed Channels Rail
            if (followed.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                  child: Row(
                    children: [
                      Text('Following', style: text.titleLarge),
                      const SizedBox(width: 8),
                      Text('${followed.length}', style: text.labelMedium),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const FollowingFeedScreen(),
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.rss, size: 14),
                        label: const Text('Feed'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 92,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: followed.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) =>
                        _FollowedChannelChip(channel: followed[index]),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 22)),
            ],

            // Watch / Listening History Rail
            if (history.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                  child: Row(
                    children: [
                      Text('History', style: text.titleLarge),
                      const SizedBox(width: 8),
                      Text('${history.length}', style: text.labelMedium),
                      const Spacer(),
                      TextButton(
                        onPressed: () => _confirmClearHistory(context, ref),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 112,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: history.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) =>
                        _HistoryCard(entry: history[index]),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 26)),
            ],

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

            // Pinned Moments Bookmarks Rail (with Notes + Markdown Export!)
            if (bookmarks.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
                  child: Row(
                    children: [
                      Text('Moments', style: text.titleLarge),
                      const SizedBox(width: 8),
                      Text('${bookmarks.length}', style: text.labelMedium),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          HapticFeedback.selectionClick();
                          final md = ref
                              .read(bookmarksProvider.notifier)
                              .exportBookmarksMarkdown();
                          await Clipboard.setData(ClipboardData(text: md));
                          final saved = await ref
                              .read(nativeBridgeProvider)
                              .saveSubtitleFile(
                                baseFileName: 'onda_moments_notes',
                                content: md,
                                extension: 'txt',
                                category: 'notes',
                              );
                          if (!context.mounted) return;
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(
                              content: Text(
                                saved != null
                                    ? 'Notes copied & saved to disk'
                                    : 'Notes copied (Markdown)',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.copy, size: 13),
                        label: const Text('Export'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 98,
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
                      Text(
                        q.isNotEmpty ? 'No matching lists' : 'No lists yet',
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      if (q.isEmpty)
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

  void _showImportPlaylistSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ImportPlaylistSheet(),
    );
  }

  Future<void> _confirmClearHistory(BuildContext context, WidgetRef ref) async {
    HapticFeedback.lightImpact();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear history?'),
        content: const Text(
          'Your saved lists and downloads will not be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ref.read(watchHistoryProvider.notifier).clearAll();
    }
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
          onLongPress: () => _editNote(context, ref),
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
                      const SizedBox(height: 4),
                      Text(
                        bookmark.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                      if (bookmark.note.isNotEmpty)
                        Text(
                          bookmark.note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall?.copyWith(color: c.inkMuted),
                        ),
                    ],
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit note',
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(28, 28),
                        fixedSize: const Size(28, 28),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: () => _editNote(context, ref),
                      icon: Icon(
                        LucideIcons.pencil,
                        size: 13,
                        color: c.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    IconButton(
                      tooltip: 'Delete bookmark',
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        minimumSize: const Size(28, 28),
                        fixedSize: const Size(28, 28),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(bookmarksProvider.notifier)
                            .deleteBookmark(bookmark.id);
                      },
                      icon: Icon(
                        LucideIcons.x,
                        size: 14,
                        color: c.inkMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editNote(BuildContext context, WidgetRef ref) async {
    final labelCtrl = TextEditingController(text: bookmark.label);
    final noteCtrl = TextEditingController(text: bookmark.note);
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Edit Moment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Label'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (saved == true) {
        ref.read(bookmarksProvider.notifier).updateBookmarkNote(
              bookmark.id,
              label: labelCtrl.text,
              note: noteCtrl.text,
            );
      }
    } finally {
      labelCtrl.dispose();
      noteCtrl.dispose();
    }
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
                    tooltip: 'Rename List',
                    onPressed: () => _showRenameListDialog(context, ref, list),
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainer,
                      foregroundColor: c.inkMuted,
                    ),
                    icon: const Icon(LucideIcons.pencil, size: 17),
                  ),
                  const SizedBox(width: 6),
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
                    onPressed: () => _confirmDeleteList(context, ref, list),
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
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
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
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 50,
                      child: FilledButton.tonalIcon(
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (_) => _DownloadListSheet(list: list),
                          );
                        },
                        icon: const Icon(LucideIcons.folderDown, size: 18),
                        label: const Text('Folder'),
                      ),
                    ),
                  ],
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

Future<void> _showRenameListDialog(
  BuildContext context,
  WidgetRef ref,
  MediaList list,
) async {
  HapticFeedback.lightImpact();
  final controller = TextEditingController(text: list.name);
  final nextName = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Rename list'),
      content: TextField(
        controller: controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (v) => Navigator.of(ctx).pop(v),
        decoration: const InputDecoration(hintText: 'List name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(controller.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (nextName != null && nextName.trim().isNotEmpty) {
    ref.read(mediaListsProvider.notifier).renameList(list.id, nextName);
  }
}

Future<void> _confirmDeleteList(
  BuildContext context,
  WidgetRef ref,
  MediaList list,
) async {
  HapticFeedback.mediumImpact();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Delete "${list.name}"?'),
      content: Text(
        list.items.isEmpty
            ? 'This empty list will be removed.'
            : 'Removes this list from Library (${list.items.length} tracks). Downloaded files stay safe in Vault.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final listsNotifier = ref.read(mediaListsProvider.notifier);
  final messenger = ScaffoldMessenger.maybeOf(context);
  listsNotifier.deleteList(list.id);
  Navigator.of(context).pop();
  messenger?.showSnackBar(
    SnackBar(
      content: Text('Deleted "${list.name}"'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () => listsNotifier.restoreList(list),
      ),
    ),
  );
}

class _ListBatchBanner extends ConsumerWidget {
  const _ListBatchBanner({required this.batch});

  final ListBatchProgress batch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final savedCount = batch.completed + batch.skipped;
    final subtitle = batch.failed > 0
        ? '$savedCount / ${batch.total} saved · ${batch.failed} failed'
        : '$savedCount / ${batch.total} saved';

    return Material(
      color: scheme.secondaryContainer.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  batch.isRunning
                      ? LucideIcons.folderDown
                      : (batch.cancelled
                          ? LucideIcons.circleStop
                          : LucideIcons.folderCheck),
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    batch.listName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                if (batch.isRunning)
                  TextButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      ref.read(downloadsProvider.notifier).cancelListBatch();
                    },
                    child: const Text('Cancel'),
                  )
                else
                  IconButton(
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        ref.read(listBatchProvider.notifier).clear(),
                    icon: Icon(
                      LucideIcons.x,
                      size: 16,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: batch.isRunning ? batch.progress : 1.0,
                minHeight: 6,
                backgroundColor: c.canvas.withValues(alpha: 0.25),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$subtitle · ${batch.targetFolder}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              batch.currentTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(
                color: scheme.onSecondaryContainer.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({required this.entry});

  final HistoryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return SizedBox(
      width: 248,
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(audioPlayerProvider.notifier).playLiveAudio(
                  entry.item,
                  startAt: entry.positionSeconds > 0
                      ? Duration(seconds: entry.positionSeconds)
                      : null,
                );
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      MediaArtwork(
                        url: entry.item.thumbnailUrl,
                        contentType: entry.item.contentType,
                        seed: entry.item.accentSeed,
                        width: 56,
                        height: 56,
                        borderRadius: 14,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              entry.item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${entry.item.channel} · ${_formatRelativeTime(entry.playedAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove from history',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(watchHistoryProvider.notifier)
                              .remove(entry.item.id);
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
                if (entry.progress > 0.01) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: entry.progress,
                        minHeight: 3,
                        backgroundColor: scheme.surfaceContainerHighest,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DownloadListSheet extends ConsumerStatefulWidget {
  const _DownloadListSheet({required this.list});

  final MediaList list;

  @override
  ConsumerState<_DownloadListSheet> createState() => _DownloadListSheetState();
}

class _DownloadListSheetState extends ConsumerState<_DownloadListSheet> {
  late DownloadFormat _format;
  late AudioQualityPref _audioQuality;
  late VideoQualityPref _videoQuality;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _format = settings.defaultDownloadFormat;
    _audioQuality = settings.defaultAudioQuality;
    _videoQuality = settings.defaultVideoQuality;
  }

  int _estimateBytes(List<MediaItem> items) {
    final bytesPerSecond = switch (_format) {
      DownloadFormat.audio => switch (_audioQuality) {
          AudioQualityPref.highest => 20 * 1024,
          AudioQualityPref.balanced => 16 * 1024,
          AudioQualityPref.voiceSaver => 8 * 1024,
        },
      DownloadFormat.video => switch (_videoQuality) {
          VideoQualityPref.p1080 => 250 * 1024,
          VideoQualityPref.p720 => 125 * 1024,
          VideoQualityPref.p360 => 52 * 1024,
        },
    };
    var total = 0;
    for (final item in items) {
      total += item.durationSeconds.clamp(60, 36000) * bytesPerSecond;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final folderName =
        widget.list.name.trim().isEmpty ? 'playlist' : widget.list.name.trim();

    final seen = <String>{};
    final uniqueItems = <MediaItem>[];
    for (final item in widget.list.items) {
      if (item.id.trim().isEmpty || !seen.add(item.id)) continue;
      uniqueItems.add(item);
    }

    final liveCount = uniqueItems.where((i) => i.isLive).length;
    final downloads = ref.watch(downloadsProvider);
    final completedIds = downloads
        .where((t) =>
            t.format == _format &&
            t.folderName == folderName &&
            switch (t.status) {
              DownloadCompleted(:final localPath) => localPath.isNotEmpty,
              _ => false,
            })
        .map((t) => t.item.id)
        .toSet();
    final alreadyDoneCount =
        uniqueItems.where((i) => completedIds.contains(i.id)).length;
    final pendingItems = uniqueItems
        .where((i) => !i.isLive && !completedIds.contains(i.id))
        .toList(growable: false);
    final estimatedBytes = _estimateBytes(pendingItems);

    final telemetry = ref.watch(storageTelemetryProvider).value;
    final freeBytes = telemetry?.freeBytes ?? 0;
    final lowSpace = freeBytes > 0 && estimatedBytes > freeBytes;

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
          Text('Download list as folder', style: text.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Downloads/Onda/lists/$folderName',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(color: scheme.primary),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<DownloadFormat>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: DownloadFormat.audio,
                  icon: Icon(LucideIcons.headphones, size: 16),
                  label: Text('Audio'),
                ),
                ButtonSegment(
                  value: DownloadFormat.video,
                  icon: Icon(LucideIcons.video, size: 16),
                  label: Text('Video'),
                ),
              ],
              selected: {_format},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                setState(() => _format = s.first);
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_format == DownloadFormat.audio)
            Wrap(
              spacing: 8,
              children: AudioQualityPref.values.map((q) {
                return ChoiceChip(
                  label: Text(q.label),
                  selected: _audioQuality == q,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _audioQuality = q);
                  },
                );
              }).toList(growable: false),
            )
          else
            Wrap(
              spacing: 8,
              children: VideoQualityPref.values.map((q) {
                return ChoiceChip(
                  label: Text(q.label),
                  selected: _videoQuality == q,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _videoQuality = q);
                  },
                );
              }).toList(growable: false),
            ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${uniqueItems.length} tracks · ~${OndaFormatters.bytes(estimatedBytes)}',
                  style: text.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (alreadyDoneCount > 0) '$alreadyDoneCount already saved (skip)',
                    if (liveCount > 0) '$liveCount live (skip)',
                    'Saves numbered files + .m3u playlist',
                  ].join(' · '),
                  style: text.labelSmall,
                ),
                if (freeBytes > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    lowSpace
                        ? 'Low space: ${OndaFormatters.bytes(freeBytes)} free'
                        : '${OndaFormatters.bytes(freeBytes)} free on device',
                    style: text.labelSmall?.copyWith(
                      color: lowSpace ? c.destructive : c.inkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: pendingItems.isEmpty
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      ref.read(downloadsProvider.notifier).downloadListAsFolder(
                            list: widget.list,
                            format: _format,
                            audioQuality: _audioQuality,
                            videoQuality: _videoQuality,
                          );
                      final nav = Navigator.of(context);
                      nav.pop();
                      if (nav.canPop()) nav.pop();
                    },
              icon: const Icon(LucideIcons.folderDown, size: 18),
              label: Text(
                pendingItems.isEmpty
                    ? 'Already Downloaded'
                    : 'Download ${pendingItems.length} Tracks',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatRelativeTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${time.day}/${time.month}';
}

class _FollowedChannelChip extends StatelessWidget {
  const _FollowedChannelChip({required this.channel});

  final ChannelItem channel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return SizedBox(
      width: 72,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChannelScreen(channel: channel),
            ),
          );
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: scheme.surfaceContainerHigh,
              backgroundImage: channel.avatarUrl.startsWith('http')
                  ? CachedNetworkImageProvider(channel.avatarUrl)
                  : null,
              child: channel.avatarUrl.startsWith('http')
                  ? null
                  : Text(
                      channel.name.isNotEmpty
                          ? channel.name[0].toUpperCase()
                          : 'C',
                      style: text.titleMedium,
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              channel.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: text.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportPlaylistSheet extends ConsumerStatefulWidget {
  const _ImportPlaylistSheet();

  @override
  ConsumerState<_ImportPlaylistSheet> createState() =>
      _ImportPlaylistSheetState();
}

class _ImportPlaylistSheetState extends ConsumerState<_ImportPlaylistSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty || _loading) return;
    if (!isYoutubePlaylistUrl(raw)) {
      setState(() => _error = 'Paste a YouTube playlist URL or ID (PL...)');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final imported =
          await ref.read(mediaRepositoryProvider).importPlaylist(raw);
      if (!mounted) return;
      final listsNotifier = ref.read(mediaListsProvider.notifier);
      final created = listsNotifier.createList(
        name: imported.name,
        accentType: imported.items.isNotEmpty
            ? imported.items.first.contentType
            : ContentType.podcast,
      );
      listsNotifier.replaceAll([
        created.copyWith(items: imported.items),
        ...ref.read(mediaListsProvider).where((l) => l.id != created.id),
      ]);
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Imported "${imported.name}" (${imported.items.length} tracks)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
          Text('Import YouTube Playlist', style: text.titleLarge),
          const SizedBox(height: 6),
          Text(
            'Up to 150 tracks, saved permanently as a list',
            style: text.labelSmall,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !_loading,
            style: text.bodyLarge,
            cursorColor: scheme.primary,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'https://youtube.com/playlist?list=PL...',
              filled: true,
              fillColor: scheme.surfaceContainer,
              errorText: _error,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: _loading ? null : _submit,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.download, size: 18),
              label: Text(_loading ? 'Importing…' : 'Import Playlist'),
            ),
          ),
        ],
      ),
    );
  }
}


