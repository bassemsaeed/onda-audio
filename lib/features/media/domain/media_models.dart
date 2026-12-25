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

  static DownloadFormat fromKey(String? raw) =>
      raw == 'video' ? DownloadFormat.video : DownloadFormat.audio;
}

/// Native Android EQ / acoustic preset bridged to OndaPlaybackService LoudnessEnhancer.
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

/// Search scope inside the Search tab.
enum SearchMode {
  videos,
  channels;

  String get label => switch (this) {
        SearchMode.videos => 'Videos',
        SearchMode.channels => 'Channels',
      };
}

/// Represents a YouTube channel returned by native NewPipeExtractor search.
@immutable
class ChannelItem {
  const ChannelItem({
    required this.id,
    required this.url,
    required this.name,
    required this.avatarUrl,
    this.subscriberCount = -1,
    this.description = '',
    this.verified = false,
  });

  final String id;
  final String url;
  final String name;
  final String avatarUrl;
  final int subscriberCount;
  final String description;
  final bool verified;

  factory ChannelItem.fromNativeMap(Map<Object?, Object?> map) {
    final url = (map['url'] as String?) ?? '';
    return ChannelItem(
      id: (map['id'] as String?) ?? url,
      url: url,
      name: (map['name'] as String?) ?? 'Channel',
      avatarUrl: (map['avatarUrl'] as String?) ?? '',
      subscriberCount: (map['subscriberCount'] as num?)?.toInt() ?? -1,
      description: (map['description'] as String?) ?? '',
      verified: (map['verified'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'name': name,
        'avatarUrl': avatarUrl,
        'subscriberCount': subscriberCount,
        'description': description,
        'verified': verified,
      };

  static ChannelItem? fromJson(Map<String, dynamic> json) {
    final url = (json['url'] as String?) ?? '';
    if (url.isEmpty) return null;
    return ChannelItem(
      id: (json['id'] as String?) ?? url,
      url: url,
      name: (json['name'] as String?) ?? 'Channel',
      avatarUrl: (json['avatarUrl'] as String?) ?? '',
      subscriberCount: (json['subscriberCount'] as num?)?.toInt() ?? -1,
      description: (json['description'] as String?) ?? '',
      verified: (json['verified'] as bool?) ?? false,
    );
  }
}

/// Full channel header + videos returned by native `ChannelInfo` + `ChannelTabInfo`.
@immutable
class ChannelPageData {
  const ChannelPageData({
    required this.url,
    required this.name,
    required this.avatarUrl,
    required this.bannerUrl,
    required this.subscriberCount,
    required this.description,
    required this.verified,
    required this.videos,
  });

  final String url;
  final String name;
  final String avatarUrl;
  final String bannerUrl;
  final int subscriberCount;
  final String description;
  final bool verified;
  final List<MediaItem> videos;

  factory ChannelPageData.fromNativeMap(Map<Object?, Object?> map) {
    final rawVideos = map['videos'] as List<dynamic>? ?? const [];
    return ChannelPageData(
      url: (map['url'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'Channel',
      avatarUrl: (map['avatarUrl'] as String?) ?? '',
      bannerUrl: (map['bannerUrl'] as String?) ?? '',
      subscriberCount: (map['subscriberCount'] as num?)?.toInt() ?? -1,
      description: (map['description'] as String?) ?? '',
      verified: (map['verified'] as bool?) ?? false,
      videos: rawVideos
          .whereType<Map<Object?, Object?>>()
          .map(MediaItem.fromNativeMap)
          .toList(growable: false),
    );
  }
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'title': title,
        'channel': channel,
        'durationSeconds': durationSeconds,
        'thumbnailUrl': thumbnailUrl,
        'contentType': contentType.name,
        'viewCount': viewCount,
        'publishedText': publishedText,
        'isLive': isLive,
        'accentSeed': accentSeed,
        'resumePositionSeconds': resumePositionSeconds,
      };

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?) ?? '';
    return MediaItem(
      id: id,
      url: (json['url'] as String?) ?? 'https://www.youtube.com/watch?v=$id',
      title: (json['title'] as String?) ?? 'Untitled',
      channel: (json['channel'] as String?) ?? 'Unknown',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      thumbnailUrl: (json['thumbnailUrl'] as String?) ?? '',
      contentType: ContentType.fromKey(json['contentType'] as String?),
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
      publishedText: (json['publishedText'] as String?) ?? '',
      isLive: (json['isLive'] as bool?) ?? false,
      accentSeed: (json['accentSeed'] as num?)?.toInt() ?? id.hashCode.abs(),
      resumePositionSeconds:
          (json['resumePositionSeconds'] as num?)?.toInt() ?? 0,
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'accentType': accentType.name,
        'pinned': pinned,
        'items': items.map((i) => i.toJson()).toList(growable: false),
      };

  factory MediaList.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return MediaList(
      id: (json['id'] as String?) ?? 'list_unknown',
      name: (json['name'] as String?) ?? 'Untitled List',
      accentType: ContentType.fromKey(json['accentType'] as String?),
      pinned: (json['pinned'] as bool?) ?? false,
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromJson)
          .toList(growable: false),
    );
  }
}

/// Timestamped moment pinned inside any lecture, podcast, or video.
/// Stores an optional [track] snapshot so live-searched YouTube bookmarks
/// always jump back cleanly even when not in the curated catalog.
@immutable
class AudioBookmark {
  const AudioBookmark({
    required this.id,
    required this.trackId,
    required this.position,
    required this.label,
    this.note = '',
    this.track,
  });

