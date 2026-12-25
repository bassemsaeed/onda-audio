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

class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final tasks = ref.watch(downloadsProvider);
    final typeFilter = ref.watch(vaultTypeFilterProvider);
    final formatFilter = ref.watch(vaultFormatFilterProvider);

    final activeTasks = tasks
        .where(
          (t) =>
              t.status is DownloadActive ||
              t.status is DownloadPaused ||
              t.status is DownloadQueued ||
              t.status is DownloadFailed,
        )
        .toList(growable: false);

    final completedTasks = tasks.where((t) {
      if (t.status is! DownloadCompleted) return false;
      final matchType = typeFilter == null || t.contentType == typeFilter;
      final matchFormat = formatFilter == null || t.format == formatFilter;
      return matchType && matchFormat;
    }).toList(growable: false);

    var audioBytes = 0;
    var videoBytes = 0;
    for (final t in tasks) {
      if (t.status case DownloadCompleted(:final totalBytes)) {
        if (t.format == DownloadFormat.audio) {
          audioBytes += totalBytes;
        } else {
          videoBytes += totalBytes;
        }
      }
    }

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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Text('Vault', style: text.headlineMedium),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: ShapeDecoration(
                              color: scheme.primaryContainer,
                              shape: const StadiumBorder(),
                            ),
                            child: Text(
                              OndaFormatters.bytes(audioBytes + videoBytes),
                              style: text.labelMedium?.copyWith(
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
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
                              backgroundColor: scheme.surfaceContainer,
                              foregroundColor: c.inkPrimary,
                            ),
                            icon: const Icon(LucideIcons.settings, size: 19),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _StorageTelemetryCard(
                      audioBytes: audioBytes,
                      videoBytes: videoBytes,
                    ),
                  ],
                ),
              ),
            ),

            if (activeTasks.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 16, 10),
                  child: Row(
                    children: [
                      Text(
                        'Transfers (${activeTasks.length})',
                        style: text.titleLarge,
                      ),
                      const Spacer(),
                      if (activeTasks.any(
                        (t) =>
                            t.status is DownloadPaused ||
                            t.status is DownloadFailed,
                      ))
                        TextButton.icon(
                          onPressed: () async {
                            HapticFeedback.selectionClick();
                            final count = await ref
                                .read(downloadsProvider.notifier)
                                .retryAllPendingOnWifi();
                            if (!context.mounted) return;
                            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                              SnackBar(
                                content: Text(
                                  count > 0
                                      ? 'Resuming $count transfer${count == 1 ? '' : 's'}'
                                      : 'Connect to Wi-Fi or tap Resume per item',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(LucideIcons.refreshCw, size: 14),
                          label: const Text('Retry All'),
                        ),
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: activeTasks.length,
                itemBuilder: (context, index) => _ActiveTransferTile(
                  task: activeTasks[index],
                  index: index,
                  count: activeTasks.length,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],

            // M3E SegmentedButton Format Filter
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SegmentedButton<DownloadFormat?>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: null, label: Text('All')),
                    ButtonSegment(
                      value: DownloadFormat.audio,
                      icon: Icon(LucideIcons.headphones, size: 16),
                      label: Text('Audio'),
                    ),
                    ButtonSegment(
                      value: DownloadFormat.video,
                      icon: Icon(LucideIcons.film, size: 16),
                      label: Text('Video'),
                    ),
                  ],
                  selected: {formatFilter},
                  onSelectionChanged: (set) {
                    HapticFeedback.selectionClick();
                    ref
                        .read(vaultFormatFilterProvider.notifier)
                        .select(set.first);
                  },
                ),
              ),
            ),

            // Category FilterChips
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    FilterChip(
                      label: const Text('All Types'),
                      selected: typeFilter == null,
                      showCheckmark: false,
                      onSelected: (_) => ref
                          .read(vaultTypeFilterProvider.notifier)
                          .select(null),
                    ),
                    ...ContentType.values.map(
                      (type) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: FilterChip(
                          label: Text(type.label),
                          selected: typeFilter == type,
                          showCheckmark: false,
                          onSelected: (_) => ref
                              .read(vaultTypeFilterProvider.notifier)
                              .select(type),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),

            if (completedTasks.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.folderDown, size: 36, color: c.inkMuted),
                      const SizedBox(height: 12),
                      Text('No saved media yet', style: text.titleMedium),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          ref
                              .read(vaultTypeFilterProvider.notifier)
                              .select(null);
                          ref
                              .read(vaultFormatFilterProvider.notifier)
                              .select(null);
                          ref.read(activeTabProvider.notifier).setTab(1);
                        },
                        icon: const Icon(LucideIcons.search, size: 17),
                        label: const Text('Search YouTube'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: completedTasks.length,
                itemBuilder: (context, index) => _CompletedVaultTile(
                  task: completedTasks[index],
                  index: index,
                  count: completedTasks.length,
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }
}

