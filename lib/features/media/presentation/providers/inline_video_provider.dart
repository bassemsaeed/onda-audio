import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/media_models.dart';
import 'media_providers.dart';

/// Represents a SponsorBlock skip/prompt event emitted by `OndaInlineVideoEngine`.
class InlineSponsorEvent {
  const InlineSponsorEvent({
    required this.id,
    required this.action,
    required this.category,
    required this.label,
    required this.startMs,
    required this.endMs,
    required this.colorArgb,
  });

  final String id;
  final String action; // 'prompt' or 'skipped'
  final String category;
  final String label;
  final int startMs;
  final int endMs;
  final int colorArgb;

  factory InlineSponsorEvent.fromNativeMap(Map<Object?, Object?> map) {
    return InlineSponsorEvent(
      id: (map['id'] as String?) ?? '',
      action: (map['action'] as String?) ?? 'prompt',
      category: (map['category'] as String?) ?? 'sponsor',
      label: (map['label'] as String?) ?? 'Sponsor',
      startMs: (map['startMs'] as num?)?.toInt() ?? 0,
      endMs: (map['endMs'] as num?)?.toInt() ?? 0,
      colorArgb: (map['color'] as num?)?.toInt() ?? 0xFF00D400,
    );
  }
}

/// Quality option reported by `OndaInlineVideoEngine`.
class InlineVideoQualityOption {
  const InlineVideoQualityOption({
    required this.height,
    required this.label,
    required this.codec,
    required this.fps,
  });

  final int height;
  final String label;
  final String codec;
  final int fps;

  factory InlineVideoQualityOption.fromNativeMap(Map<Object?, Object?> map) {
    return InlineVideoQualityOption(
      height: (map['height'] as num?)?.toInt() ?? 0,
      label: (map['label'] as String?) ?? 'Auto',
      codec: (map['codec'] as String?) ?? 'h264',
      fps: (map['fps'] as num?)?.toInt() ?? 30,
    );
  }
}

/// Immutable state for the inline Media3 `TextureView` video player rendered
/// inside `NowPlayingSheet`'s thumbnail slot.
class InlineVideoState {
  const InlineVideoState({
    this.isActive = false,
    this.videoId = '',
    this.status = 'idle',
    this.positionMs = 0,
    this.bufferedMs = 0,
    this.durationMs = 0,
    this.videoWidth = 16,
    this.videoHeight = 9,
    this.qualityLabel = 'Auto',
    this.qualities = const [],
    this.errorMessage,
    this.sponsorEvent,
    this.isLocal = false,
  });

  final bool isActive;
  final String videoId;
  final String status; // 'idle' | 'buffering' | 'playing' | 'paused' | 'completed'
  final int positionMs;
  final int bufferedMs;
  final int durationMs;
  final int videoWidth;
  final int videoHeight;
  final String qualityLabel;
  final List<InlineVideoQualityOption> qualities;
  final String? errorMessage;
  final InlineSponsorEvent? sponsorEvent;
  final bool isLocal;

  bool get isPlaying => status == 'playing';
  bool get isBuffering => status == 'buffering';
  bool get isCompleted => status == 'completed';

  double get aspectRatio {
    if (videoWidth <= 0 || videoHeight <= 0) return 16 / 9;
    return (videoWidth / videoHeight).clamp(0.75, 2.2);
  }