  final String id;
  final String trackId;
  final Duration position;
  final String label;
  final String note;
  final MediaItem? track;

  AudioBookmark copyWith({
    String? label,
    String? note,
  }) {
    return AudioBookmark(
      id: id,
      trackId: trackId,
      position: position,
      label: label ?? this.label,
      note: note ?? this.note,
      track: track,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'trackId': trackId,
        'positionMs': position.inMilliseconds,
        'label': label,
        if (note.isNotEmpty) 'note': note,
        if (track != null) 'track': track!.toJson(),
      };

  factory AudioBookmark.fromJson(Map<String, dynamic> json) {
    final rawTrack = json['track'];
    return AudioBookmark(
      id: (json['id'] as String?) ?? '',
      trackId: (json['trackId'] as String?) ?? '',
      position: Duration(
        milliseconds: (json['positionMs'] as num?)?.toInt() ?? 0,
      ),
      label: (json['label'] as String?) ?? 'Moment',
      note: (json['note'] as String?) ?? '',
      track: rawTrack is Map<String, dynamic>
          ? MediaItem.fromJson(rawTrack)
          : null,
    );
  }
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
    this.muxAudioUrl = '',
  });

  final String url;
  final DownloadFormat format;
  final String qualityLabel;
  final String extension;
  final int estimatedBytes;
  final int bitrateKbps;
  final String resolution;
  final String muxAudioUrl;

  bool get needsMux => muxAudioUrl.isNotEmpty;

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

/// Persisted watch / listening history item recorded when a track is played.
@immutable
class HistoryEntry {
  const HistoryEntry({
    required this.item,
    required this.playedAt,
    this.positionSeconds = 0,
  });

  final MediaItem item;
  final DateTime playedAt;
  final int positionSeconds;

  double get progress {
    if (item.durationSeconds <= 0 || positionSeconds <= 0) return 0;
    return (positionSeconds / item.durationSeconds).clamp(0.0, 1.0);
  }