class _StorageTelemetryCard extends StatelessWidget {
  const _StorageTelemetryCard({
    required this.audioBytes,
    required this.videoBytes,
  });

  final int audioBytes;
  final int videoBytes;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final total = (audioBytes + videoBytes).clamp(1, 1 << 60);
    final audioRatio = audioBytes / total;
    final videoRatio = videoBytes / total;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 12,
              width: double.infinity,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _StorageBarPainter(
                    audioRatio: audioRatio,
                    videoRatio: videoRatio,
                    audioColor: c.accent,
                    videoColor: c.live,
                    trackColor: scheme.surfaceContainerHigh,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _LegendDot(
                color: c.accent,
                label: 'Audio ${OndaFormatters.bytes(audioBytes)}',
              ),
              const SizedBox(width: 18),
              _LegendDot(
                color: c.live,
                label: 'Video ${OndaFormatters.bytes(videoBytes)}',
              ),
              const Spacer(),
              Text('OFFLINE', style: text.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _StorageBarPainter extends CustomPainter {
  _StorageBarPainter({
    required this.audioRatio,
    required this.videoRatio,
    required this.audioColor,
    required this.videoColor,
    required this.trackColor,
  });

  final double audioRatio;
  final double videoRatio;
  final Color audioColor;
  final Color videoColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = trackColor);
    final audioW = size.width * audioRatio.clamp(0.0, 1.0);
    final videoW = size.width * videoRatio.clamp(0.0, 1.0);

    if (audioW > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, audioW, size.height),
          const Radius.circular(6),
        ),
        Paint()..color = audioColor,
      );
    }
    if (videoW > 0) {
      final startX = audioW + (audioW > 0 ? 4 : 0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(startX, 0, videoW, size.height),
          const Radius.circular(6),
        ),
        Paint()..color = videoColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StorageBarPainter oldDelegate) =>
      oldDelegate.audioRatio != audioRatio ||
      oldDelegate.videoRatio != videoRatio;
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

class _ActiveTransferTile extends ConsumerWidget {
  const _ActiveTransferTile({
    required this.task,
    required this.index,
    required this.count,
  });

