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
import '../widgets/download_config_sheet.dart';
import '../widgets/media_row_tile.dart';

class ListenScreen extends ConsumerWidget {
  const ListenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final selectedCategory = ref.watch(discoveryCategoryProvider);
    final feedAsync = ref.watch(discoveryFeedProvider);

    return Scaffold(
      body: RefreshIndicator(
        color: scheme.primary,
        backgroundColor: scheme.surfaceContainerHigh,
        onRefresh: () => ref.read(discoveryFeedProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              toolbarHeight: 68,
              backgroundColor: c.canvas,
              titleSpacing: 18,
              title: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: ShapeDecoration(
                      color: scheme.primaryContainer,
                      shape: MaterialShapeBorder(
                        shape: MaterialShapes.cookie7Sided,
                      ),
                    ),
                    child: Icon(
                      LucideIcons.audioLines,
                      size: 17,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Text('Onda', style: text.headlineMedium),
                ],
              ),
              actions: [
                IconButton.filledTonal(
                  tooltip: 'Search',
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    ref.read(activeTabProvider.notifier).setTab(1);
                  },
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainer,
                    foregroundColor: c.inkPrimary,
                  ),
                  icon: const Icon(LucideIcons.search, size: 19),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'Native Kotlin Stack',
                  onPressed: () => _showEngineSheet(context),
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainer,
                    foregroundColor: scheme.primary,
                  ),
                  icon: const Icon(LucideIcons.cpu, size: 19),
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
                const SizedBox(width: 14),
              ],
            ),

            // Category FilterChips
            SliverToBoxAdapter(
              child: _CategoryChipRail(
                selected: selectedCategory,
                onSelected: (type) {
                  HapticFeedback.selectionClick();
                  ref.read(discoveryCategoryProvider.notifier).select(type);
                },
              ),
            ),

            ...switch (feedAsync) {
              AsyncLoading() => const [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: LoadingIndicator.contained(),
                    ),
                  ),
                ],
              AsyncError() => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _FeedErrorState(
                      onRetry: () =>
                          ref.read(discoveryFeedProvider.notifier).refresh(),
                    ),
                  ),
                ],
              AsyncData(:final value) when value.isEmpty => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _FeedEmptyState(
                      onReset: () => ref
                          .read(discoveryCategoryProvider.notifier)
                          .select(null),
                    ),
                  ),
                ],
              AsyncData(:final value) => _buildPopulatedSlivers(
                  context,
                  ref,
                  value,
                ),
            },

            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPopulatedSlivers(
    BuildContext context,
    WidgetRef ref,
    List<MediaItem> items,
  ) {
    final text = Theme.of(context).textTheme;
    final heroItems = items.take(4).toList(growable: false);
    final resumeItems =
        items.where((i) => i.resumeProgress > 0.02).toList(growable: false);

    return [
      // Real Material 3 Expressive Weighted Hero Carousel
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
          child: SizedBox(
            height: 224,
            child: CarouselView.weighted(
              flexWeights: heroItems.length > 1 ? const [7, 2] : const [1],
              consumeMaxWeight: true,
              itemSnapping: true,
              padding: const EdgeInsets.only(right: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
              onTap: (index) {
                HapticFeedback.mediumImpact();
                ref
                    .read(audioPlayerProvider.notifier)
                    .playLiveAudio(heroItems[index]);
              },
              children: heroItems
                  .map((item) => _HeroCarouselCard(item: item))
                  .toList(growable: false),
            ),
          ),
        ),
      ),

      // 2x2 Expressive Organic Shape Mood / Mix Grid
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text('Instant mixes', style: text.titleLarge),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.count(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.15,
          children: ContentType.values.map((type) {
            final mixTracks = items
                .where((i) => i.contentType == type)
                .toList(growable: false);
            return _ExpressiveMixCard(
              type: type,
              tracks: mixTracks.isNotEmpty ? mixTracks : items,
            );
          }).toList(growable: false),
        ),
      ),

      const SliverToBoxAdapter(child: SizedBox(height: 26)),

      // Continue Listening Horizontal Rail
      if (resumeItems.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text('Jump back in', style: text.titleLarge),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 158,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: resumeItems.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) =>
                  _ResumeRailCard(item: resumeItems[index]),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 26)),
      ],

      // Grouped Material 3 Expressive Track List
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(
            children: [
              Text('Stream audio', style: text.titleLarge),
              const Spacer(),
              Text(
                '${items.length}',
                style: text.labelMedium,
              ),
            ],
          ),
        ),
      ),
      SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, index) => MediaRowTile(
          item: items[index],
          index: index,
          count: items.length,
        ),
      ),
    ];
  }

  void _showEngineSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _NativeEngineInfoSheet(),
    );
  }
}

class _CategoryChipRail extends StatelessWidget {
  const _CategoryChipRail({
    required this.selected,
    required this.onSelected,
  });

  final ContentType? selected;
  final ValueChanged<ContentType?> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = <ContentType?>[null, ...ContentType.values];
    return SizedBox(
      height: 50,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final type = options[index];
          final active = type == selected;
          return FilterChip(
            label: Text(type?.label ?? 'All'),
            selected: active,
            showCheckmark: false,
            onSelected: (_) => onSelected(type),
          );
        },
      ),
    );
  }
}

