import 'package:flutter/foundation.dart';

/// Content classification for organizing streams and downloads.
enum ContentType {
  lecture,
  podcast,
  video,
  fun;

  String get label => switch (this) {
        ContentType.lecture => 'Lecture',
        ContentType.podcast => 'Podcast',
        ContentType.video => 'Video',
        ContentType.fun => 'Fun',
      };

  static ContentType fromKey(String? raw) => switch (raw?.toLowerCase()) {
        'lecture' => ContentType.lecture,
        'podcast' => ContentType.podcast,
        'fun' => ContentType.fun,
        _ => ContentType.video,
      };
}

/// Download container format: audio-only or full video.
enum DownloadFormat {
  audio,
  video;

  String get label => switch (this) {
        DownloadFormat.audio => 'Audio',
        DownloadFormat.video => 'Video',
      };
}

/// Native Android EQ / acoustic preset bridged to Kotlin LoudnessEnhancer.
enum EqPreset {
  flat,
  voiceBoost,
  deepBass,
  lateNight;

  String get label => switch (this) {
        EqPreset.flat => 'Studio',
        EqPreset.voiceBoost => 'Voice+',
        EqPreset.deepBass => 'Bass',
        EqPreset.lateNight => 'Night',
      };

  String get nativeKey => switch (this) {
        EqPreset.flat => 'flat',
        EqPreset.voiceBoost => 'voice_boost',
        EqPreset.deepBass => 'deep_bass',
        EqPreset.lateNight => 'late_night',
      };
}

/// Represents a YouTube item returned by native Kotlin search or curated feed.
@immutable
class MediaItem {
  const MediaItem({
    required this.id,
    required this.url,
    required this.title,
    required this.channel,
    required this.durationSeconds,
    required this.thumbnailUrl,
    required this.contentType,
    this.viewCount = 0,
    this.publishedText = '',
    this.isLive = false,
    this.accentSeed = 0,
    this.resumePositionSeconds = 0,
  });

  final String id;
  final String url;
  final String title;
  final String channel;
  final int durationSeconds;
  final String thumbnailUrl;
  final ContentType contentType;
  final int viewCount;
  final String publishedText;
  final bool isLive;
  final int accentSeed;
  final int resumePositionSeconds;

  double get resumeProgress {
    if (durationSeconds <= 0 || resumePositionSeconds <= 0) return 0;
    return (resumePositionSeconds / durationSeconds).clamp(0.0, 1.0);
  }

  MediaItem copyWith({
    String? id,
    String? url,
    String? title,
    String? channel,
    int? durationSeconds,
    String? thumbnailUrl,
    ContentType? contentType,
    int? viewCount,
    String? publishedText,
    bool? isLive,
    int? accentSeed,
    int? resumePositionSeconds,
  }) {
    return MediaItem(
      id: id ?? this.id,
      url: url ?? this.url,
      title: title ?? this.title,
      channel: channel ?? this.channel,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      contentType: contentType ?? this.contentType,
      viewCount: viewCount ?? this.viewCount,
      publishedText: publishedText ?? this.publishedText,
      isLive: isLive ?? this.isLive,
      accentSeed: accentSeed ?? this.accentSeed,
      resumePositionSeconds:
          resumePositionSeconds ?? this.resumePositionSeconds,
    );
  }