  InlineVideoState copyWith({
    bool? isActive,
    String? videoId,
    String? status,
    int? positionMs,
    int? bufferedMs,
    int? durationMs,
    int? videoWidth,
    int? videoHeight,
    String? qualityLabel,
    List<InlineVideoQualityOption>? qualities,
    String? errorMessage,
    bool clearError = false,
    InlineSponsorEvent? sponsorEvent,
    bool clearSponsor = false,
    bool? isLocal,
  }) {
    return InlineVideoState(
      isActive: isActive ?? this.isActive,
      videoId: videoId ?? this.videoId,
      status: status ?? this.status,
      positionMs: positionMs ?? this.positionMs,
      bufferedMs: bufferedMs ?? this.bufferedMs,
      durationMs: durationMs ?? this.durationMs,
      videoWidth: videoWidth ?? this.videoWidth,
      videoHeight: videoHeight ?? this.videoHeight,
      qualityLabel: qualityLabel ?? this.qualityLabel,
      qualities: qualities ?? this.qualities,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      sponsorEvent:
          clearSponsor ? null : (sponsorEvent ?? this.sponsorEvent),
      isLocal: isLocal ?? this.isLocal,
    );
  }
}

/// Manages mutually-exclusive Audio <-> Inline Video <-> Fullscreen Video
/// transitions with zero double audio and exact `positionMs` handoff.
class InlineVideoNotifier extends Notifier<InlineVideoState> {
  StreamSubscription<Map<Object?, Object?>>? _sub;
  Timer? _sponsorDismissTimer;
  int _modeSeq = 0;

  @override
  InlineVideoState build() {
    final bridge = ref.watch(nativeBridgeProvider);
    _sub?.cancel();
    _sub = bridge.inlineVideoEvents().listen(
      _onNativeEvent,
      onError: (Object _, StackTrace _) {},
    );
    ref.onDispose(() {
      _modeSeq++;
      _sponsorDismissTimer?.cancel();
      _sponsorDismissTimer = null;
      _sub?.cancel();
      _sub = null;
    });
    return const InlineVideoState();
  }

  void _onNativeEvent(Map<Object?, Object?> event) {
    if (!ref.mounted || !state.isActive) return;
    final type = event['type'] as String?;
    final eventVideoId = (event['videoId'] as String?) ?? '';
    if (eventVideoId.isNotEmpty &&
        state.videoId.isNotEmpty &&
        eventVideoId != state.videoId) {
      return;
    }

    switch (type) {
      case 'state':
        final posMs = (event['positionMs'] as num?)?.toInt() ?? state.positionMs;
        final bufMs = (event['bufferedMs'] as num?)?.toInt() ?? state.bufferedMs;
        final durMs = (event['durationMs'] as num?)?.toInt() ?? state.durationMs;
        final status = (event['status'] as String?) ?? state.status;
        final rawQualities =
            (event['qualities'] as List<dynamic>? ?? const [])
                .whereType<Map<Object?, Object?>>()
                .map(InlineVideoQualityOption.fromNativeMap)
                .toList(growable: false);

        state = state.copyWith(
          status: status,
          positionMs: posMs,
          bufferedMs: bufMs,
          durationMs: durMs > 0 ? durMs : state.durationMs,
          videoWidth: (event['width'] as num?)?.toInt() ?? state.videoWidth,
          videoHeight: (event['height'] as num?)?.toInt() ?? state.videoHeight,
          qualityLabel:
              (event['qualityLabel'] as String?) ?? state.qualityLabel,
          qualities: rawQualities.isNotEmpty ? rawQualities : state.qualities,
          clearError: status == 'playing',
        );

        // Keep shared player position/duration synchronized for subtitles,
        // chapters, notes, and waveform scrub bar!
        ref.read(audioPlayerProvider.notifier).syncFromVideoHandoff(
              position: Duration(milliseconds: posMs),
              duration: durMs > 0 ? Duration(milliseconds: durMs) : null,
              completed: status == 'completed',
              playingState: status == 'playing',
            );

      case 'sponsor':
        final ev = InlineSponsorEvent.fromNativeMap(event);
        state = state.copyWith(sponsorEvent: ev);
        _sponsorDismissTimer?.cancel();
        _sponsorDismissTimer = Timer(
          Duration(seconds: ev.action == 'skipped' ? 5 : 8),
          () {
            if (!ref.mounted) return;
            if (state.sponsorEvent?.id == ev.id) {
              state = state.copyWith(clearSponsor: true);
            }
          },
        );

      case 'error':
        state = state.copyWith(
          status: 'paused',
          errorMessage: (event['message'] as String?) ?? 'Video playback error',
        );
    }
  }

