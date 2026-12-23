import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/media_row_tile.dart';

/// Full YouTube Channel page displaying banner, avatar, subscriber count,
/// Play All button, and the channel's live video list.
class ChannelScreen extends ConsumerWidget {
  const ChannelScreen({
    super.key,
    required this.channel,
  });

  final ChannelItem channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final detailAsync = ref.watch(channelDetailProvider(channel.url));

    final avatarUrl = switch (detailAsync) {
      AsyncData(:final value) when value.avatarUrl.isNotEmpty =>
        value.avatarUrl,
      _ => channel.avatarUrl,
    };
    final subs = switch (detailAsync) {
      AsyncData(:final value) when value.subscriberCount > 0 =>
        value.subscriberCount,
      _ => channel.subscriberCount,
    };
    final name = switch (detailAsync) {
      AsyncData(:final value) when value.name.isNotEmpty => value.name,
      _ => channel.name,
    };
    final verified = switch (detailAsync) {
      AsyncData(:final value) => value.verified || channel.verified,
      _ => channel.verified,
    };

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverAppBar(
            expandedHeight: 168,
            pinned: true,
            backgroundColor: c.canvas,
            flexibleSpace: FlexibleSpaceBar(
              background: switch (detailAsync) {
                AsyncData(:final value) when value.bannerUrl.isNotEmpty => Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: value.bannerUrl,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) =>
                            ColoredBox(color: scheme.surfaceContainer),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              c.canvas.withValues(alpha: 0.25),
                              c.canvas,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                _ => DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          scheme.primaryContainer.withValues(alpha: 0.5),
                          c.canvas,
                        ],
                      ),
                    ),
                  ),
              },
            ),
          ),

          // Channel Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: scheme.surfaceContainerHigh,
                    backgroundImage: avatarUrl.startsWith('http')
                        ? CachedNetworkImageProvider(avatarUrl)
                        : null,
                    child: avatarUrl.startsWith('http')
                        ? null
                        : Text(
                            name.isNotEmpty ? name[0].toUpperCase() : 'C',
                            style: text.headlineSmall,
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
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.headlineSmall,
                              ),
                            ),
                            if (verified) ...[
                              const SizedBox(width: 6),
                              Icon(
                                LucideIcons.badgeCheck,
                                size: 17,
                                color: scheme.primary,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subs > 0
                              ? '${OndaFormatters.compactViews(subs)} subscribers'
                              : 'YouTube Channel',
                          style: text.labelMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          ...switch (detailAsync) {
            AsyncLoading() => const [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: LoadingIndicator.contained()),
                ),
              ],
            AsyncError(:final error) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.circleAlert,
                            size: 32,
                            color: c.destructive,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            error.toString(),
                            textAlign: TextAlign.center,
                            style: text.bodyMedium,
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: () => ref
                                .invalidate(channelDetailProvider(channel.url)),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            AsyncData(:final value) when value.videos.isEmpty => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text('No videos found', style: text.bodyMedium),
                  ),
                ),
              ],
            AsyncData(:final value) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              ref
                                  .read(audioPlayerProvider.notifier)
                                  .playList(value.videos);
                            },
                            icon: const Icon(LucideIcons.play, size: 17),
                            label: const Text('Play All Audio'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: ShapeDecoration(
                            color: scheme.surfaceContainer,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            '${value.videos.length} videos',
                            style: text.labelMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: value.videos.length,
                  itemBuilder: (context, index) => MediaRowTile(
                    item: value.videos[index],
                    index: index,
                    count: value.videos.length,
                  ),
                ),
              ],
          },

          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }
}
