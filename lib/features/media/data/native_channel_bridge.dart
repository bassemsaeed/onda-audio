import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/media_models.dart';

/// Typed platform channel bridge communicating directly with the Kotlin
/// native engines in `MainActivity.kt`:
/// - `YoutubeExtractorEngine` (NewPipeExtractor)
/// - `NativeAudioEngine` (AndroidX Media3 ExoPlayer)
/// - `NativeDownloadEngine` (OkHttp + Kotlin Coroutines)
class NativeChannelBridge {
  NativeChannelBridge();

  static const _youtubeChannel = MethodChannel('com.onda.app/youtube');
  static const _playerChannel = MethodChannel('com.onda.app/player');
  static const _playerEventsChannel = EventChannel('com.onda.app/player_events');
  static const _downloadChannel = MethodChannel('com.onda.app/downloader');
  static const _downloadEventsChannel =
      EventChannel('com.onda.app/download_events');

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

  Future<List<MediaItem>?> searchYoutube({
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
      if (raw == null) return null;
      return raw
          .whereType<Map<Object?, Object?>>()
          .map(MediaItem.fromNativeMap)
          .toList(growable: false);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<ResolvedMediaStreams?> resolveStreams(String videoId) async {
    try {
      final raw = await _youtubeChannel.invokeMapMethod<Object?, Object?>(
        'resolveStreams',
        <String, dynamic>{'videoId': videoId},
      );
      if (raw == null) return null;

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
        return null;
      }

      return ResolvedMediaStreams(
        videoId: videoId,
        bestAudioUrl: bestAudio,
        audioOptions: audioList,
        videoOptions: videoList,
        isNativeResolved: true,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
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