  /// Switches the active track in `NowPlayingSheet` to live inline Media3 video
  /// right inside the thumbnail slot, pausing background audio first.
  Future<void> switchToVideo() async {
    final audioState = ref.read(audioPlayerProvider);
    final item = audioState.currentItem;
    if (item == null) return;
    if (state.isActive && state.videoId == item.id) return;

    final seq = ++_modeSeq;
    final audioNotifier = ref.read(audioPlayerProvider.notifier);
    final bridge = ref.read(nativeBridgeProvider);
    final settings = ref.read(settingsProvider);

    // Prefer an offline completed MP4 from Vault if available for zero data usage!
    final downloads = ref.read(downloadsProvider);
    String? offlineVideoPath;
    for (final task in downloads) {
      if (task.item.id == item.id &&
          task.format == DownloadFormat.video &&
          task.status is DownloadCompleted) {
        offlineVideoPath = (task.status as DownloadCompleted).localPath;
        break;
      }
    }

    final startPosMs = audioState.position.inMilliseconds.clamp(0, 86400000);

    // Always pause background audio BEFORE starting inline video to guarantee zero overlap.
    await audioNotifier.pauseForVideoHandoff();
    if (seq != _modeSeq || !ref.mounted) return;

    state = InlineVideoState(
      isActive: true,
      videoId: item.id,
      status: 'buffering',
      positionMs: startPosMs,
      durationMs: audioState.duration.inMilliseconds,
      qualityLabel: offlineVideoPath != null ? 'Offline' : 'Auto',
      isLocal: offlineVideoPath != null,
    );

    final started = await bridge.startInlineVideo(
      videoId: item.id,
      isLocal: offlineVideoPath != null,
      localPath: offlineVideoPath,
      positionMs: startPosMs,
      speed: audioState.speed,
      preampDb: settings.preampDb,
      audioTrackKey: audioState.activeAudioTrackKey,
      wifiMaxHeight: settings.videoWifiQuality.targetHeight,
      cellularMaxHeight: settings.videoCellularQuality.targetHeight,
      preferCodec: settings.videoPreferCodec,
      sponsorBlockJson: jsonEncode(settings.sponsorBlockCategories),
    );
    if (seq != _modeSeq || !ref.mounted) return;
    if (!started) {
      state = state.copyWith(
        status: 'paused',
        errorMessage: 'Inline video is available on Android.',
      );
    }
  }

  /// Stops inline video and resumes background audio at the exact timestamp.
  Future<void> switchToAudio({bool resumePlayback = true}) async {
    if (!state.isActive) return;
    _modeSeq++;
    _sponsorDismissTimer?.cancel();
    final bridge = ref.read(nativeBridgeProvider);
    final audioNotifier = ref.read(audioPlayerProvider.notifier);
    final audioState = ref.read(audioPlayerProvider);
    final item = audioState.currentItem;
    final fallbackPosMs = state.positionMs;
    final wasLocalVideo = state.isLocal;

    final nativePosMs = await bridge.stopInlineVideo();
    final handoffMs = nativePosMs > 0 ? nativePosMs : fallbackPosMs;
    if (!ref.mounted) return;

    state = const InlineVideoState();
    final handoffPos = Duration(milliseconds: handoffMs.clamp(0, 86400000));

    audioNotifier.syncFromVideoHandoff(
      position: handoffPos,
      playingState: false,
    );

    if (resumePlayback && item != null) {
      if (audioState.isOfflineSource && !wasLocalVideo) {
        await audioNotifier.seekTo(handoffPos);
        await audioNotifier.togglePlayPause();
      } else {
        await audioNotifier.playLiveAudio(
          item,
          queue: audioState.queue.isNotEmpty ? audioState.queue : [item],
          queueIndex: audioState.queueIndex >= 0 ? audioState.queueIndex : 0,
          startAt: handoffPos,
        );
      }
    }
  }

