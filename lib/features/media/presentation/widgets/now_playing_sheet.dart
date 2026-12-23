import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/acoustic_waveform.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import 'add_to_list_sheet.dart';
import 'download_config_sheet.dart';
import 'queue_sheet.dart';

Future<void> showNowPlayingSheet(BuildContext context) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const NowPlayingSheet(),
  );
}

class NowPlayingSheet extends ConsumerWidget {
  const NowPlayingSheet({super.key});

  static const List<double> _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final state = ref.watch(audioPlayerProvider);
    final item = state.currentItem;

    if (item == null) return const SizedBox.shrink();

    final notifier = ref.read(audioPlayerProvider.notifier);
    final trackBookmarks = ref
        .watch(bookmarksProvider)
        .where((b) => b.trackId == item.id)
        .toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 14),

              // Top telemetry & quick actions
              Row(
                children: [
                  _SourcePill(
                    isOffline: state.isOfflineSource,
                    isBuffering: state.isBuffering,
                  ),
                  const SizedBox(width: 8),
                  ContentTypePill(type: item.contentType, compact: true),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Save to List',
                    onPressed: () => showAddToListSheet(context, item: item),
                    icon: Icon(
                      LucideIcons.listPlus,
                      size: 20,
                      color: c.inkPrimary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Download',
                    onPressed: () =>
                        showDownloadConfigSheet(context, item: item),
                    icon: Icon(
                      LucideIcons.download,
                      size: 19,
                      color: c.inkPrimary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      LucideIcons.chevronDown,
                      size: 22,
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Hero Artwork
              Hero(
                tag: 'artwork_${item.id}',
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: ContentTypePill.tintFor(item.contentType, c)
                            .withValues(alpha: 0.2),
                        blurRadius: 34,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: AspectRatio(
                    aspectRatio: 16 / 9.5,
                    child: MediaArtwork(
                      url: item.thumbnailUrl,
                      contentType: item.contentType,
                      seed: item.accentSeed,
                      borderRadius: 22,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Title & Channel
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.channel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Interactive Acoustic Waveform Scrubber
              AcousticWaveform(
                seed: item.accentSeed,
                progress: state.progress,
                bufferedProgress: state.bufferedProgress,
                isPlaying: state.isPlaying,
                barCount: 52,
                height: 50,
                onSeek: (ratio) {
                  final targetMs =
                      (state.duration.inMilliseconds * ratio).round();
                  notifier.seekTo(Duration(milliseconds: targetMs));
                },
              ),
              const SizedBox(height: 6),

              // Tabular Timecodes + A-B indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    OndaFormatters.duration(state.position),
                    style: text.labelMedium,
                  ),
                  if (state.abLoopStart != null)
                    Text(
                      state.abLoopEnd != null
                          ? 'A–B ${OndaFormatters.duration(state.abLoopStart!)}–${OndaFormatters.duration(state.abLoopEnd!)}'
                          : 'A ${OndaFormatters.duration(state.abLoopStart!)} → tap B',
                      style: text.labelSmall?.copyWith(color: c.accent),
                    ),
                  Text(
                    '-${OndaFormatters.duration(state.duration - state.position)}',
                    style: text.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Primary Transport Cluster (Prev / -15s / Play / +30s / Next)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Previous',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      notifier.skipPrevious();
                    },
                    icon: Icon(
                      LucideIcons.skipBack,
                      size: 22,
                      color: state.hasPrevious ? c.inkPrimary : c.inkMuted,
                    ),
                  ),
                  _TransportIconButton(
                    icon: LucideIcons.rotateCcw,
                    label: '15s',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      notifier.seekBy(const Duration(seconds: -15));
                    },
                  ),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      notifier.togglePlayPause();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: c.accent,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: c.accent.withValues(alpha: 0.34),
                            blurRadius: 22,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: state.isBuffering
                          ? Padding(
                              padding: const EdgeInsets.all(20),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.6,
                                color: c.canvas,
                              ),
                            )
                          : Icon(
                              state.isPlaying
                                  ? LucideIcons.pause
                                  : LucideIcons.play,
                              size: 28,
                              color: c.canvas,
                            ),
                    ),
                  ),
                  _TransportIconButton(
                    icon: LucideIcons.rotateCw,
                    label: '30s',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      notifier.seekBy(const Duration(seconds: 30));
                    },
                  ),
                  IconButton(
                    tooltip: 'Next',
                    onPressed: state.hasNext
                        ? () {
                            HapticFeedback.selectionClick();
                            notifier.skipNext();
                          }
                        : null,
                    icon: Icon(
                      LucideIcons.skipForward,
                      size: 22,
                      color: state.hasNext ? c.inkPrimary : c.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Playback Speed Segmented Bar
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: _speeds.map((spd) {
                    final selected = (state.speed - spd).abs() < 0.05;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          notifier.setSpeed(spd);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: selected
                                ? c.surfaceHighlight
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              '${spd == spd.roundToDouble() ? spd.toStringAsFixed(0) : spd}×',
                              style: text.labelMedium?.copyWith(
                                color: selected ? c.accent : c.inkSecondary,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 10),

              // Native Android EQ Presets (Studio / Voice+ / Bass / Night)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: EqPreset.values.map((preset) {
                    final selected = state.eqPreset == preset;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          notifier.setEqPreset(preset);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: selected
                                ? c.surfaceHighlight
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Center(
                            child: Text(
                              preset.label,
                              style: text.labelSmall?.copyWith(
                                color: selected ? c.live : c.inkSecondary,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 12),

              // Compact Tool Row: Pin Moment, A-B Loop, Sleep Timer, Queue
              Row(
                children: [
                  Expanded(
                    child: _UtilityPillButton(
                      icon: LucideIcons.bookmarkPlus,
                      label: 'Pin',
                      active: false,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        ref.read(bookmarksProvider.notifier).addBookmark(
                              trackId: item.id,
                              position: state.position,
                            );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _UtilityPillButton(
                      icon: LucideIcons.repeat,
                      label: state.isAbLoopActive
                          ? 'A–B On'
                          : (state.abLoopStart != null ? 'Set B' : 'A–B'),
                      active: state.abLoopStart != null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        notifier.toggleAbLoop();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _UtilityPillButton(
                      icon: LucideIcons.moon,
                      label: state.sleepAtEndOfTrack
                          ? 'End'
                          : (state.sleepTimerRemaining != null
                              ? OndaFormatters.duration(
                                  state.sleepTimerRemaining!,
                                )
                              : 'Sleep'),
                      active: state.sleepTimerRemaining != null ||
                          state.sleepAtEndOfTrack,
                      onTap: () => _cycleSleepTimer(notifier, state),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _UtilityPillButton(
                      icon: LucideIcons.listOrdered,
                      label: 'Queue',
                      active: state.queue.length > 1,
                      onTap: () => showQueueSheet(context),
                    ),
                  ),
                ],
              ),

              // Track Bookmarks Rail (if any moments are pinned)
              if (trackBookmarks.isNotEmpty) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: trackBookmarks.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final bm = trackBookmarks[index];
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          notifier.seekTo(bm.position);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: c.accent.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                OndaFormatters.duration(bm.position),
                                style: text.labelSmall?.copyWith(
                                  color: c.accent,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                bm.label,
                                style: text.labelSmall?.copyWith(
                                  color: c.inkPrimary,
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
            ],
          ),
        ),
      ),
    );
  }

  void _cycleSleepTimer(
    AudioPlayerNotifier notifier,
    AudioPlayerState state,
  ) {
    HapticFeedback.selectionClick();
    final rem = state.sleepTimerRemaining;
    if (rem == null && !state.sleepAtEndOfTrack) {
      notifier.setSleepTimer(const Duration(minutes: 15));
    } else if (rem != null && rem <= const Duration(minutes: 15)) {
      notifier.setSleepTimer(const Duration(minutes: 30));
    } else if (rem != null && rem <= const Duration(minutes: 30)) {
      notifier.setSleepTimer(const Duration(minutes: 60));
    } else if (!state.sleepAtEndOfTrack) {
      notifier.setSleepTimer(null, endOfTrack: true);
    } else {
      notifier.setSleepTimer(null);
    }
  }
}

class _SourcePill extends StatelessWidget {
  const _SourcePill({
    required this.isOffline,
    required this.isBuffering,
  });

  final bool isOffline;
  final bool isBuffering;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final color =
        isBuffering ? c.warning : (isOffline ? c.inkSecondary : c.live);
    final label = isBuffering
        ? 'BUFFERING'
        : (isOffline ? 'VAULT OFFLINE' : 'BACKGROUND LIVE');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: 10,
                ),
          ),
        ],
      ),
    );
  }
}

class _TransportIconButton extends StatelessWidget {
  const _TransportIconButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 21, color: c.inkPrimary),
            const SizedBox(height: 3),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _UtilityPillButton extends StatelessWidget {
  const _UtilityPillButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: active ? c.accentSoft : c.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? c.accent : c.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? c.accent : c.inkSecondary,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: active ? c.accent : c.inkPrimary,
                    fontSize: 10.5,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