  factory MediaItem.fromNativeMap(Map<Object?, Object?> map) {
    final id = (map['id'] as String?) ?? '';
    return MediaItem(
      id: id,
      url: (map['url'] as String?) ?? 'https://www.youtube.com/watch?v=$id',
      title: (map['title'] as String?) ?? 'Untitled',
      channel: (map['channel'] as String?) ?? 'Unknown',
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      thumbnailUrl: (map['thumbnailUrl'] as String?) ?? '',
      contentType: ContentType.fromKey(map['contentType'] as String?),
      viewCount: (map['viewCount'] as num?)?.toInt() ?? 0,
      publishedText: (map['publishedText'] as String?) ?? '',
      isLive: (map['isLive'] as bool?) ?? false,
      accentSeed: id.hashCode.abs(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MediaItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          contentType == other.contentType &&
          resumePositionSeconds == other.resumePositionSeconds;

  @override
  int get hashCode => Object.hash(id, contentType, resumePositionSeconds);
}

/// Custom user-created playlist / media list inside the Library.
@immutable
class MediaList {
  const MediaList({
    required this.id,
    required this.name,
    required this.items,
    required this.accentType,
    this.pinned = false,
  });

  final String id;
  final String name;
  final List<MediaItem> items;
  final ContentType accentType;
  final bool pinned;

  int get totalDurationSeconds =>
      items.fold<int>(0, (sum, item) => sum + item.durationSeconds);

  MediaList copyWith({
    String? name,
    List<MediaItem>? items,
    ContentType? accentType,
    bool? pinned,
  }) {
    return MediaList(
      id: id,
      name: name ?? this.name,
      items: items ?? this.items,
      accentType: accentType ?? this.accentType,
      pinned: pinned ?? this.pinned,
    );
  }
}

/// Timestamped moment pinned inside a lecture, podcast, or video.
@immutable
class AudioBookmark {
  const AudioBookmark({
    required this.id,
    required this.trackId,
    required this.position,
    required this.label,
  });

  final String id;
  final String trackId;
  final Duration position;
  final String label;
}

/// A selectable stream quality returned by Kotlin NewPipeExtractor.
@immutable
class StreamOption {
  const StreamOption({
    required this.url,
    required this.format,
    required this.qualityLabel,
    required this.extension,
    required this.estimatedBytes,
    this.bitrateKbps = 0,
    this.resolution = '',
  });

  final String url;
  final DownloadFormat format;
  final String qualityLabel;
  final String extension;
  final int estimatedBytes;
  final int bitrateKbps;
  final String resolution;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StreamOption &&
          url == other.url &&
          format == other.format &&
          qualityLabel == other.qualityLabel;

  @override
  int get hashCode => Object.hash(url, format, qualityLabel);
}

/// Direct playable & downloadable streams resolved for a YouTube video.
@immutable
class ResolvedMediaStreams {
  const ResolvedMediaStreams({
    required this.videoId,
    required this.bestAudioUrl,
    required this.audioOptions,
    required this.videoOptions,
    this.isNativeResolved = false,
  });

  final String videoId;
  final String bestAudioUrl;
  final List<StreamOption> audioOptions;
  final List<StreamOption> videoOptions;
  final bool isNativeResolved;
}

/// Exhaustive download status using Dart 3 sealed classes.
sealed class DownloadStatus {
  const DownloadStatus();
}

final class DownloadQueued extends DownloadStatus {
  const DownloadQueued();
}

final class DownloadActive extends DownloadStatus {
  const DownloadActive({
    required this.downloadedBytes,
    required this.totalBytes,
    required this.speedBytesPerSec,
  });

  final int downloadedBytes;
  final int totalBytes;
  final int speedBytesPerSec;

  double get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
}

final class DownloadPaused extends DownloadStatus {
  const DownloadPaused({
    required this.downloadedBytes,
    required this.totalBytes,
  });

  final int downloadedBytes;
  final int totalBytes;

  double get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
}

final class DownloadCompleted extends DownloadStatus {
  const DownloadCompleted({
    required this.localPath,
    required this.totalBytes,
    required this.completedAt,
  });

  final String localPath;
  final int totalBytes;
  final DateTime completedAt;
}

final class DownloadFailed extends DownloadStatus {
  const DownloadFailed(this.message);
  final String message;
}

/// Represents a downloaded or actively downloading item in the Vault.
@immutable
class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.item,
    required this.format,
    required this.contentType,
    required this.qualityLabel,
    required this.streamUrl,
    required this.fileName,
    required this.status,
  });

  final String id;
  final MediaItem item;
  final DownloadFormat format;
  final ContentType contentType;
  final String qualityLabel;
  final String streamUrl;
  final String fileName;
  final DownloadStatus status;

  DownloadTask copyWith({
    ContentType? contentType,
    DownloadStatus? status,
  }) {
    return DownloadTask(
      id: id,
      item: item,
      format: format,
      contentType: contentType ?? this.contentType,
      qualityLabel: qualityLabel,
      streamUrl: streamUrl,
      fileName: fileName,
      status: status ?? this.status,
    );
  }
}

