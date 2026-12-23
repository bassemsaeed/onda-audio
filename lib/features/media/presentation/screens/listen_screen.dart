import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/acoustic_waveform.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../../../core/widgets/shimmer_skeleton.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/download_config_sheet.dart';
import '../widgets/media_row_tile.dart';

class ListenScreen extends ConsumerWidget {
  const ListenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final selectedCategory = ref.watch(discoveryCategoryProvider);
    final feedAsync = ref.watch(discoveryFeedProvider);

    return Scaffold(
      body: RefreshIndicator(
        color: c.accent,
        backgroundColor: c.surface,
        onRefresh: () => ref.read(discoveryFeedProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              backgroundColor: c.canvas,
              titleSpacing: 20,
              title: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text('Onda', style: text.headlineMedium),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Native Kotlin Stack',
                  onPressed: () => _showEngineSheet(context, ref),
                  icon: Icon(
                    LucideIcons.cpu,
                    size: 20,
                    color: c.inkSecondary,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),

            // Category Filter Rail
            SliverToBoxAdapter(
              child: _CategoryRail(
                selected: selectedCategory,
                onSelected: (type) {
                  HapticFeedback.selectionClick();
                  ref.read(discoveryCategoryProvider.notifier).select(type);
                },
              ),
            ),

            // Exhaustive AsyncValue Handling
            ...switch (feedAsync) {
              AsyncLoading() => const [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
                      child: ShimmerBox(
                        width: double.infinity,
                        height: 210,
                        borderRadius: 22,
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(child: MediaRowSkeletonList(count: 4)),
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

            const SliverToBoxAdapter(child: SizedBox(height: 168)),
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
    final featured = items.first;
    final resumeItems =
        items.where((i) => i.resumeProgress > 0.02).toList(growable: false);
    final rest = items.skip(1).toList(growable: false);

    return [
      // Featured Audio Hero
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: _FeaturedAudioHero(item: featured),
        ),
      ),

      // Quick Entertainment Mixes Rail (Play entire category in sequence)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(
            'INSTANT MIXES',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 96,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: ContentType.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final type = ContentType.values[index];
              final mixItems = items
                  .where((i) => i.contentType == type)
                  .toList(growable: false);
              return _QuickMixTile(
                type: type,
                tracks: mixItems.isNotEmpty ? mixItems : items,
              );
            },
          ),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 22)),

      // Resume Horizontal Momentum Rail
      if (resumeItems.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(
              'RESUME',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 162,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: resumeItems.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) =>
                  _ResumeRailCard(item: resumeItems[index]),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],

      // Editorial Up Next List
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Row(
            children: [
              Text(
                'STREAM LIVE AUDIO',
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const Spacer(),
              Text(
                '${rest.length} tracks',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
      SliverList.builder(
        itemCount: rest.length,
        itemBuilder: (context, index) => MediaRowTile(
          item: rest[index],
          showDivider: index < rest.length - 1,
        ),
      ),
    ];
  }

  void _showEngineSheet(BuildContext context, WidgetRef ref) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _NativeEngineInfoSheet(),
    );
  }
}

class _CategoryRail extends StatelessWidget {
  const _CategoryRail({
    required this.selected,
    required this.onSelected,
  });

  final ContentType? selected;
  final ValueChanged<ContentType?> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final options = <ContentType?>[null, ...ContentType.values];

