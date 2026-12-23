import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';

class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final tasks = ref.watch(downloadsProvider);
    final typeFilter = ref.watch(vaultTypeFilterProvider);
    final formatFilter = ref.watch(vaultFormatFilterProvider);

    final activeTasks = tasks
        .where((t) =>
            t.status is DownloadActive ||
            t.status is DownloadPaused ||
            t.status is DownloadQueued)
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Vault', style: text.headlineMedium),
                        const Spacer(),
                        Text(
                          OndaFormatters.bytes(audioBytes + videoBytes),
                          style: text.titleSmall?.copyWith(color: c.accent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _StorageTelemetryBar(
                      audioBytes: audioBytes,
                      videoBytes: videoBytes,
                    ),
                  ],
                ),
              ),
            ),

            // Active Transfers
            if (activeTasks.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Text(
                    'TRANSFERS (${activeTasks.length})',
                    style: text.labelSmall,
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: activeTasks.length,
                itemBuilder: (context, index) =>
                    _ActiveTransferTile(task: activeTasks[index]),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 18)),
            ],

            // Format & Category Filters
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    _FormatTogglePill(
                      label: 'All',
                      selected: formatFilter == null,
                      onTap: () => ref
                          .read(vaultFormatFilterProvider.notifier)
                          .select(null),
                    ),
                    const SizedBox(width: 6),
                    _FormatTogglePill(
                      label: 'Audio',
                      selected: formatFilter == DownloadFormat.audio,
                      onTap: () => ref
                          .read(vaultFormatFilterProvider.notifier)
                          .select(DownloadFormat.audio),
                    ),
                    const SizedBox(width: 6),
                    _FormatTogglePill(
                      label: 'Video',
                      selected: formatFilter == DownloadFormat.video,
                      onTap: () => ref
                          .read(vaultFormatFilterProvider.notifier)
                          .select(DownloadFormat.video),
                    ),
                  ],
                ),
              ),
            ),

            SliverToBoxAdapter(
              child: SizedBox(
                height: 36,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  children: [
                    _VaultCategoryChip(
                      label: 'All Types',
                      selected: typeFilter == null,
                      onTap: () => ref
                          .read(vaultTypeFilterProvider.notifier)
                          .select(null),
                    ),
                    ...ContentType.values.map(
                      (type) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _VaultCategoryChip(
                          label: type.label,
                          selected: typeFilter == type,
                          onTap: () => ref
                              .read(vaultTypeFilterProvider.notifier)
                              .select(type),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 10)),

            if (completedTasks.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.folderDown, size: 32, color: c.inkMuted),
                      const SizedBox(height: 12),
                      Text('No saved media here', style: text.titleMedium),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () {
                          ref
                              .read(vaultTypeFilterProvider.notifier)
                              .select(null);
                          ref
                              .read(vaultFormatFilterProvider.notifier)
                              .select(null);
                          ref.read(activeTabProvider.notifier).setTab(1);
                        },
                        child: const Text('Search YouTube'),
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
                  showDivider: index < completedTasks.length - 1,
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 168)),
          ],
        ),
      ),
    );
  }
}

class _StorageTelemetryBar extends StatelessWidget {
  const _StorageTelemetryBar({
    required this.audioBytes,
    required this.videoBytes,
  });

  final int audioBytes;
  final int videoBytes;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final total = (audioBytes + videoBytes).clamp(1, 1 << 60);
    final audioRatio = audioBytes / total;
    final videoRatio = videoBytes / total;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 8,
              width: double.infinity,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _StorageBarPainter(
                    audioRatio: audioRatio,
                    videoRatio: videoRatio,
                    audioColor: c.accent,
                    videoColor: c.live,
                    trackColor: c.surfaceSubtle,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _LegendDot(
                color: c.accent,
                label: 'Audio ${OndaFormatters.bytes(audioBytes)}',
              ),
              const SizedBox(width: 16),
              _LegendDot(
                color: c.live,
                label: 'Video ${OndaFormatters.bytes(videoBytes)}',
              ),
              const Spacer(),
              Text('OFFLINE READY', style: text.labelSmall),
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
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = trackColor,
    );
    final audioW = size.width * audioRatio.clamp(0.0, 1.0);
    final videoW = size.width * videoRatio.clamp(0.0, 1.0);

