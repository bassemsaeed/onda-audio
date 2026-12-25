import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/media_models.dart';
import '../domain/subtitle_models.dart';

/// Typed exception surfaced when native Kotlin extraction fails.
class NativeExtractorException implements Exception {
  const NativeExtractorException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Typed platform channel bridge communicating directly with the Kotlin
/// native engines in `MainActivity.kt`:
/// - `YoutubeExtractorEngine` (NewPipeExtractor v0.27.2 + TTL cache + Opus-first)
/// - `NativeAudioEngine` (AndroidX Media3 1.11.2 + SimpleCache)
/// - `NativeDownloadEngine` (OkHttp shared pool + Kotlin Coroutines)
/// - `SubtitleEngine` (NewPipe captions + ML Kit 17.0.3 + optional Keystore AI)
class NativeChannelBridge {
  NativeChannelBridge();

  static const _youtubeChannel = MethodChannel('com.onda.app/youtube');
  static const _playerChannel = MethodChannel('com.onda.app/player');
  static const _playerEventsChannel = EventChannel('com.onda.app/player_events');
  static const _downloadChannel = MethodChannel('com.onda.app/downloader');
  static const _downloadEventsChannel =
      EventChannel('com.onda.app/download_events');
  static const _storageChannel = MethodChannel('com.onda.app/storage');
  static const _subtitlesChannel = MethodChannel('com.onda.app/subtitles');
  static const _subtitleModelEventsChannel =
      EventChannel('com.onda.app/subtitle_model_events');
  static const _intentsChannel = MethodChannel('com.onda.app/intents');
  static const _intentEventsChannel = EventChannel('com.onda.app/intent_events');
  static const _videoChannel = MethodChannel('com.onda.app/video');
  static const _inlineVideoChannel =
      MethodChannel('com.onda.app/inline_video_ctrl');
  static const _inlineVideoEventsChannel =
      EventChannel('com.onda.app/inline_video_events');

  Future<NativeEngineInfo> getEngineInfo() async {
    try {
      final result =
          await _youtubeChannel.invokeMapMethod<String, dynamic>('engineInfo');
      if (result == null) return NativeEngineInfo.fallback;
      return NativeEngineInfo(
        extractor: (result['extractor'] as String?) ?? 'NewPipeExtractor',
        player: (result['player'] as String?) ?? 'AndroidX Media3',
        downloader: (result['downloader'] as String?) ?? 'OkHttp Coroutines',
        isAndroidNative: true,
      );
    } on MissingPluginException {
      return NativeEngineInfo.fallback;
    } on PlatformException {
      return NativeEngineInfo.fallback;
    }
  }

  Future<List<MediaItem>> fetchDiscovery({ContentType? contentType}) async {
    try {
      final raw = await _youtubeChannel.invokeListMethod<dynamic>(
        'discovery',
        <String, dynamic>{'contentType': contentType?.name},
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(MediaItem.fromNativeMap)
          .toList(growable: false);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Live YouTube engine is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'Could not load YouTube feed.',
      );
    }
  }

  Future<List<MediaItem>> searchYoutube({
    required String query,
    ContentType? contentType,
  }) async {
    try {
      final raw = await _youtubeChannel.invokeListMethod<dynamic>(
        'search',
        <String, dynamic>{
          'query': query,
          'contentType': contentType?.name,
        },
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(MediaItem.fromNativeMap)
          .toList(growable: false);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Live YouTube search is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'YouTube search failed.',
      );
    }
  }

  Future<List<ChannelItem>> searchChannels(String query) async {
    try {
      final raw = await _youtubeChannel.invokeListMethod<dynamic>(
        'searchChannels',
        <String, dynamic>{'query': query},
      );
      if (raw == null) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(ChannelItem.fromNativeMap)
          .toList(growable: false);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Live YouTube channel search is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'Channel search failed.',
      );
    }
  }

