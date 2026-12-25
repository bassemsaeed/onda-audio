import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/acoustic_waveform.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/media_models.dart';
import '../../domain/subtitle_models.dart';
import '../providers/media_providers.dart';
import '../providers/subtitle_provider.dart';
import 'add_to_list_sheet.dart';
import 'download_config_sheet.dart';
import 'inline_video_player.dart';
import 'queue_sheet.dart';
import 'transcript_sheet.dart';
import '../providers/inline_video_provider.dart';

Future<void> showNowPlayingSheet(BuildContext context) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (_) => const NowPlayingSheet(),
  );
}

class NowPlayingSheet extends ConsumerStatefulWidget {
  const NowPlayingSheet({super.key});

  static const List<double> _speeds = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  ConsumerState<NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends ConsumerState<NowPlayingSheet> {
  InlineVideoNotifier? _inlineVideoNotifier;

  @override
  void initState() {
    super.initState();
    _inlineVideoNotifier = ref.read(inlineVideoProvider.notifier);
  }

  @override
  void dispose() {
    // Never leave an inline TextureView decoder running after the sheet closes.
    final notifier = _inlineVideoNotifier;
    if (notifier != null) {
      notifier.stopSilently(syncPosition: true);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final state = ref.watch(audioPlayerProvider);
    final inlineVideo = ref.watch(inlineVideoProvider);
    final item = state.currentItem;

    if (item == null) return const SizedBox.shrink();

    final notifier = ref.read(audioPlayerProvider.notifier);
    final inlineNotifier = ref.read(inlineVideoProvider.notifier);
    final isVideoMode = inlineVideo.isActive && inlineVideo.videoId == item.id;
    final trackBookmarks = ref
        .watch(bookmarksProvider)
        .where((b) => b.trackId == item.id)
        .toList(growable: false);

    // Allow video mode for live streams or any track that has a completed MP4 download.
    final hasOfflineVideo = ref.watch(downloadsProvider).any(
          (t) =>
              t.item.id == item.id &&
              t.format == DownloadFormat.video &&
              t.status is DownloadCompleted,
        );
    final canSwitchVideo = !state.isOfflineSource || hasOfflineVideo;

    final accentTint = ContentTypePill.tintFor(item.contentType, c);
    final accentContainer = ContentTypePill.containerFor(item.contentType, c);

    final loopStartRatio = state.abLoopStart != null && state.duration.inMilliseconds > 0
        ? state.abLoopStart!.inMilliseconds / state.duration.inMilliseconds
        : null;
    final loopEndRatio = state.abLoopEnd != null && state.duration.inMilliseconds > 0
        ? state.abLoopEnd!.inMilliseconds / state.duration.inMilliseconds
        : null;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(c.canvas, accentContainer, 0.55)!,
            c.surface,
            c.canvas,
          ],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Expressive drag handle
              Container(
                width: 40,
                height: 4,
                decoration: ShapeDecoration(
                  color: c.inkMuted.withValues(alpha: 0.45),
                  shape: const StadiumBorder(),
                ),
              ),
              const SizedBox(height: 14),

              // Top status & action bar (overflow-proof even on 360dp phones)
              Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _SourcePill(
                          isOffline: state.isOfflineSource,
                          isBuffering: isVideoMode
                              ? inlineVideo.isBuffering
                              : state.isBuffering,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: ContentTypePill(
                            type: item.contentType,
                            compact: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (state.audioTracks.length > 1 && !state.isOfflineSource) ...[
                    _CompactHeaderButton(
                      tooltip: 'Audio Track',
                      icon: LucideIcons.audioLines,
                      color: scheme.primary,
                      background: scheme.surfaceContainerHigh,
                      onPressed: () =>
                          _showAudioTrackPicker(context, ref, state),
                    ),
                    const SizedBox(width: 4),
                  ],
                  _CompactHeaderButton(
                    tooltip: 'Subtitles',
                    icon: LucideIcons.captions,
                    color: scheme.primary,
                    background: scheme.surfaceContainerHigh,
                    onPressed: () => showTranscriptSheet(context),
                  ),
                  const SizedBox(width: 4),
                  _CompactHeaderButton(
                    tooltip: 'Save to List',
                    icon: LucideIcons.listPlus,
                    color: c.inkPrimary,
                    background: scheme.surfaceContainerHigh,
                    onPressed: () => showAddToListSheet(context, item: item),
                  ),
                  const SizedBox(width: 4),
                  _CompactHeaderButton(
                    tooltip: 'Download',
                    icon: LucideIcons.download,
                    color: c.inkPrimary,
                    background: scheme.surfaceContainerHigh,
                    onPressed: () =>
                        showDownloadConfigSheet(context, item: item),
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 36,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      LucideIcons.chevronDown,
                      size: 21,
                      color: c.inkSecondary,
                    ),
                  ),
                ],
              ),

              // YouTube Music-style sliding Audio | Video pill switcher
              if (canSwitchVideo) ...[
                const SizedBox(height: 12),
                _MediaModeSwitcher(
                  isVideo: isVideoMode,
                  onChanged: (wantVideo) {
                    if (wantVideo == isVideoMode) return;
                    HapticFeedback.selectionClick();
                    if (wantVideo) {
                      inlineNotifier.switchToVideo();
                    } else {
                      inlineNotifier.switchToAudio(resumePlayback: true);
                    }
                  },
                ),
                const SizedBox(height: 14),
              ] else
                const SizedBox(height: 18),

              // Hero slot: crossfades seamlessly between Thumbnail & Live Inline Media3 Video!
              AspectRatio(
                aspectRatio: 16 / 9,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: isVideoMode
                      ? const InlineVideoPlayer(key: ValueKey('inline_video'))
                      : Hero(
                          key: ValueKey('artwork_${item.id}'),
                          tag: 'artwork_${item.id}',
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: accentTint.withValues(alpha: 0.24),
                                  blurRadius: 36,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: MediaArtwork(
                              url: item.thumbnailUrl,
                              contentType: item.contentType,
                              seed: item.accentSeed,
                              borderRadius: 28,
                            ),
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
                    const SizedBox(height: 5),
                    Text(
                      item.channel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(color: accentTint),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (!isVideoMode) ...[
                // Compact Live Caption Strip (tap for full bilingual RTL transcript)
                _LiveCaptionStrip(
                  positionMs: state.position.inMilliseconds,
                  onTap: () => showTranscriptSheet(context),
                ),
                const SizedBox(height: 12),
              ],

              // Interactive Waveform with A-B Loop Range Highlight & Chapter Ticks
              AcousticWaveform(
                seed: item.accentSeed,
                progress: state.progress,
                bufferedProgress: state.bufferedProgress,
                loopStartProgress: loopStartRatio,
                loopEndProgress: loopEndRatio,
                markerPositions: state.duration.inSeconds > 0
                    ? state.chapters
                        .map((ch) => ch.startSeconds / state.duration.inSeconds)
                        .toList(growable: false)
                    : const [],
                isPlaying: state.isPlaying,
                barCount: 52,
                height: 56,
                onSeek: (ratio) {
                  final targetMs =
                      (state.duration.inMilliseconds * ratio).round();
                  notifier.seekTo(Duration(milliseconds: targetMs));
                },
              ),
              const SizedBox(height: 8),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    OndaFormatters.duration(state.position),
                    style: text.labelMedium,
                  ),
                  if (state.abLoopStart != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: ShapeDecoration(
                        color: c.liveContainer,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        state.abLoopEnd != null
                            ? 'A–B ${OndaFormatters.duration(state.abLoopStart!)}–${OndaFormatters.duration(state.abLoopEnd!)}'
                            : 'A ${OndaFormatters.duration(state.abLoopStart!)} → tap B',
                        style: text.labelSmall?.copyWith(color: c.live),
                      ),
                    )
                  else if (state.chapters.isNotEmpty)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _showChaptersSheet(context, ref, state),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: ShapeDecoration(
                              color: scheme.surfaceContainerHigh,
                              shape: const StadiumBorder(),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.listOrdered,
                                  size: 12,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    state.currentChapterIndex >= 0
                                        ? state.chapters[state.currentChapterIndex].title
                                        : '${state.chapters.length} chapters',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.labelSmall?.copyWith(
                                      color: c.inkPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Text(
                    '-${OndaFormatters.duration(state.duration - state.position)}',
                    style: text.labelMedium,
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Expressive Transport Controls (Prev / -15s / Morphing Cookie Play / +30s / Next)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.filledTonal(
                    tooltip: 'Previous',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      notifier.skipPrevious();
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainer,
                      foregroundColor:
                          state.hasPrevious ? c.inkPrimary : c.inkMuted,
                    ),
                    icon: const Icon(LucideIcons.skipBack, size: 20),
                  ),
                  _SeekButton(
                    icon: LucideIcons.rotateCcw,
                    label: '15s',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      notifier.seekBy(const Duration(seconds: -15));
                    },
                  ),
                  ExpressivePlayButton(
                    isPlaying: state.isPlaying,
                    isBuffering: state.isBuffering,
                    size: 80,
                    backgroundColor: accentTint,
                    foregroundColor: c.canvas,
                    onTap: notifier.togglePlayPause,
                  ),
                  _SeekButton(
                    icon: LucideIcons.rotateCw,
                    label: '30s',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      notifier.seekBy(const Duration(seconds: 30));
                    },
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Next',
                    onPressed: state.hasNext
                        ? () {
                            HapticFeedback.selectionClick();
                            notifier.skipNext();
                          }
                        : null,
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.surfaceContainer,
                      foregroundColor:
                          state.hasNext ? c.inkPrimary : c.inkMuted,
                    ),
                    icon: const Icon(LucideIcons.skipForward, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Tonal Connected Speed Selector
              Container(
                padding: const EdgeInsets.all(4),
                decoration: ShapeDecoration(
                  color: scheme.surfaceContainer,
                  shape: const StadiumBorder(),
                ),
                child: Row(
                  children: NowPlayingSheet._speeds.map((spd) {
                    final selected = (state.speed - spd).abs() < 0.05;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          notifier.setSpeed(spd);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: ShapeDecoration(
                            color: selected
                                ? accentContainer
                                : Colors.transparent,
                            shape: const StadiumBorder(),
                          ),
                          child: Center(
                            child: Text(
                              '${spd == spd.roundToDouble() ? spd.toStringAsFixed(0) : spd}×',
                              style: text.labelMedium?.copyWith(
                                color: selected ? accentTint : c.inkSecondary,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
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

              // Tonal Connected Native EQ Selector
              Container(
                padding: const EdgeInsets.all(4),
                decoration: ShapeDecoration(
                  color: scheme.surfaceContainer,
                  shape: const StadiumBorder(),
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
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: ShapeDecoration(
                            color: selected
                                ? c.liveContainer
                                : Colors.transparent,
                            shape: const StadiumBorder(),
                          ),
                          child: Center(
                            child: Text(
                              preset.label,
                              style: text.labelSmall?.copyWith(
                                color: selected ? c.live : c.inkSecondary,
                                fontWeight: FontWeight.w700,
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

              // Compact Native Loudness / Preamp Boost (0 / +3 / +6 / +9 dB)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: ShapeDecoration(
                  color: scheme.surfaceContainer,
                  shape: const StadiumBorder(),
                ),
                child: Row(
                  children: const [0, 3, 6, 9].map((db) {
                    final selected = state.preampDb == db;
                    final label = db == 0 ? 'Boost Off' : '+$db dB';
                    return Expanded(
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(settingsProvider.notifier)
                              .setPreampDb(db);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: ShapeDecoration(
                            color: selected
                                ? scheme.secondaryContainer
                                : Colors.transparent,
                            shape: const StadiumBorder(),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: text.labelSmall?.copyWith(
                                color: selected
                                    ? scheme.onSecondaryContainer
                                    : c.inkSecondary,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
              const SizedBox(height: 14),

              // 4-Tile Expressive Tool Cluster
              Row(
                children: [
                  Expanded(
                    child: _UtilityTile(
                      icon: LucideIcons.bookmarkPlus,
                      label: 'Pin',
                      active: false,
                      onTap: () => _showPinMomentDialog(
                        context,
                        ref,
                        item,
                        state.position,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _UtilityTile(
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
                    child: _UtilityTile(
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
                    child: _UtilityTile(
                      icon: LucideIcons.listOrdered,
                      label: 'Queue',
                      active: state.queue.length > 1,
                      onTap: () => showQueueSheet(context),
                    ),
                  ),
                ],
              ),

              if (trackBookmarks.isNotEmpty) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: trackBookmarks.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final bm = trackBookmarks[index];
                      return InputChip(
                        avatar: Icon(
                          LucideIcons.bookmark,
                          size: 13,
                          color: scheme.primary,
                        ),
                        label: Text(
                          '${OndaFormatters.duration(bm.position)} · ${bm.label}',
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          notifier.seekTo(bm.position);
                        },
                        onDeleted: () => ref
                            .read(bookmarksProvider.notifier)
                            .deleteBookmark(bm.id),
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

  Future<void> _showPinMomentDialog(
    BuildContext context,
    WidgetRef ref,
    MediaItem item,
    Duration position,
  ) async {
    HapticFeedback.mediumImpact();
    final labelCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Pin ${OndaFormatters.duration(position)}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Label (optional)',
                  hintText: 'Key takeaway',
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  hintText: 'Add context or quote…',
                ),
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
              child: const Text('Pin'),
            ),
          ],
        ),
      );
      if (saved == true) {
        ref.read(bookmarksProvider.notifier).addBookmark(
              track: item,
              position: position,
              label: labelCtrl.text,
              note: noteCtrl.text,
            );
      }
    } finally {
      labelCtrl.dispose();
      noteCtrl.dispose();
    }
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
    final label = isBuffering ? 'BUF' : (isOffline ? 'OFF' : 'LIVE');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.16),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
          ),
        ],
      ),
    );
  }
}

class _CompactHeaderButton extends StatelessWidget {
  const _CompactHeaderButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.background,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final Color background;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        backgroundColor: background,
        foregroundColor: color,
      ),
      icon: Icon(icon, size: 17),
    );
  }
}

void _showAudioTrackPicker(
  BuildContext context,
  WidgetRef ref,
  AudioPlayerState state,
) {
  HapticFeedback.lightImpact();
  showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      final scheme = Theme.of(ctx).colorScheme;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Text('Audio Track', style: text.titleLarge),
          ),
          ...state.audioTracks.map((track) {
            final selected = track.id == state.activeAudioTrackKey;
            return ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: Icon(
                track.isOriginal
                    ? LucideIcons.mic
                    : LucideIcons.languages,
                size: 19,
                color: selected ? scheme.primary : null,
              ),
              title: Text(track.label),
              subtitle: Text(
                '${track.bitrateKbps} kbps ${track.format.toUpperCase()}',
              ),
              trailing: selected
                  ? Icon(LucideIcons.check, color: scheme.primary)
                  : null,
              onTap: () {
                HapticFeedback.selectionClick();
                ref.read(audioPlayerProvider.notifier).switchAudioTrack(track);
                Navigator.of(ctx).pop();
              },
            );
          }),
        ],
      );
    },
  );
}

void _showChaptersSheet(
  BuildContext context,
  WidgetRef ref,
  AudioPlayerState state,
) {
  HapticFeedback.lightImpact();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) {
      final text = Theme.of(ctx).textTheme;
      final scheme = Theme.of(ctx).colorScheme;
      final activeIdx = state.currentChapterIndex;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
              child: Row(
                children: [
                  Text('Chapters', style: text.titleLarge),
                  const Spacer(),
                  Text('${state.chapters.length}', style: text.labelMedium),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount: state.chapters.length,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemBuilder: (ctx, index) {
                  final ch = state.chapters[index];
                  final selected = index == activeIdx;
                  return ListTile(
                    selected: selected,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: Text(
                      OndaFormatters.durationSeconds(ch.startSeconds),
                      style: text.labelMedium?.copyWith(
                        color: selected ? scheme.primary : null,
                      ),
                    ),
                    title: Text(
                      ch.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref
                          .read(audioPlayerProvider.notifier)
                          .seekTo(Duration(seconds: ch.startSeconds));
                      Navigator.of(ctx).pop();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _SeekButton extends StatelessWidget {
  const _SeekButton({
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
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: c.inkPrimary),
            const SizedBox(height: 3),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _UtilityTile extends StatelessWidget {
  const _UtilityTile({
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
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: active ? scheme.primaryContainer : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: active ? scheme.onPrimaryContainer : c.inkSecondary,
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: active ? scheme.onPrimaryContainer : c.inkPrimary,
                      fontSize: 11,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveCaptionStrip extends ConsumerWidget {
  const _LiveCaptionStrip({
    required this.positionMs,
    required this.onTap,
  });

  final int positionMs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final transcriptAsync = ref.watch(activeTranscriptProvider);
    final mode = ref.watch(settingsProvider.select((s) => s.subtitleDisplayMode));

    final payload = transcriptAsync.value;
    String? line;
    String? subLine;
    if (payload != null && payload.cues.isNotEmpty) {
      final idx = payload.findActiveCueIndex(positionMs);
      if (idx >= 0) {
        final cue = payload.cues[idx];
        final useTranslated =
            mode != SubtitleDisplayMode.originalOnly && cue.hasTranslation;
        line = useTranslated ? cue.translatedText! : cue.text;
        if (mode == SubtitleDisplayMode.bilingual && cue.hasTranslation) {
          subLine = cue.text;
        }
      }
    }

    final displayLine = line ??
        (transcriptAsync.isLoading
            ? 'Loading captions…'
            : (transcriptAsync.hasError
                ? 'Captions unavailable · Tap to retry'
                : (payload?.message ?? 'Tap for live translated transcript')));
    final rtl = line != null && isRtlText(line);

    return Material(
      color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                LucideIcons.captions,
                size: 16,
                color: line != null ? scheme.primary : c.inkMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Directionality(
                      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                      child: Text(
                        displayLine,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: rtl ? TextAlign.right : TextAlign.left,
                        style: TextStyle(
                          fontSize: line != null ? 13.5 : 12.5,
                          height: rtl ? 1.55 : 1.32,
                          letterSpacing: rtl ? 0 : 0,
                          fontWeight:
                              line != null ? FontWeight.w600 : FontWeight.w500,
                          color: line != null ? c.inkPrimary : c.inkMuted,
                          fontFamilyFallback: const [
                            'Noto Sans Arabic',
                            'Roboto',
                            'sans-serif',
                          ],
                        ),
                      ),
                    ),
                    if (subLine != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: c.inkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(LucideIcons.chevronRight, size: 16, color: c.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sleek YouTube Music-style sliding Audio | Video connected pill switcher.
class _MediaModeSwitcher extends StatelessWidget {
  const _MediaModeSwitcher({
    required this.isVideo,
    required this.onChanged,
  });

  final bool isVideo;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 212,
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: ShapeDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.92),
        shape: StadiumBorder(
          side: BorderSide(color: c.border.withValues(alpha: 0.45)),
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: isVideo ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: scheme.primary,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const ValueKey('mode_switcher_audio'),
                  customBorder: const StadiumBorder(),
                  onTap: () => onChanged(false),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.headphones,
                          size: 13.5,
                          color: !isVideo ? scheme.onPrimary : c.inkSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Audio',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: !isVideo ? scheme.onPrimary : c.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  key: const ValueKey('mode_switcher_video'),
                  customBorder: const StadiumBorder(),
                  onTap: () => onChanged(true),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.monitorPlay,
                          size: 13.5,
                          color: isVideo ? scheme.onPrimary : c.inkSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Video',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isVideo ? scheme.onPrimary : c.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