class _HeroCarouselCard extends ConsumerWidget {
  const _HeroCarouselCard({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final isPlaying = ref.watch(
      audioPlayerProvider.select(
        (s) => s.currentItem?.id == item.id && s.isPlaying,
      ),
    );
    final isBuffering = ref.watch(
      audioPlayerProvider.select(
        (s) => s.currentItem?.id == item.id && s.isBuffering,
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        MediaArtwork(
          url: item.thumbnailUrl,
          contentType: item.contentType,
          seed: item.accentSeed,
          borderRadius: 0,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                c.canvas.withValues(alpha: 0.12),
                c.canvas.withValues(alpha: 0.45),
                c.canvas.withValues(alpha: 0.94),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 210) {
                return const SizedBox.shrink();
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: ContentTypePill(
                          type: item.contentType,
                          compact: true,
                        ),
                      ),
                      if (item.isLive) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: ShapeDecoration(
                            color: c.liveContainer,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            'LIVE',
                            style: text.labelSmall?.copyWith(
                              color: c.live,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      IconButton.filledTonal(
                        tooltip: 'Download',
                        onPressed: () =>
                            showDownloadConfigSheet(context, item: item),
                        style: IconButton.styleFrom(
                          backgroundColor: c.canvas.withValues(alpha: 0.65),
                          foregroundColor: c.inkPrimary,
                          fixedSize: const Size(38, 38),
                        ),
                        icon: const Icon(LucideIcons.download, size: 17),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.isLive
                                  ? item.channel
                                  : '${item.channel} · ${OndaFormatters.durationSeconds(item.durationSeconds)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelMedium,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      ExpressivePlayButton(
                        isPlaying: isPlaying,
                        isBuffering: isBuffering,
                        size: 52,
                        onTap: () {
                          if (isPlaying) {
                            ref
                                .read(audioPlayerProvider.notifier)
                                .togglePlayPause();
                          } else {
                            ref
                                .read(audioPlayerProvider.notifier)
                                .playLiveAudio(item);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ExpressiveMixCard extends ConsumerWidget {
  const _ExpressiveMixCard({
    required this.type,
    required this.tracks,
  });

  final ContentType type;
  final List<MediaItem> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final (tint, container, _) = ExpressiveTypeEmblem.styleFor(type, c);

    return Material(
      color: container.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          ref.read(audioPlayerProvider.notifier).playList(tracks);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              ExpressiveTypeEmblem(type: type, size: 44, iconSize: 18),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(color: tint),
                    ),
                    Text(
                      '${tracks.length} mix',
                      style: text.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResumeRailCard extends ConsumerWidget {
  const _ResumeRailCard({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    return SizedBox(
      width: 224,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(audioPlayerProvider.notifier).playLiveAudio(item);
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    MediaArtwork(
                      url: item.thumbnailUrl,
                      contentType: item.contentType,
                      seed: item.accentSeed,
                      width: 48,
                      height: 48,
                      borderRadius: 14,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ContentTypePill(
                            type: item.contentType,
                            compact: true,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${OndaFormatters.durationSeconds((item.durationSeconds - item.resumePositionSeconds).clamp(0, 999999))} left',
                            style: text.labelSmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: item.resumeProgress),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeedErrorState extends StatelessWidget {
  const _FeedErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.wifiOff, size: 36, color: c.inkMuted),
            const SizedBox(height: 12),
            Text(
              'Could not load stream feed',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedEmptyState extends StatelessWidget {
  const _FeedEmptyState({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.radio, size: 36, color: c.inkMuted),
          const SizedBox(height: 12),
          Text(
            'Nothing here yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: onReset,
            child: const Text('Show All'),
          ),
        ],
      ),
    );
  }
}

class _NativeEngineInfoSheet extends ConsumerWidget {
  const _NativeEngineInfoSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final infoAsync = ref.watch(nativeEngineInfoProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.cpu, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Text('Kotlin Native Engine', style: text.titleLarge),
            ],
          ),
          const SizedBox(height: 16),
          switch (infoAsync) {
            AsyncData(:final value) => Column(
                children: [
                  _EngineRow(
                    label: 'Extractor',
                    value: value.extractor,
                    index: 0,
                  ),
                  _EngineRow(
                    label: 'Audio Engine',
                    value: value.player,
                    index: 1,
                  ),
                  _EngineRow(
                    label: 'Downloader',
                    value: value.downloader,
                    index: 2,
                  ),
                ],
              ),
            _ => const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: LoadingIndicator.contained(),
                ),
              ),
          },
        ],
      ),
    );
  }
}

class _EngineRow extends StatelessWidget {
  const _EngineRow({
    required this.label,
    required this.value,
    required this.index,
  });

  final String label;
  final String value;
  final int index;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: index < 2 ? 3 : 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: expressiveGroupRadius(index, 3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(), style: text.labelSmall),
            const SizedBox(height: 3),
            Text(value, style: text.titleSmall),
          ],
        ),
      ),
    );
  }
}
