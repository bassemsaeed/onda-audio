import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/media_row_tile.dart';
import 'channel_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(searchQueryProvider));
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    HapticFeedback.selectionClick();
    _controller.text = trimmed;
    _focusNode.unfocus();

    if (isYoutubePlaylistUrl(trimmed)) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Importing YouTube playlist…')),
      );
      try {
        final imported =
            await ref.read(mediaRepositoryProvider).importPlaylist(trimmed);
        if (!mounted) return;
        final created = ref.read(mediaListsProvider.notifier).createList(
              name: imported.name,
              accentType: imported.items.isNotEmpty
                  ? imported.items.first.contentType
                  : ContentType.podcast,
            );
        ref.read(mediaListsProvider.notifier).replaceAll([
          created.copyWith(items: imported.items),
          ...ref.read(mediaListsProvider).where((l) => l.id != created.id),
        ]);
        _controller.clear();
        ref.read(activeTabProvider.notifier).setTab(2);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Imported "${imported.name}" (${imported.items.length} tracks)',
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        messenger?.showSnackBar(
          SnackBar(content: Text('Playlist import failed: $e')),
        );
      }
      return;
    }

    if (isYoutubeVideoUrl(trimmed)) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Opening YouTube audio…')),
      );
      try {
        final item =
            await ref.read(mediaRepositoryProvider).fetchVideoItem(trimmed);
        if (!mounted) return;
        await ref.read(audioPlayerProvider.notifier).playLiveAudio(item);
      } catch (e) {
        if (!mounted) return;
        messenger?.showSnackBar(
          SnackBar(content: Text('Could not open video: $e')),
        );
      }
      return;
    }

    ref.read(recentSearchesProvider.notifier).add(trimmed);
    ref.read(searchQueryProvider.notifier).setQuery(trimmed);
  }

  void _clear() {
    HapticFeedback.selectionClick();
    _controller.clear();
    ref.read(searchQueryProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final mode = ref.watch(searchModeProvider);
    final query = ref.watch(searchQueryProvider);
    final filter = ref.watch(searchFilterProvider);
    final recent = ref.watch(recentSearchesProvider);
    final videoResults = ref.watch(searchResultsProvider);
    final channelResults = ref.watch(channelSearchResultsProvider);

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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text('Search YouTube', style: text.headlineMedium),
                    ),
                    const SizedBox(height: 14),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        return SearchBar(
                          controller: _controller,
                          focusNode: _focusNode,
                          hintText: mode == SearchMode.channels
                              ? 'Search YouTube channels...'
                              : 'Lectures, podcasts, videos...',
                          leading: Icon(
                            LucideIcons.search,
                            size: 20,
                            color: c.inkSecondary,
                          ),
                          trailing: [
                            if (value.text.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear',
                                onPressed: _clear,
                                icon: Icon(
                                  LucideIcons.x,
                                  size: 18,
                                  color: c.inkSecondary,
                                ),
                              ),
                          ],
                          onSubmitted: _submit,
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<SearchMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: SearchMode.videos,
                            icon: Icon(LucideIcons.play, size: 16),
                            label: Text('Videos'),
                          ),
                          ButtonSegment(
                            value: SearchMode.channels,
                            icon: Icon(LucideIcons.users, size: 16),
                            label: Text('Channels'),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (set) {
                          HapticFeedback.selectionClick();
                          ref
                              .read(searchModeProvider.notifier)
                              .select(set.first);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (mode == SearchMode.videos)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 48,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: filter == null,
                        showCheckmark: false,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          ref.read(searchFilterProvider.notifier).select(null);
                        },
                      ),
                      ...ContentType.values.map(
                        (type) => Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: FilterChip(
                            label: Text(type.label),
                            selected: filter == type,
                            showCheckmark: false,
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(searchFilterProvider.notifier)
                                  .select(type);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 8)),

            if (query.trim().isEmpty) ...[
              if (recent.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                    child: Row(
                      children: [
                        Text('Recent', style: text.titleLarge),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref
                                .read(recentSearchesProvider.notifier)
                                .clearAll();
                          },
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: recent
                          .map(
                            (term) => InputChip(
                              avatar: Icon(
                                LucideIcons.history,
                                size: 15,
                                color: c.inkMuted,
                              ),
                              label: Text(term),
                              onPressed: () => _submit(term),
                              onDeleted: () => ref
                                  .read(recentSearchesProvider.notifier)
                                  .remove(term),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                ),
              ] else
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          mode == SearchMode.channels
                              ? LucideIcons.users
                              : LucideIcons.search,
                          size: 34,
                          color: c.inkMuted,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          mode == SearchMode.channels
                              ? 'Find any YouTube channel'
                              : 'Search YouTube live',
                          style: text.titleMedium?.copyWith(color: c.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ),
            ] else if (mode == SearchMode.channels) ...[
              ...switch (channelResults) {
                AsyncLoading() => const [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: LoadingIndicator.contained()),
                    ),
                  ],
                AsyncError(:final error) => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _SearchErrorState(
                        message: error.toString(),
                        onRetry: () => ref
                            .read(channelSearchResultsProvider.notifier)
                            .retry(),
                      ),
                    ),
                  ],
                AsyncData(:final value) when value.isEmpty => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          'No channels for "$query"',
                          style: text.titleMedium,
                        ),
                      ),
                    ),
                  ],
                AsyncData(:final value) => [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                        child: Text(
                          '${value.length} channels',
                          style: text.labelMedium,
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: value.length,
                      itemBuilder: (context, index) => _ChannelRowTile(
                        channel: value[index],
                        index: index,
                        count: value.length,
                      ),
                    ),
                  ],
              },
            ] else ...[
              ...switch (videoResults) {
                AsyncLoading() => const [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: LoadingIndicator.contained()),
                    ),
                  ],
                AsyncError(:final error) => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _SearchErrorState(
                        message: error.toString(),
                        onRetry: () =>
                            ref.read(searchResultsProvider.notifier).retry(),
                      ),
                    ),
                  ],
                AsyncData(:final value) when value.isEmpty => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.searchX,
                              size: 34,
                              color: c.inkMuted,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No matches for "$query"',
                              style: text.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            FilledButton.tonal(
                              onPressed: _clear,
                              child: const Text('Clear Search'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                AsyncData(:final value) => [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                        child: Text(
                          '${value.length} results',
                          style: text.labelMedium,
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: value.length,
                      itemBuilder: (context, index) => MediaRowTile(
                        item: value[index],
                        index: index,
                        count: value.length,
                      ),
                    ),
                  ],
              },
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }
}

class _ChannelRowTile extends StatelessWidget {
  const _ChannelRowTile({
    required this.channel,
    required this.index,
    required this.count,
  });

  final ChannelItem channel;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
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
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ChannelScreen(channel: channel),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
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
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              channel.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleMedium,
                            ),
                          ),
                          if (channel.verified) ...[
                            const SizedBox(width: 5),
                            Icon(
                              LucideIcons.badgeCheck,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        channel.subscriberCount > 0
                            ? '${OndaFormatters.compactViews(channel.subscriberCount)} subscribers'
                            : 'YouTube Channel',
                        style: text.labelMedium,
                      ),
                      if (channel.description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          channel.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  LucideIcons.chevronRight,
                  size: 18,
                  color: c.inkMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchErrorState extends StatelessWidget {
  const _SearchErrorState({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.circleAlert, size: 34, color: c.destructive),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
            const SizedBox(height: 14),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
