import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../providers/media_providers.dart';
import '../widgets/media_row_tile.dart';

/// Unified latest-uploads feed across all locally followed YouTube channels.
class FollowingFeedScreen extends ConsumerWidget {
  const FollowingFeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final followed = ref.watch(followedChannelsProvider);
    final feedAsync = ref.watch(followedFeedProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Following Feed'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              HapticFeedback.selectionClick();
              ref.invalidate(followedFeedProvider);
            },
            icon: const Icon(LucideIcons.refreshCw, size: 19),
          ),
        ],
      ),
      body: followed.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.users, size: 36, color: c.inkMuted),
                  const SizedBox(height: 12),
                  Text('No followed channels yet', style: text.titleMedium),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(followedFeedProvider);
                await ref.read(followedFeedProvider.future);
              },
              child: switch (feedAsync) {
                AsyncLoading() => const Center(
                    child: CircularProgressIndicator(),
                  ),
                AsyncError() => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.wifiOff, size: 34, color: c.inkMuted),
                        const SizedBox(height: 10),
                        Text('Could not load feed', style: text.titleMedium),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: () => ref.invalidate(followedFeedProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                AsyncData(:final value) => value.isEmpty
                    ? Center(
                        child: Text(
                          'No recent uploads found',
                          style: text.titleMedium,
                        ),
                      )
                    : ListView.builder(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: const EdgeInsets.fromLTRB(0, 8, 0, 28),
                        itemCount: value.length,
                        itemBuilder: (context, index) => MediaRowTile(
                          item: value[index],
                          index: index,
                          count: value.length,
                        ),
                      ),
              },
            ),
    );
  }
}