    if (audioW > 0) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, audioW, size.height),
        Paint()..color = audioColor,
      );
    }
    if (videoW > 0) {
      canvas.drawRect(
        Rect.fromLTWH(audioW + (audioW > 0 ? 2 : 0), 0, videoW, size.height),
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
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

class _ActiveTransferTile extends ConsumerWidget {
  const _ActiveTransferTile({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;

    final (progress, telemetry, isPaused) = switch (task.status) {
      DownloadActive(
        :final progress,
        :final downloadedBytes,
        :final totalBytes,
        :final speedBytesPerSec,
      ) =>
        (
          progress,
          '${OndaFormatters.bytes(downloadedBytes)} / ${OndaFormatters.bytes(totalBytes)} · ${OndaFormatters.speed(speedBytesPerSec)}',
          false,
        ),
      DownloadPaused(:final progress, :final downloadedBytes, :final totalBytes) =>
        (
          progress,
          'Paused · ${OndaFormatters.bytes(downloadedBytes)} / ${OndaFormatters.bytes(totalBytes)}',
          true,
        ),
      _ => (0.0, 'Preparing...', false),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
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
                const SizedBox(width: 8),
                Text(
                  '${(progress * 100).round()}%',
                  style: text.labelMedium?.copyWith(color: c.accent),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: c.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(
                  isPaused ? c.warning : c.live,
                ),
              ),
            ),
            const SizedBox(height: 8),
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
                IconButton(
                  tooltip: isPaused ? 'Resume' : 'Pause',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    final notifier = ref.read(downloadsProvider.notifier);
                    if (isPaused) {
                      notifier.resume(task.id);
                    } else {
                      notifier.pause(task.id);
                    }
                  },
                  icon: Icon(
                    isPaused ? LucideIcons.play : LucideIcons.pause,
                    size: 16,
                    color: c.inkPrimary,
                  ),
                ),
                IconButton(
                  tooltip: 'Cancel',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    ref.read(downloadsProvider.notifier).delete(task.id);
                  },
                  icon: Icon(
                    LucideIcons.x,
                    size: 16,
                    color: c.destructive,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletedVaultTile extends ConsumerWidget {
  const _CompletedVaultTile({
    required this.task,
    required this.showDivider,
  });

  final DownloadTask task;
  final bool showDivider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final sizeBytes = switch (task.status) {
      DownloadCompleted(:final totalBytes) => totalBytes,
      _ => 0,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            ref.read(audioPlayerProvider.notifier).playOfflineTask(task);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(
              children: [
                MediaArtwork(
                  url: task.item.thumbnailUrl,
                  contentType: task.contentType,
                  seed: task.item.accentSeed,
                  width: 58,
                  height: 58,
                  borderRadius: 12,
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
                          const SizedBox(width: 4),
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
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    ref.read(downloadsProvider.notifier).delete(task.id);
                  },
                  icon: Icon(
                    LucideIcons.trash2,
                    size: 17,
                    color: c.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            indent: 92,
            endIndent: 20,
            color: c.border.withValues(alpha: 0.7),
          ),
      ],
    );
  }
}

class _FormatTogglePill extends StatelessWidget {
  const _FormatTogglePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.inkPrimary : c.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: selected ? c.canvas : c.inkSecondary,
                fontSize: 12,
              ),
        ),
      ),
    );
  }
}

class _VaultCategoryChip extends StatelessWidget {
  const _VaultCategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? c.accent : c.border),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected ? c.accent : c.inkSecondary,
              ),
        ),
      ),
    );
  }
}