  HistoryEntry copyWith({
    DateTime? playedAt,
    int? positionSeconds,
  }) {
    return HistoryEntry(
      item: item,
      playedAt: playedAt ?? this.playedAt,
      positionSeconds: positionSeconds ?? this.positionSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
        'item': item.toJson(),
        'playedAt': playedAt.toIso8601String(),
        'positionSeconds': positionSeconds,
      };

  static HistoryEntry? fromJson(Map<String, dynamic> json) {
    final rawItem = json['item'];
    if (rawItem is! Map<String, dynamic>) return null;
    return HistoryEntry(
      item: MediaItem.fromJson(rawItem),
      playedAt: DateTime.tryParse((json['playedAt'] as String?) ?? '') ??
          DateTime.now(),
      positionSeconds: (json['positionSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Direct playable & downloadable streams resolved for a YouTube video.
@immutable
class FallbackStream {
  const FallbackStream({required this.url, this.mimeType = ''});
  final String url;
  final String mimeType;
}

/// A YouTube chapter marker extracted from streamSegments or description timestamps.
@immutable
class MediaChapter {
  const MediaChapter({required this.title, required this.startSeconds});

  final String title;
  final int startSeconds;

  factory MediaChapter.fromNativeMap(Map<Object?, Object?> map) => MediaChapter(
        title: (map['title'] as String?) ?? 'Chapter',
        startSeconds: (map['startSeconds'] as num?)?.toInt() ?? 0,
      );
}

/// Selectable audio track group (e.g., Original English vs Dubbed Arabic).
@immutable
class AudioTrackOption {
  const AudioTrackOption({
    required this.id,
    required this.label,
    required this.language,
    required this.isOriginal,
    required this.trackType,
    required this.url,
    required this.mimeType,
    required this.bitrateKbps,
    required this.format,
    this.fallbackStreams = const [],
  });

  final String id;
  final String label;
  final String language;
  final bool isOriginal;
  final String trackType;
  final String url;
  final String mimeType;
  final int bitrateKbps;
  final String format;
  final List<FallbackStream> fallbackStreams;
}

/// Imported YouTube playlist returned by native `PlaylistInfo`.
@immutable
class ImportedPlaylist {
  const ImportedPlaylist({
    required this.name,
    required this.url,
    required this.uploaderName,
    required this.items,
  });

  final String name;
  final String url;
  final String uploaderName;
  final List<MediaItem> items;
}

@immutable
class ResolvedMediaStreams {
  const ResolvedMediaStreams({
    required this.videoId,
    required this.bestAudioUrl,
    required this.audioOptions,
    required this.videoOptions,
    this.bestAudioMimeType = '',
    this.bestAudioTrackKey = 'orig',
    this.fallbackStreams = const [],
    this.audioTracks = const [],
    this.chapters = const [],
    this.isNativeResolved = false,
  });

  final String videoId;
  final String bestAudioUrl;
  final String bestAudioMimeType;
  final String bestAudioTrackKey;
  final List<FallbackStream> fallbackStreams;
  final List<StreamOption> audioOptions;
  final List<AudioTrackOption> audioTracks;
  final List<StreamOption> videoOptions;
  final List<MediaChapter> chapters;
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
    this.progressPercent,
    this.phaseLabel,
    this.isMuxing = false,
  });

  final int downloadedBytes;
  final int totalBytes;
  final int speedBytesPerSec;
  final int? progressPercent;
  final String? phaseLabel;
  final bool isMuxing;

  double get progress {
    final pct = progressPercent;
    if (pct != null && pct >= 0) {
      return (pct / 100.0).clamp(0.0, 0.99);
    }
    return totalBytes > 0
        ? (downloadedBytes / totalBytes).clamp(0.0, 0.99)
        : 0.0;
  }
}

final class DownloadPaused extends DownloadStatus {
  const DownloadPaused({
    required this.downloadedBytes,
    required this.totalBytes,
    this.progressPercent,
  });

  final int downloadedBytes;
  final int totalBytes;
  final int? progressPercent;

  double get progress {
    final pct = progressPercent;
    if (pct != null && pct >= 0) {
      return (pct / 100.0).clamp(0.0, 0.99);
    }
    return totalBytes > 0
        ? (downloadedBytes / totalBytes).clamp(0.0, 0.99)
        : 0.0;
  }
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
  const DownloadFailed(
    this.message, {
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.progressPercent,
  });

  final String message;
  final int downloadedBytes;
  final int totalBytes;
  final int? progressPercent;

  double get progress {
    final pct = progressPercent;
    if (pct != null && pct >= 0) {
      return (pct / 100.0).clamp(0.0, 0.99);
    }
    return totalBytes > 0
        ? (downloadedBytes / totalBytes).clamp(0.0, 0.99)
        : 0.0;
  }
}

/// Represents a downloaded, paused, failed, queued, or actively downloading item in the Vault.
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
    this.folderName,
    this.resolution = '',
    this.bitrateKbps = 0,
    this.muxAudioUrl = '',
  });

  final String id;
  final MediaItem item;
  final DownloadFormat format;
  final ContentType contentType;
  final String qualityLabel;
  final String streamUrl;
  final String fileName;
  final DownloadStatus status;
  final String? folderName;
  final String resolution;
  final int bitrateKbps;
  final String muxAudioUrl;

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
      folderName: folderName,
      resolution: resolution,
      bitrateKbps: bitrateKbps,
      muxAudioUrl: muxAudioUrl,
    );
  }