  /// Stops inline video without resuming audio (e.g. when `NowPlayingSheet`
  /// closes or a new track starts from Discovery/Search/Library).
  Future<int> stopSilently({bool syncPosition = true}) async {
    if (!state.isActive) return 0;
    _modeSeq++;
    _sponsorDismissTimer?.cancel();
    final fallbackPosMs = state.positionMs;
    final nativePosMs = await ref.read(nativeBridgeProvider).stopInlineVideo();
    final handoffMs = nativePosMs > 0 ? nativePosMs : fallbackPosMs;
    if (!ref.mounted) return handoffMs;
    state = const InlineVideoState();
    if (syncPosition) {
      ref.read(audioPlayerProvider.notifier).syncFromVideoHandoff(
            position: Duration(milliseconds: handoffMs.clamp(0, 86400000)),
            playingState: false,
          );
    }
    return handoffMs;
  }

  /// Hands off the live inline video smoothly into fullscreen `OndaVideoActivity`.
  Future<VideoPlayerResult?> expandFullscreen() async {
    final posMs = await stopSilently(syncPosition: true);
    if (!ref.mounted) return null;
    final result = await ref.read(audioPlayerProvider.notifier).openInVideoPlayer(
          overridePositionMs: posMs > 0 ? posMs : null,
        );
    return result;
  }

  Future<void> togglePlayPause() async {
    if (!state.isActive) return;
    final bridge = ref.read(nativeBridgeProvider);
    if (state.isPlaying) {
      state = state.copyWith(status: 'paused');
      await bridge.pauseInlineVideo();
    } else {
      if (state.isCompleted) {
        await bridge.seekInlineVideo(0);
      }
      state = state.copyWith(status: 'playing');
      await bridge.resumeInlineVideo();
    }
  }

  Future<void> seekTo(int positionMs) async {
    if (!state.isActive) return;
    final clamped = state.durationMs > 0
        ? positionMs.clamp(0, state.durationMs)
        : (positionMs < 0 ? 0 : positionMs);
    state = state.copyWith(positionMs: clamped, clearSponsor: true);
    await ref.read(nativeBridgeProvider).seekInlineVideo(clamped);
  }

  Future<void> seekByMs(int deltaMs) => seekTo(state.positionMs + deltaMs);

  Future<void> setSpeed(double speed) async {
    if (!state.isActive) return;
    await ref.read(nativeBridgeProvider).setInlineVideoSpeed(speed);
  }

  Future<void> setPreampDb(int db) async {
    if (!state.isActive) return;
    await ref.read(nativeBridgeProvider).setInlineVideoPreampDb(db);
  }

  Future<void> selectQuality({required int height, String? codec}) async {
    if (!state.isActive) return;
    state = state.copyWith(
      status: 'buffering',
      qualityLabel: height <= 0 ? 'Auto' : '${height}p',
    );
    await ref
        .read(nativeBridgeProvider)
        .selectInlineVideoQuality(height: height, codec: codec);
  }

  Future<void> skipSponsor() async {
    final ev = state.sponsorEvent;
    if (ev == null) return;
    state = state.copyWith(clearSponsor: true);
    await ref
        .read(nativeBridgeProvider)
        .skipInlineSponsor(id: ev.id, endMs: ev.endMs);
  }

  Future<void> undoSponsorSkip() async {
    final ev = state.sponsorEvent;
    if (ev == null) return;
    state = state.copyWith(clearSponsor: true);
    await seekTo(ev.startMs);
  }

  void dismissSponsor() {
    _sponsorDismissTimer?.cancel();
    state = state.copyWith(clearSponsor: true);
  }
}

final inlineVideoProvider =
    NotifierProvider<InlineVideoNotifier, InlineVideoState>(
  InlineVideoNotifier.new,
);