  Future<ChannelPageData> fetchChannelVideos(String channelUrl) async {
    try {
      final raw = await _youtubeChannel.invokeMapMethod<Object?, Object?>(
        'channelVideos',
        <String, dynamic>{'channelUrl': channelUrl},
      );
      if (raw == null) {
        throw const NativeExtractorException('Channel data unavailable.');
      }
      return ChannelPageData.fromNativeMap(raw);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Channel browsing is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'Could not load channel videos.',
      );
    }
  }

  Future<MediaItem> fetchVideoItem(String videoUrlOrId) async {
    try {
      final raw = await _youtubeChannel.invokeMapMethod<Object?, Object?>(
        'fetchVideoItem',
        <String, dynamic>{'videoId': videoUrlOrId},
      );
      if (raw == null) {
        throw const NativeExtractorException('Could not load YouTube video.');
      }
      return MediaItem.fromNativeMap(raw);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Direct link loading is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'Could not load YouTube video.',
      );
    }
  }

  Future<ImportedPlaylist> importPlaylist(String urlOrId) async {
    try {
      final raw = await _youtubeChannel.invokeMapMethod<Object?, Object?>(
        'importPlaylist',
        <String, dynamic>{'url': urlOrId},
      );
      if (raw == null) {
        throw const NativeExtractorException('Playlist data unavailable.');
      }
      final items = (raw['items'] as List<dynamic>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(MediaItem.fromNativeMap)
          .toList(growable: false);
      return ImportedPlaylist(
        name: (raw['name'] as String?) ?? 'Imported Playlist',
        url: (raw['url'] as String?) ?? urlOrId,
        uploaderName: (raw['uploaderName'] as String?) ?? '',
        items: items,
      );
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Playlist import is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'Could not import YouTube playlist.',
      );
    }
  }

  Future<ResolvedMediaStreams> resolveStreams(String videoId) async {
    try {
      final raw = await _youtubeChannel.invokeMapMethod<Object?, Object?>(
        'resolveStreams',
        <String, dynamic>{'videoId': videoId},
      );
      if (raw == null) {
        throw const NativeExtractorException('Empty stream response.');
      }

      final audioList = (raw['audioStreams'] as List<dynamic>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => StreamOption(
              url: (m['url'] as String?) ?? '',
              format: DownloadFormat.audio,
              qualityLabel: (m['qualityLabel'] as String?) ?? '128 kbps M4A',
              extension: (m['format'] as String?) ?? 'm4a',
              estimatedBytes: (m['estimatedBytes'] as num?)?.toInt() ?? 0,
              bitrateKbps: (m['bitrateKbps'] as num?)?.toInt() ?? 128,
            ),
          )
          .where((o) => o.url.isNotEmpty)
          .toList(growable: false);

      final audioTracks = (raw['audioTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((m) {
            final trackFallbacks =
                (m['fallbackStreams'] as List<dynamic>? ?? const [])
                    .whereType<Map<Object?, Object?>>()
                    .map(
                      (f) => FallbackStream(
                        url: (f['url'] as String?) ?? '',
                        mimeType: (f['mimeType'] as String?) ?? '',
                      ),
                    )
                    .where((f) => f.url.isNotEmpty)
                    .toList(growable: false);
            return AudioTrackOption(
              id: (m['id'] as String?) ?? 'orig',
              label: (m['label'] as String?) ?? 'Original',
              language: (m['language'] as String?) ?? '',
              isOriginal: (m['isOriginal'] as bool?) ?? false,
              trackType: (m['trackType'] as String?) ?? 'default',
              url: (m['url'] as String?) ?? '',
              mimeType: (m['mimeType'] as String?) ?? 'audio/mp4',
              bitrateKbps: (m['bitrateKbps'] as num?)?.toInt() ?? 128,
              format: (m['format'] as String?) ?? 'm4a',
              fallbackStreams: trackFallbacks,
            );
          })
          .where((t) => t.url.isNotEmpty)
          .toList(growable: false);

      final videoList = (raw['videoStreams'] as List<dynamic>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => StreamOption(
              url: (m['url'] as String?) ?? '',
              format: DownloadFormat.video,
              qualityLabel: (m['qualityLabel'] as String?) ?? '720p MP4',
              extension: (m['format'] as String?) ?? 'mp4',
              estimatedBytes: (m['estimatedBytes'] as num?)?.toInt() ?? 0,
              resolution: (m['resolution'] as String?) ?? '720p',
              muxAudioUrl: (m['muxAudioUrl'] as String?) ?? '',
            ),
          )
          .where((o) => o.url.isNotEmpty)
          .toList(growable: false);

      final chapters = (raw['chapters'] as List<dynamic>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(MediaChapter.fromNativeMap)
          .toList(growable: false);

      final bestAudio = (raw['bestAudioUrl'] as String?) ?? '';
      final bestMime = (raw['bestAudioMimeType'] as String?) ?? '';
      final bestTrackKey = (raw['bestAudioTrackKey'] as String?) ?? 'orig';
      final fallbacks = (raw['fallbackStreams'] as List<dynamic>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map(
            (m) => FallbackStream(
              url: (m['url'] as String?) ?? '',
              mimeType: (m['mimeType'] as String?) ?? '',
            ),
          )
          .where((f) => f.url.isNotEmpty)
          .toList(growable: false);

      if (bestAudio.isEmpty && audioList.isEmpty && videoList.isEmpty) {
        throw const NativeExtractorException(
          'No playable audio stream returned for this video.',
        );
      }

      return ResolvedMediaStreams(
        videoId: videoId,
        bestAudioUrl: bestAudio,
        bestAudioMimeType: bestMime,
        bestAudioTrackKey: bestTrackKey,
        fallbackStreams: fallbacks,
        audioOptions: audioList,
        audioTracks: audioTracks,
        videoOptions: videoList,
        chapters: chapters,
        isNativeResolved: true,
      );
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Native audio engine is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(
        e.message ?? 'Could not extract audio stream.',
      );
    }
  }

  Future<bool> playAudio({
    required String trackId,
    required String streamUrl,
    required bool isLocal,
    String title = 'Onda Audio',
    String artist = '',
    String? artworkUrl,
    int startPositionMs = 0,
    String? mimeType,
    String? audioTrackKey,
    List<FallbackStream> fallbackStreams = const [],
  }) async {
    try {
      final ok = await _playerChannel.invokeMethod<bool>(
        'play',
        <String, dynamic>{
          'trackId': trackId,
          'streamUrl': streamUrl,
          'title': title,
          'artist': artist,
          'artworkUrl': artworkUrl,
          'isLocal': isLocal,
          'startPositionMs': startPositionMs,
          'mimeType': mimeType,
          if (audioTrackKey != null && audioTrackKey.isNotEmpty)
            'audioTrackKey': audioTrackKey,
          'fallbackStreams': fallbackStreams
              .map((f) => <String, String>{'url': f.url, 'mimeType': f.mimeType})
              .toList(growable: false),
        },
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> pauseAudio() => _invokePlayerSimple('pause');
  Future<bool> resumeAudio() => _invokePlayerSimple('resume');
  Future<bool> stopAudio() => _invokePlayerSimple('stop');

  Future<bool> seekAudio(int positionMs) async {
    try {
      return await _playerChannel.invokeMethod<bool>(
            'seekTo',
            <String, dynamic>{'positionMs': positionMs},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> setAudioSpeed(double speed) async {
    try {
      return await _playerChannel.invokeMethod<bool>(
            'setSpeed',
            <String, dynamic>{'speed': speed},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> setEqPreset(EqPreset preset) async {
    try {
      return await _playerChannel.invokeMethod<bool>(
            'setEqPreset',
            <String, dynamic>{'preset': preset.nativeKey},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> setPreampDb(int db) async {
    try {
      return await _playerChannel.invokeMethod<bool>(
            'setPreampDb',
            <String, dynamic>{'preampDb': db.clamp(0, 9)},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Stream<Map<Object?, Object?>> playerEvents() {
    try {
      return _playerEventsChannel
          .receiveBroadcastStream()
          .where((event) => event is Map<Object?, Object?>)
          .cast<Map<Object?, Object?>>();
    } on MissingPluginException {
      return const Stream.empty();
    }
  }

  Future<String?> getPendingSharedUrl() async {
    try {
      return await _intentsChannel.invokeMethod<String>('getPendingUrl');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Stream<String> incomingSharedUrls() {
    try {
      return _intentEventsChannel
          .receiveBroadcastStream()
          .where((event) => event is String && event.isNotEmpty)
          .cast<String>();
    } on MissingPluginException {
      return const Stream.empty();
    }
  }

  Future<String?> startDownload({
    required String downloadId,
    required String streamUrl,
    required String fileName,
    required ContentType category,
    String? folderName,
    String? videoId,
    DownloadFormat? format,
    String? resolution,
    int bitrateKbps = 0,
    String? muxAudioUrl,
  }) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'start',
        <String, dynamic>{
          'downloadId': downloadId,
          'streamUrl': streamUrl,
          'fileName': fileName,
          'category': category.name,
          if (folderName != null && folderName.trim().isNotEmpty)
            'folderName': folderName.trim(),
          if (videoId != null && videoId.isNotEmpty) 'videoId': videoId,
          if (format != null) 'format': format.name,
          if (resolution != null && resolution.isNotEmpty)
            'resolution': resolution,
          if (bitrateKbps > 0) 'bitrateKbps': bitrateKbps,
          if (muxAudioUrl != null && muxAudioUrl.isNotEmpty)
            'muxAudioUrl': muxAudioUrl,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> writePlaylistManifest({
    required String folderName,
    required List<Map<String, String>> entries,
  }) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'writePlaylistManifest',
        <String, dynamic>{
          'folderName': folderName,
          'entries': entries,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> saveSubtitleFile({
    required String baseFileName,
    required String content,
    required String extension,
    String category = 'subtitles',
    String? folderName,
    String? siblingMediaPath,
  }) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'saveSubtitleFile',
        <String, dynamic>{
          'baseFileName': baseFileName,
          'content': content,
          'extension': extension,
          'category': category,
          if (folderName != null && folderName.trim().isNotEmpty)
            'folderName': folderName.trim(),
          if (siblingMediaPath != null && siblingMediaPath.trim().isNotEmpty)
            'siblingMediaPath': siblingMediaPath.trim(),
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> pauseDownload(String downloadId) async {
    try {
      return await _downloadChannel.invokeMethod<bool>(
            'pause',
            <String, dynamic>{'downloadId': downloadId},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> deleteDownload(String downloadId, String? localPath) async {
    try {
      return await _downloadChannel.invokeMethod<bool>(
            'delete',
            <String, dynamic>{
              'downloadId': downloadId,
              'localPath': localPath,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Stream<Map<Object?, Object?>> downloadEvents() {
    try {
      return _downloadEventsChannel
          .receiveBroadcastStream()
          .where((event) => event is Map<Object?, Object?>)
          .cast<Map<Object?, Object?>>();
    } on MissingPluginException {
      return const Stream.empty();
    }
  }

  Future<String?> configureStorage({
    String? rootPath,
    required bool useSubfolders,
  }) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'configureStorage',
        <String, dynamic>{
          'rootPath': rootPath,
          'useSubfolders': useSubfolders,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<Map<String, dynamic>?> getStorageInfo() async {
    try {
      return await _downloadChannel
          .invokeMapMethod<String, dynamic>('storageInfo');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<Map<String, String>> getPresetPaths() async {
    try {
      final raw = await _downloadChannel
          .invokeMapMethod<String, String>('presetPaths');
      return raw ?? const {};
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }
  }

  Future<int> clearTempCache() async {
    try {
      return await _downloadChannel.invokeMethod<int>('clearCache') ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Future<String?> pickDownloadFolder() async {
    try {
      return await _storageChannel.invokeMethod<String>('pickFolder');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> exportBackupJson({
    required String fileName,
    required String content,
  }) async {
    try {
      return await _storageChannel.invokeMethod<String>(
        'exportBackup',
        <String, dynamic>{
          'fileName': fileName,
          'content': content,
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      throw NativeExtractorException(e.message ?? 'Export failed.');
    }
  }

  Future<String?> importBackupJson() async {
    try {
      return await _storageChannel.invokeMethod<String>('importBackup');
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      throw NativeExtractorException(e.message ?? 'Import failed.');
    }
  }

  Future<bool> configureDataSaver({
    required bool dataSaverEnabled,
    required int streamCacheMb,
    required bool mlKitWifiOnly,
  }) async {
    try {
      return await _downloadChannel.invokeMethod<bool>(
            'configureDataSaver',
            <String, dynamic>{
              'dataSaverEnabled': dataSaverEnabled,
              'streamCacheMb': streamCacheMb,
              'mlKitWifiOnly': mlKitWifiOnly,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<int> clearStreamCache() async {
    try {
      return await _downloadChannel.invokeMethod<int>('clearStreamCache') ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Future<TranscriptPayload> fetchTranscript({
    required String videoId,
    required String targetLang,
    String? sourceLang,
    bool forceRefresh = false,
  }) async {
    try {
      final raw = await _subtitlesChannel.invokeMapMethod<String, dynamic>(
        'fetchTranscript',
        <String, dynamic>{
          'videoId': videoId,
          'targetLang': targetLang,
          'sourceLang': sourceLang,
          'forceRefresh': forceRefresh,
        },
      );
      if (raw == null) return TranscriptPayload.empty;
      return _parseTranscriptPayload(raw, targetLang);
    } on MissingPluginException {
      return const TranscriptPayload(
        videoId: '',
        sourceLang: '',
        targetLang: 'ar',
        engineUsed: 'none',
        availableLangs: [],
        cues: [],
        message: 'Subtitles run on Android native engine.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(e.message ?? 'Could not load subtitles.');
    }
  }

  Future<TranscriptPayload> polishTranscript({
    required String videoId,
    required String targetLang,
  }) async {
    try {
      final raw = await _subtitlesChannel.invokeMapMethod<String, dynamic>(
        'polishTranscript',
        <String, dynamic>{
          'videoId': videoId,
          'targetLang': targetLang,
        },
      );
      if (raw == null) return TranscriptPayload.empty;
      return _parseTranscriptPayload(raw, targetLang);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'AI polish is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(e.message ?? 'AI polish failed.');
    }
  }

  TranscriptPayload _parseTranscriptPayload(
    Map<String, dynamic> raw,
    String fallbackTarget,
  ) {
    final langs = (raw['availableLangs'] as List<dynamic>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(
          (m) => SubtitleTrackInfo(
            code: (m['code'] as String?) ?? '',
            name: (m['name'] as String?) ?? '',
            autoGenerated: (m['autoGenerated'] as bool?) ?? false,
          ),
        )
        .toList(growable: false);

    final cues = (raw['cues'] as List<dynamic>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(
          (m) => SubtitleCue(
            startMs: (m['startMs'] as num?)?.toInt() ?? 0,
            endMs: (m['endMs'] as num?)?.toInt() ?? 0,
            text: (m['text'] as String?) ?? '',
            translatedText: (m['translatedText'] as String?)?.trim().isNotEmpty == true
                ? (m['translatedText'] as String).trim()
                : null,
          ),
        )
        .where((c) => c.text.isNotEmpty)
        .toList(growable: false);

    return TranscriptPayload(
      videoId: (raw['videoId'] as String?) ?? '',
      sourceLang: (raw['sourceLang'] as String?) ?? '',
      targetLang: (raw['targetLang'] as String?) ?? fallbackTarget,
      engineUsed: (raw['engineUsed'] as String?) ?? 'none',
      availableLangs: langs,
      cues: cues,
      message: raw['message'] as String?,
    );
  }

  Future<List<String>> listMlKitModels() async {
    try {
      final raw = await _subtitlesChannel.invokeListMethod<String>('listModels');
      return raw ?? const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<bool> downloadMlKitModel(String langCode) async {
    try {
      return await _subtitlesChannel.invokeMethod<bool>(
            'downloadModel',
            <String, dynamic>{'langCode': langCode},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      throw NativeExtractorException(e.message ?? 'Model download failed.');
    }
  }

  Future<bool> deleteMlKitModel(String langCode) async {
    try {
      return await _subtitlesChannel.invokeMethod<bool>(
            'deleteModel',
            <String, dynamic>{'langCode': langCode},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> cancelMlKitModel(String langCode) async {
    try {
      return await _subtitlesChannel.invokeMethod<bool>(
            'cancelModel',
            <String, dynamic>{'langCode': langCode},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Stream<Map<Object?, Object?>> mlKitModelProgressEvents() {
    try {
      return _subtitleModelEventsChannel
          .receiveBroadcastStream()
          .where((event) => event is Map<Object?, Object?>)
          .cast<Map<Object?, Object?>>();
    } on MissingPluginException {
      return const Stream.empty();
    }
  }

  Future<bool> saveAiKey(String apiKey) async {
    try {
      return await _subtitlesChannel.invokeMethod<bool>(
            'saveAiKey',
            <String, dynamic>{'apiKey': apiKey},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> hasAiKey() async {
    try {
      return await _subtitlesChannel.invokeMethod<bool>('hasAiKey') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> clearAiKey() async {
    try {
      return await _subtitlesChannel.invokeMethod<bool>('clearAiKey') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<Map<String, dynamic>?> probePartialBytes({
    required String fileName,
    required ContentType category,
    String? folderName,
  }) async {
    try {
      return await _downloadChannel.invokeMapMethod<String, dynamic>(
        'probePartialBytes',
        <String, dynamic>{
          'fileName': fileName,
          'category': category.name,
          if (folderName != null && folderName.trim().isNotEmpty)
            'folderName': folderName.trim(),
        },
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> isWifiConnected() async {
    try {
      return await _downloadChannel.invokeMethod<bool>('isWifiConnected') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> writeAutoBackup(String jsonContent) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'writeAutoBackup',
        <String, dynamic>{'content': jsonContent},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> readAutoBackup() async {
    try {
      return await _downloadChannel.invokeMethod<String>('readAutoBackup');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> findCompanionSubtitle(String mediaPath) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'findCompanionSubtitle',
        <String, dynamic>{'mediaPath': mediaPath},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<VideoPlayerResult?> openVideoPlayer({
    required String videoId,
    required String title,
    required String channel,
    required bool isLocal,
    String? localPath,
    String? companionSrt,
    required int positionMs,
    required double speed,
    required int preampDb,
    required String audioTrackKey,
    required int wifiMaxHeight,
    required int cellularMaxHeight,
    required String preferCodec,
    required int skipSeconds,
    required String subtitleLang,
    required double subtitleFontSize,
    required double subtitleBgOpacity,
    required String sponsorBlockJson,
  }) async {
    try {
      final raw = await _videoChannel.invokeMapMethod<Object?, Object?>(
        'openVideo',
        <String, dynamic>{
          'videoId': videoId,
          'title': title,
          'channel': channel,
          'isLocal': isLocal,
          'localPath': localPath,
          'companionSrt': companionSrt,
          'positionMs': positionMs,
          'speed': speed,
          'preampDb': preampDb,
          'audioTrackKey': audioTrackKey,
          'wifiMaxHeight': wifiMaxHeight,
          'cellularMaxHeight': cellularMaxHeight,
          'preferCodec': preferCodec,
          'skipSeconds': skipSeconds,
          'subtitleLang': subtitleLang,
          'subtitleFontSize': subtitleFontSize,
          'subtitleBgOpacity': subtitleBgOpacity,
          'sponsorBlockJson': sponsorBlockJson,
        },
      );
      if (raw == null) return null;
      return VideoPlayerResult.fromNativeMap(raw);
    } on MissingPluginException {
      throw const NativeExtractorException(
        'Native video player is available on Android.',
      );
    } on PlatformException catch (e) {
      throw NativeExtractorException(e.message ?? 'Could not open video.');
    }
  }

  Future<bool> startInlineVideo({
    required String videoId,
    required bool isLocal,
    String? localPath,
    required int positionMs,
    required double speed,
    required int preampDb,
    required String audioTrackKey,
    required int wifiMaxHeight,
    required int cellularMaxHeight,
    required String preferCodec,
    required String sponsorBlockJson,
  }) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(
            'start',
            <String, dynamic>{
              'videoId': videoId,
              'isLocal': isLocal,
              'localPath': localPath,
              'positionMs': positionMs,
              'speed': speed,
              'preampDb': preampDb,
              'audioTrackKey': audioTrackKey,
              'wifiMaxHeight': wifiMaxHeight,
              'cellularMaxHeight': cellularMaxHeight,
              'preferCodec': preferCodec,
              'sponsorBlockJson': sponsorBlockJson,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> pauseInlineVideo() => _invokeInlineSimple('pause');
  Future<bool> resumeInlineVideo() => _invokeInlineSimple('resume');

  Future<bool> seekInlineVideo(int positionMs) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(
            'seekTo',
            <String, dynamic>{'positionMs': positionMs},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> setInlineVideoSpeed(double speed) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(
            'setSpeed',
            <String, dynamic>{'speed': speed},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> setInlineVideoPreampDb(int db) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(
            'setPreampDb',
            <String, dynamic>{'preampDb': db.clamp(0, 9)},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> selectInlineVideoQuality({
    required int height,
    String? codec,
  }) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(
            'selectQuality',
            <String, dynamic>{
              'height': height,
              if (codec != null && codec.isNotEmpty) 'codec': codec,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> skipInlineSponsor({
    required String id,
    required int endMs,
  }) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(
            'skipSponsor',
            <String, dynamic>{'id': id, 'endMs': endMs},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<int> stopInlineVideo() async {
    try {
      return await _inlineVideoChannel.invokeMethod<int>('stop') ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Future<int> getInlineVideoPositionMs() async {
    try {
      return await _inlineVideoChannel.invokeMethod<int>('positionMs') ?? 0;
    } on MissingPluginException {
      return 0;
    } on PlatformException {
      return 0;
    }
  }

  Stream<Map<Object?, Object?>> inlineVideoEvents() {
    try {
      return _inlineVideoEventsChannel
          .receiveBroadcastStream()
          .where((event) => event is Map<Object?, Object?>)
          .cast<Map<Object?, Object?>>();
    } on MissingPluginException {
      return const Stream.empty();
    }
  }

  Future<bool> _invokeInlineSimple(String method) async {
    try {
      return await _inlineVideoChannel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> _invokePlayerSimple(String method) async {
    try {
      return await _playerChannel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