  /// Serializes ALL download states so unfinished downloads survive app quit/restart!
  Map<String, dynamic> toJson() {
    final base = <String, dynamic>{
      'id': id,
      'item': item.toJson(),
      'format': format.name,
      'contentType': contentType.name,
      'qualityLabel': qualityLabel,
      'streamUrl': streamUrl,
      'fileName': fileName,
      if (folderName != null) 'folderName': folderName,
      if (resolution.isNotEmpty) 'resolution': resolution,
      if (bitrateKbps > 0) 'bitrateKbps': bitrateKbps,
      if (muxAudioUrl.isNotEmpty) 'muxAudioUrl': muxAudioUrl,
    };

    switch (status) {
      case DownloadCompleted(:final localPath, :final totalBytes, :final completedAt):
        base['status'] = 'completed';
        base['localPath'] = localPath;
        base['totalBytes'] = totalBytes;
        base['completedAt'] = completedAt.toIso8601String();
      case DownloadPaused(:final downloadedBytes, :final totalBytes, :final progressPercent):
        base['status'] = 'paused';
        base['downloadedBytes'] = downloadedBytes;
        base['totalBytes'] = totalBytes;
        if (progressPercent != null) base['progressPercent'] = progressPercent;
      case DownloadActive(:final downloadedBytes, :final totalBytes, :final progressPercent):
        // Persist in-flight jobs as paused so relaunching resumes honestly without phantom spinners.
        base['status'] = 'paused';
        base['downloadedBytes'] = downloadedBytes;
        base['totalBytes'] = totalBytes;
        if (progressPercent != null) base['progressPercent'] = progressPercent;
      case DownloadQueued():
        base['status'] = 'paused';
        base['downloadedBytes'] = 0;
        base['totalBytes'] = 0;
      case DownloadFailed(:final message, :final downloadedBytes, :final totalBytes, :final progressPercent):
        base['status'] = 'failed';
        base['error'] = message;
        base['downloadedBytes'] = downloadedBytes;
        base['totalBytes'] = totalBytes;
        if (progressPercent != null) base['progressPercent'] = progressPercent;
    }
    return base;
  }

  static DownloadTask? fromJson(Map<String, dynamic> json) {
    final rawItem = json['item'];
    if (rawItem is! Map<String, dynamic>) return null;
    final statusName = (json['status'] as String?) ?? 'completed';
    final DownloadStatus status = switch (statusName) {
      'completed' => DownloadCompleted(
          localPath: (json['localPath'] as String?) ?? '',
          totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
          completedAt: DateTime.tryParse(
                (json['completedAt'] as String?) ?? '',
              ) ??
              DateTime.now(),
        ),
      'failed' => DownloadFailed(
          (json['error'] as String?) ?? 'Download failed',
          downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
          totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
          progressPercent: (json['progressPercent'] as num?)?.toInt(),
        ),
      _ => DownloadPaused(
          downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
          totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
          progressPercent: (json['progressPercent'] as num?)?.toInt(),
        ),
    };
    return DownloadTask(
      id: (json['id'] as String?) ?? '',
      item: MediaItem.fromJson(rawItem),
      format: DownloadFormat.fromKey(json['format'] as String?),
      contentType: ContentType.fromKey(json['contentType'] as String?),
      qualityLabel: (json['qualityLabel'] as String?) ?? '',
      streamUrl: (json['streamUrl'] as String?) ?? '',
      fileName: (json['fileName'] as String?) ?? '',
      folderName: json['folderName'] as String?,
      resolution: (json['resolution'] as String?) ?? '',
      bitrateKbps: (json['bitrateKbps'] as num?)?.toInt() ?? 0,
      muxAudioUrl: (json['muxAudioUrl'] as String?) ?? '',
      status: status,
    );
  }

  Map<String, dynamic>? toCompletedJson() {
    if (status is DownloadCompleted) return toJson();
    return null;
  }

  static DownloadTask? fromCompletedJson(Map<String, dynamic> json) {
    final normalized = Map<String, dynamic>.from(json)
      ..putIfAbsent('status', () => 'completed');
    return fromJson(normalized);
  }
}

/// Persisted playback session restored silently (paused) on cold start.
@immutable
class PlaybackSession {
  const PlaybackSession({
    required this.queue,
    required this.queueIndex,
    required this.positionSeconds,
    this.chapters = const [],
    this.savedAt,
  });

  final List<MediaItem> queue;
  final int queueIndex;
  final int positionSeconds;
  final List<MediaChapter> chapters;
  final DateTime? savedAt;

  MediaItem? get currentItem =>
      (queueIndex >= 0 && queueIndex < queue.length) ? queue[queueIndex] : null;

  Map<String, dynamic> toJson() => {
        'queue': queue.take(80).map((i) => i.toJson()).toList(growable: false),
        'queueIndex': queueIndex,
        'positionSeconds': positionSeconds,
        if (chapters.isNotEmpty)
          'chapters': chapters
              .map((c) => {
                    'title': c.title,
                    'startSeconds': c.startSeconds,
                  })
              .toList(growable: false),
        'savedAt': (savedAt ?? DateTime.now()).toIso8601String(),
      };