  final DownloadTask task;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final (progress, telemetry, isPausedOrFailed, isMuxing) = switch (task.status) {
      DownloadActive(
        :final progress,
        :final downloadedBytes,
        :final totalBytes,
        :final speedBytesPerSec,
        :final phaseLabel,
        :final isMuxing,
      ) =>
        (
          progress,
          isMuxing
              ? (phaseLabel ?? 'Merging video & audio…')
              : (phaseLabel != null && phaseLabel.isNotEmpty
                  ? '$phaseLabel · ${OndaFormatters.speed(speedBytesPerSec)}'
                  : '${OndaFormatters.bytes(downloadedBytes)} / ${OndaFormatters.bytes(totalBytes)} · ${OndaFormatters.speed(speedBytesPerSec)}'),
          false,
          isMuxing,
        ),
      DownloadPaused(
        :final progress,
        :final downloadedBytes,
        :final totalBytes,
      ) =>
        (
          progress,
          'Paused · ${OndaFormatters.bytes(downloadedBytes)}${totalBytes > 0 ? ' / ${OndaFormatters.bytes(totalBytes)}' : ''}',
          true,
          false,
        ),
      DownloadFailed(
        :final message,
        :final progress,
        :final downloadedBytes,
      ) =>
        (
          progress,
          downloadedBytes > 0
              ? '$message · ${OndaFormatters.bytes(downloadedBytes)} saved'
              : message,
          true,
          false,
        ),
      _ => (0.0, 'Preparing...', false, false),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, index < count - 1 ? 3 : 0),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: expressiveGroupRadius(index, count),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      task.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isMuxing ? '${(progress * 100).round()}% · Mux' : '${(progress * 100).round()}%',
                    style: text.labelMedium?.copyWith(color: scheme.primary),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: isPausedOrFailed
                    ? progress
                    : (progress > 0 ? progress : null),
                color: switch (task.status) {
                  DownloadFailed() => c.destructive,
                  DownloadPaused() => c.warning,
                  DownloadActive(isMuxing: true) => scheme.primary,
                  _ => c.live,
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  ContentTypePill(type: task.contentType, compact: true),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      telemetry,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelSmall,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: isPausedOrFailed ? 'Resume' : 'Pause',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      final notifier = ref.read(downloadsProvider.notifier);
                      if (isPausedOrFailed) {
                        notifier.resume(task.id);
                      } else {
                        notifier.pause(task.id);
                      }
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainerHigh,
                      fixedSize: const Size(36, 36),
                    ),
                    icon: Icon(
                      isPausedOrFailed ? LucideIcons.play : LucideIcons.pause,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filledTonal(
                    tooltip: 'Cancel',
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      ref.read(downloadsProvider.notifier).delete(task.id);
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: c.destructiveSoft,
                      foregroundColor: c.destructive,
                      fixedSize: const Size(36, 36),
                    ),
                    icon: const Icon(LucideIcons.x, size: 16),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompletedVaultTile extends ConsumerWidget {
  const _CompletedVaultTile({
    required this.task,
    required this.index,
    required this.count,
  });

  final DownloadTask task;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final sizeBytes = switch (task.status) {
      DownloadCompleted(:final totalBytes) => totalBytes,
      _ => 0,
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, index < count - 1 ? 3 : 0),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: expressiveGroupRadius(index, count),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            HapticFeedback.lightImpact();
            if (task.format == DownloadFormat.video) {
              try {
                final res = await ref
                    .read(audioPlayerProvider.notifier)
                    .openInVideoPlayer(offlineTask: task);
                if (!context.mounted) return;
                final err = res?.error;
                if (err != null && err.isNotEmpty) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    SnackBar(content: Text('Video error: $err')),
                  );
                }
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  SnackBar(content: Text('$e')),
                );
              }
            } else {
              await ref.read(audioPlayerProvider.notifier).playOfflineTask(task);
            }
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
            child: Row(
              children: [
                MediaArtwork(
                  url: task.item.thumbnailUrl,
                  contentType: task.contentType,
                  seed: task.item.accentSeed,
                  width: 58,
                  height: 58,
                  borderRadius: 16,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          ContentTypePill(
                            type: task.contentType,
                            compact: true,
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            task.format == DownloadFormat.audio
                                ? LucideIcons.headphones
                                : LucideIcons.film,
                            size: 12,
                            color: c.inkMuted,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '${task.qualityLabel} · ${OndaFormatters.bytes(sizeBytes)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (task.format == DownloadFormat.video)
                  IconButton(
                    tooltip: 'Play as Audio',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(audioPlayerProvider.notifier)
                          .playOfflineTask(task);
                    },
                    icon: Icon(
                      LucideIcons.headphones,
                      size: 18,
                      color: c.inkSecondary,
                    ),
                  ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    ref.read(downloadsProvider.notifier).delete(task.id);
                  },
                  icon: Icon(
                    LucideIcons.trash2,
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
  }
}
