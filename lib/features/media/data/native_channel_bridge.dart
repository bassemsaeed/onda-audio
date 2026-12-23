import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/media_models.dart';

/// Typed exception surfaced when native Kotlin extraction fails.
class NativeExtractorException implements Exception {
  const NativeExtractorException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Typed platform channel bridge communicating directly with the Kotlin
/// native engines in `MainActivity.kt`:
/// - `YoutubeExtractorEngine` (NewPipeExtractor v0.27.2 + Rhino JS)
/// - `NativeAudioEngine` (AndroidX Media3 1.11.2 MediaSessionService)
/// - `NativeDownloadEngine` (OkHttp + Kotlin Coroutines)
class NativeChannelBridge {
  NativeChannelBridge();

  static const _youtubeChannel = MethodChannel('com.onda.app/youtube');
  static const _playerChannel = MethodChannel('com.onda.app/player');
  static const _playerEventsChannel = EventChannel('com.onda.app/player_events');
  static const _downloadChannel = MethodChannel('com.onda.app/downloader');
  static const _downloadEventsChannel =
      EventChannel('com.onda.app/download_events');
  static const _storageChannel = MethodChannel('com.onda.app/storage');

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
            ),
          )
          .where((o) => o.url.isNotEmpty)
          .toList(growable: false);

      final bestAudio = (raw['bestAudioUrl'] as String?) ?? '';
      if (bestAudio.isEmpty && audioList.isEmpty && videoList.isEmpty) {
        throw const NativeExtractorException(
          'No playable audio stream returned for this video.',
        );
      }

      return ResolvedMediaStreams(
        videoId: videoId,
        bestAudioUrl: bestAudio,
        audioOptions: audioList,
        videoOptions: videoList,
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

  Future<String?> startDownload({
    required String downloadId,
    required String streamUrl,
    required String fileName,
    required ContentType category,
  }) async {
    try {
      return await _downloadChannel.invokeMethod<String>(
        'start',
        <String, dynamic>{
          'downloadId': downloadId,
          'streamUrl': streamUrl,
          'fileName': fileName,
          'category': category.name,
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