    return SizedBox(
      height: 44,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final type = options[index];
          final active = type == selected;
          final label = type?.label ?? 'All';
          return GestureDetector(
            onTap: () => onSelected(type),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 15),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? c.inkPrimary : c.surfaceSubtle,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: active ? c.inkPrimary : c.border,
                ),
              ),
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? c.canvas : c.inkSecondary,
                      fontSize: 12.5,
                    ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FeaturedAudioHero extends ConsumerWidget {
  const _FeaturedAudioHero({required this.item});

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
    final progress = ref.watch(
      audioPlayerProvider.select(
        (s) => s.currentItem?.id == item.id ? s.progress : item.resumeProgress,
      ),
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ContentTypePill(type: item.contentType),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.liveSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'AUDIO STREAM',
                  style: text.labelSmall?.copyWith(
                    color: c.live,
                    fontSize: 10,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                OndaFormatters.durationSeconds(item.durationSeconds),
                style: text.labelMedium,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MediaArtwork(
                url: item.thumbnailUrl,
                contentType: item.contentType,
                seed: item.accentSeed,
                width: 78,
                height: 78,
                borderRadius: 16,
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
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.channel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AcousticWaveform(
            seed: item.accentSeed,
            progress: progress,
            bufferedProgress: (progress + 0.18).clamp(0.0, 1.0),
            isPlaying: isPlaying,
            barCount: 44,
            height: 36,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    if (isPlaying) {
                      ref.read(audioPlayerProvider.notifier).togglePlayPause();
                    } else {
                      ref
                          .read(audioPlayerProvider.notifier)
                          .playLiveAudio(item);
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: c.accent,
                    foregroundColor: c.canvas,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: Icon(
                    isPlaying ? LucideIcons.pause : LucideIcons.headphones,
                    size: 17,
                  ),
                  label: Text(
                    isPlaying ? 'Pause Stream' : 'Listen Live',
                    style: text.labelLarge?.copyWith(
                      color: c.canvas,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Download',
                onPressed: () => showDownloadConfigSheet(context, item: item),
                style: IconButton.styleFrom(
                  backgroundColor: c.surfaceSubtle,
                  foregroundColor: c.inkPrimary,
                  fixedSize: const Size(48, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: c.border),
                  ),
                ),
                icon: const Icon(LucideIcons.download, size: 19),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResumeRailCard extends ConsumerWidget {
  const _ResumeRailCard({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        ref.read(audioPlayerProvider.notifier).playLiveAudio(item);
      },
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MediaArtwork(
                  url: item.thumbnailUrl,
                  contentType: item.contentType,
                  seed: item.accentSeed,
                  width: 44,
                  height: 44,
                  borderRadius: 10,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ContentTypePill(type: item.contentType, compact: true),
                      const SizedBox(height: 4),
                      Text(
                        '${OndaFormatters.durationSeconds(item.durationSeconds - item.resumePositionSeconds)} left',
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
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: item.resumeProgress,
                minHeight: 3,
                backgroundColor: c.border,
                valueColor: AlwaysStoppedAnimation<Color>(c.accent),
              ),
            ),
          ],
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
            Icon(LucideIcons.wifiOff, size: 32, color: c.inkMuted),
            const SizedBox(height: 12),
            Text(
              'Could not load stream feed',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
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
          Icon(LucideIcons.radio, size: 32, color: c.inkMuted),
          const SizedBox(height: 12),
          Text(
            'No streams in this category',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TextButton(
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
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final infoAsync = ref.watch(nativeEngineInfoProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Icon(LucideIcons.cpu, size: 18, color: c.accent),
              const SizedBox(width: 10),
              Text('Kotlin Native Engine', style: text.titleLarge),
            ],
          ),
          const SizedBox(height: 16),
          switch (infoAsync) {
            AsyncData(:final value) => Column(
                children: [
                  _EngineRow(label: 'Extractor', value: value.extractor),
                  _EngineRow(label: 'Audio Engine', value: value.player),
                  _EngineRow(label: 'Downloader', value: value.downloader),
                ],
              ),
            _ => const ShimmerBox(
                width: double.infinity,
                height: 88,
                borderRadius: 12,
              ),
          },
        ],
      ),
    );
  }
}

class _EngineRow extends StatelessWidget {
  const _EngineRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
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

class _QuickMixTile extends ConsumerWidget {
  const _QuickMixTile({
    required this.type,
    required this.tracks,
  });

  final ContentType type;
  final List<MediaItem> tracks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final tint = ContentTypePill.tintFor(type, c);

    return GestureDetector(
      onTap: () {
        HapticFeedback.mediumImpact();
        ref.read(audioPlayerProvider.notifier).playList(tracks);
      },
      child: Container(
        width: 152,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tint.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                ),
                const Spacer(),
                Icon(LucideIcons.play, size: 14, color: tint),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${type.label} Mix',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
                Text(
                  '${tracks.length} live tracks',
                  style: text.labelSmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