  static PlaybackSession? fromJson(Map<String, dynamic> json) {
    try {
      final rawQueue = json['queue'];
      if (rawQueue is! List<dynamic> || rawQueue.isEmpty) return null;
      final queue = rawQueue
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromJson)
          .where((i) => i.id.isNotEmpty)
          .toList(growable: false);
      if (queue.isEmpty) return null;
      final idx = ((json['queueIndex'] as num?)?.toInt() ?? 0)
          .clamp(0, queue.length - 1);
      final posSec = ((json['positionSeconds'] as num?)?.toInt() ?? 0)
          .clamp(0, 60 * 60 * 48);
      final rawChapters = json['chapters'];
      final chapters = rawChapters is List<dynamic>
          ? rawChapters
              .whereType<Map<Object?, Object?>>()
              .map(MediaChapter.fromNativeMap)
              .toList(growable: false)
          : const <MediaChapter>[];
      return PlaybackSession(
        queue: queue,
        queueIndex: idx,
        positionSeconds: posSec,
        chapters: chapters,
        savedAt: DateTime.tryParse((json['savedAt'] as String?) ?? ''),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Returned by native [OndaVideoActivity] when handing playback back to Flutter.
@immutable
class VideoPlayerResult {
  const VideoPlayerResult({
    required this.positionMs,
    required this.switchToAudio,
    this.audioTrackKey,
    this.speed = 1.0,
    this.completed = false,
    this.error,
  });

  final int positionMs;
  final bool switchToAudio;
  final String? audioTrackKey;
  final double speed;
  final bool completed;
  final String? error;

  factory VideoPlayerResult.fromNativeMap(Map<Object?, Object?> map) {
    final rawError = map['error'] as String?;
    return VideoPlayerResult(
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      switchToAudio: (map['switchToAudio'] as bool?) ?? false,
      audioTrackKey: map['audioTrackKey'] as String?,
      speed: ((map['speed'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 2.5),
      completed: (map['completed'] as bool?) ?? false,
      error: (rawError != null && rawError.trim().isNotEmpty)
          ? rawError.trim()
          : null,
    );
  }
}

enum PlaybackStatus { idle, buffering, playing, paused, completed, error }

/// Live audio player state with Up Next queue, EQ preset, preamp boost,
/// chapters, multi-language audio tracks, A-B loop, and sleep timer.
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
    this.preampDb = 0,
    this.isOfflineSource = false,
    this.isNativeEngine = false,
    this.queue = const [],
    this.queueIndex = -1,
    this.sleepTimerRemaining,
    this.sleepAtEndOfTrack = false,
    this.abLoopStart,
    this.abLoopEnd,
    this.audioTracks = const [],
    this.activeAudioTrackKey = 'orig',
    this.chapters = const [],
    this.errorMessage,
  });

  final MediaItem? currentItem;
  final PlaybackStatus status;
  final Duration position;
  final Duration buffered;
  final Duration duration;
  final double speed;
  final EqPreset eqPreset;
  final int preampDb;
  final bool isOfflineSource;
  final bool isNativeEngine;
  final List<MediaItem> queue;
  final int queueIndex;
  final Duration? sleepTimerRemaining;
  final bool sleepAtEndOfTrack;
  final Duration? abLoopStart;
  final Duration? abLoopEnd;
  final List<AudioTrackOption> audioTracks;
  final String activeAudioTrackKey;
  final List<MediaChapter> chapters;
  final String? errorMessage;

  bool get hasTrack => currentItem != null;
  bool get isPlaying => status == PlaybackStatus.playing;
  bool get isBuffering => status == PlaybackStatus.buffering;
  bool get hasNext => queueIndex >= 0 && queueIndex < queue.length - 1;
  bool get hasPrevious => queueIndex > 0;
  bool get isAbLoopActive => abLoopStart != null && abLoopEnd != null;

  int get currentChapterIndex {
    if (chapters.isEmpty) return -1;
    final sec = position.inSeconds;
    var idx = -1;
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].startSeconds <= sec) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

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
    int? preampDb,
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
    List<AudioTrackOption>? audioTracks,
    String? activeAudioTrackKey,
    List<MediaChapter>? chapters,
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
      preampDb: preampDb ?? this.preampDb,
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
      audioTracks: audioTracks ?? this.audioTracks,
      activeAudioTrackKey: activeAudioTrackKey ?? this.activeAudioTrackKey,
      chapters: chapters ?? this.chapters,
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