enum PlaybackStatus { idle, buffering, playing, paused, completed, error }

/// Live audio player state with Up Next queue, EQ preset, A-B loop, and sleep timer.
@immutable
class AudioPlayerState {
  const AudioPlayerState({
    this.currentItem,
    this.status = PlaybackStatus.idle,
    this.position = Duration.zero,
    this.buffered = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1.0,
    this.eqPreset = EqPreset.flat,
    this.isOfflineSource = false,
    this.isNativeEngine = false,
    this.queue = const [],
    this.queueIndex = -1,
    this.sleepTimerRemaining,
    this.sleepAtEndOfTrack = false,
    this.abLoopStart,
    this.abLoopEnd,
    this.errorMessage,
  });

  final MediaItem? currentItem;
  final PlaybackStatus status;
  final Duration position;
  final Duration buffered;
  final Duration duration;
  final double speed;
  final EqPreset eqPreset;
  final bool isOfflineSource;
  final bool isNativeEngine;
  final List<MediaItem> queue;
  final int queueIndex;
  final Duration? sleepTimerRemaining;
  final bool sleepAtEndOfTrack;
  final Duration? abLoopStart;
  final Duration? abLoopEnd;
  final String? errorMessage;

  bool get hasTrack => currentItem != null;
  bool get isPlaying => status == PlaybackStatus.playing;
  bool get isBuffering => status == PlaybackStatus.buffering;
  bool get hasNext => queueIndex >= 0 && queueIndex < queue.length - 1;
  bool get hasPrevious => queueIndex > 0;
  bool get isAbLoopActive => abLoopStart != null && abLoopEnd != null;

  double get progress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  double get bufferedProgress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (buffered.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  AudioPlayerState copyWith({
    MediaItem? currentItem,
    PlaybackStatus? status,
    Duration? position,
    Duration? buffered,
    Duration? duration,
    double? speed,
    EqPreset? eqPreset,
    bool? isOfflineSource,
    bool? isNativeEngine,
    List<MediaItem>? queue,
    int? queueIndex,
    Duration? sleepTimerRemaining,
    bool clearSleepTimer = false,
    bool? sleepAtEndOfTrack,
    Duration? abLoopStart,
    Duration? abLoopEnd,
    bool clearAbLoop = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AudioPlayerState(
      currentItem: currentItem ?? this.currentItem,
      status: status ?? this.status,
      position: position ?? this.position,
      buffered: buffered ?? this.buffered,
      duration: duration ?? this.duration,
      speed: speed ?? this.speed,
      eqPreset: eqPreset ?? this.eqPreset,
      isOfflineSource: isOfflineSource ?? this.isOfflineSource,
      isNativeEngine: isNativeEngine ?? this.isNativeEngine,
      queue: queue ?? this.queue,
      queueIndex: queueIndex ?? this.queueIndex,
      sleepTimerRemaining: clearSleepTimer
          ? null
          : (sleepTimerRemaining ?? this.sleepTimerRemaining),
      sleepAtEndOfTrack: sleepAtEndOfTrack ?? this.sleepAtEndOfTrack,
      abLoopStart: clearAbLoop ? null : (abLoopStart ?? this.abLoopStart),
      abLoopEnd: clearAbLoop ? null : (abLoopEnd ?? this.abLoopEnd),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Telemetry about the active Kotlin native stack.
@immutable
class NativeEngineInfo {
  const NativeEngineInfo({
    required this.extractor,
    required this.player,
    required this.downloader,
    required this.isAndroidNative,
  });

  final String extractor;
  final String player;
  final String downloader;
  final bool isAndroidNative;

  static const fallback = NativeEngineInfo(
    extractor: 'Simulated Catalog (Android uses NewPipeExtractor)',
    player: 'Simulated Audio Clock (Android uses Media3 MediaSessionService)',
    downloader: 'Simulated Transfer (Android uses OkHttp Coroutines)',
    isAndroidNative: false,
  );
}
