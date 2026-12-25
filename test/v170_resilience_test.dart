import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onda/app.dart';
import 'package:onda/features/media/data/local_store.dart';
import 'package:onda/features/media/data/media_repository.dart';
import 'package:onda/features/media/data/native_channel_bridge.dart';
import 'package:onda/features/media/domain/media_models.dart';
import 'package:onda/features/media/presentation/providers/media_providers.dart';
import 'package:onda/features/media/presentation/screens/library_screen.dart';
import 'package:onda/features/media/presentation/screens/vault_screen.dart';
import 'package:onda/features/settings/domain/app_settings.dart';
import 'package:onda/features/settings/presentation/providers/settings_provider.dart';

const _trackA = MediaItem(
  id: 'vid_alpha_01',
  url: 'https://www.youtube.com/watch?v=vid_alpha_01',
  title: 'Systems Design Deep Dive',
  channel: 'Tech Craft',
  durationSeconds: 1800,
  thumbnailUrl: '',
  contentType: ContentType.lecture,
);

const _trackB = MediaItem(
  id: 'vid_beta_02',
  url: 'https://www.youtube.com/watch?v=vid_beta_02',
  title: 'Arabic History Podcast',
  channel: 'Al Qissa',
  durationSeconds: 2400,
  thumbnailUrl: '',
  contentType: ContentType.podcast,
);

const _chOne = ChannelItem(
  id: 'ch_1',
  url: 'https://www.youtube.com/@techcraft',
  name: 'Tech Craft',
  avatarUrl: '',
  subscriberCount: 500000,
  description: 'Engineering',
  verified: true,
);

const _chTwo = ChannelItem(
  id: 'ch_2',
  url: 'https://www.youtube.com/@brokenchannel',
  name: 'Broken Channel',
  avatarUrl: '',
  subscriberCount: 1000,
  description: 'Fails gracefully',
  verified: false,
);

/// In-memory fake store persisting across ProviderContainer restarts.
class _MemoryStore extends OndaLocalStore {
  List<MediaList>? lists;
  List<AudioBookmark>? bookmarks;
  List<HistoryEntry>? history;
  List<ChannelItem>? channels;
  List<String>? recentSearches;
  Map<String, int> resumePositions = {};
  List<DownloadTask>? downloads;
  PlaybackSession? session;
  AppSettings? settings;

  @override
  Future<void> ensureLoaded() async {}
  @override
  Future<List<MediaList>?> loadLists() async => lists;
  @override
  Future<void> saveLists(List<MediaList> value) async => lists = value;
  @override
  Future<List<AudioBookmark>?> loadBookmarks() async => bookmarks;
  @override
  Future<void> saveBookmarks(List<AudioBookmark> value) async =>
      bookmarks = value;
  @override
  Future<List<HistoryEntry>?> loadHistory() async => history;
  @override
  Future<void> saveHistory(List<HistoryEntry> value) async => history = value;
  @override
  Future<List<ChannelItem>?> loadFollowedChannels() async => channels;
  @override
  Future<void> saveFollowedChannels(List<ChannelItem> value) async =>
      channels = value;
  @override
  Future<List<String>?> loadRecentSearches() async => recentSearches;
  @override
  Future<void> saveRecentSearches(List<String> value) async =>
      recentSearches = value;
  @override
  Future<Map<String, int>> loadResumePositions() async =>
      Map<String, int>.from(resumePositions);
  @override
  Future<void> saveResumePositions(Map<String, int> value) async =>
      resumePositions = Map<String, int>.from(value);
  @override
  Future<List<DownloadTask>?> loadAllDownloads() async => downloads;
  @override
  Future<void> saveAllDownloads(List<DownloadTask> value) async =>
      downloads = value;
  @override
  Future<PlaybackSession?> loadSession() async => session;
  @override
  Future<void> saveSession(PlaybackSession? value) async => session = value;
  @override
  Future<AppSettings?> loadSettings() async => settings;
  @override
  Future<void> saveSettings(AppSettings value) async => settings = value;
  @override
  Future<void> clearAll() async {
    lists = null;
    bookmarks = null;
    history = null;
    channels = null;
    recentSearches = null;
    resumePositions = {};
    downloads = null;
    session = null;
    settings = null;
  }
}

class _TestBridge extends NativeChannelBridge {
  final downloadController =
      StreamController<Map<Object?, Object?>>.broadcast();
  final playerController = StreamController<Map<Object?, Object?>>.broadcast();

  bool wifiConnected = true;
  String? diskAutoBackup;
  Map<String, dynamic>? probeOverride;
  String? companionSrtOverride;
  Map<String, dynamic>? lastOpenVideoArgs;
  VideoPlayerResult? nextVideoResult;
  final List<String> startedDownloads = [];
  int playAudioCalls = 0;
  int lastStartPositionMs = 0;
  double lastSpeed = 1.0;

  @override
  Stream<Map<Object?, Object?>> downloadEvents() => downloadController.stream;

  @override
  Stream<Map<Object?, Object?>> playerEvents() => playerController.stream;

  @override
  Future<String?> configureStorage({
    String? rootPath,
    required bool useSubfolders,
  }) async =>
      rootPath ?? '/tmp/onda';

  @override
  Future<bool> configureDataSaver({
    required bool dataSaverEnabled,
    required int streamCacheMb,
    required bool mlKitWifiOnly,
  }) async =>
      true;

  @override
  Future<bool> setEqPreset(EqPreset preset) async => true;

  @override
  Future<bool> setPreampDb(int db) async => true;

  @override
  Future<bool> setAudioSpeed(double speed) async {
    lastSpeed = speed;
    return true;
  }

  @override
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
    playAudioCalls++;
    lastStartPositionMs = startPositionMs;
    return true;
  }

  @override
  Future<bool> pauseAudio() async => true;

  @override
  Future<bool> seekAudio(int positionMs) async => true;

  @override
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
    startedDownloads.add(downloadId);
    return '/storage/Onda/$fileName';
  }

  @override
  Future<bool> pauseDownload(String downloadId) async => true;

  @override
  Future<bool> deleteDownload(String downloadId, String? localPath) async =>
      true;

  @override
  Future<Map<String, dynamic>?> probePartialBytes({
    required String fileName,
    required ContentType category,
    String? folderName,
  }) async =>
      probeOverride;

  @override
  Future<bool> isWifiConnected() async => wifiConnected;

  @override
  Future<String?> writeAutoBackup(String jsonContent) async {
    diskAutoBackup = jsonContent;
    return '/storage/Onda/backups/onda_auto_backup.json';
  }

  @override
  Future<String?> readAutoBackup() async => diskAutoBackup;

  @override
  Future<String?> findCompanionSubtitle(String mediaPath) async =>
      companionSrtOverride;

  @override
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
    lastOpenVideoArgs = {
      'videoId': videoId,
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
    };
    return nextVideoResult;
  }

  void dispose() {
    downloadController.close();
    playerController.close();
  }
}

class _TestRepo implements MediaRepository {
  @override
  Future<NativeEngineInfo> getEngineInfo() async => NativeEngineInfo.fallback;

  @override
  Future<List<MediaItem>> fetchDiscovery({ContentType? filter}) async =>
      const [_trackA, _trackB];

  @override
  Future<List<MediaItem>> searchYoutube(
    String query, {
    ContentType? filter,
  }) async =>
      const [_trackA];

  @override
  Future<List<ChannelItem>> searchChannels(String query) async =>
      const [_chOne];

  @override
  Future<ChannelPageData> fetchChannelVideos(String channelUrl) async {
    if (channelUrl.contains('brokenchannel')) {
      throw Exception('Simulated channel failure');
    }
    return const ChannelPageData(
      url: 'https://www.youtube.com/@techcraft',
      name: 'Tech Craft',
      avatarUrl: '',
      bannerUrl: '',
      subscriberCount: 500000,
      description: '',
      verified: true,
      videos: [_trackA, _trackA, _trackB], // includes duplicate to test dedupe
    );
  }

  @override
  Future<MediaItem> fetchVideoItem(String videoUrlOrId) async => _trackA;

  @override
  Future<ImportedPlaylist> importPlaylist(String urlOrId) async =>
      const ImportedPlaylist(
        name: 'Imported',
        url: '',
        uploaderName: '',
        items: [_trackA],
      );

  @override
  Future<ResolvedMediaStreams> resolveStreams(MediaItem item) async {
    return ResolvedMediaStreams(
      videoId: item.id,
      bestAudioUrl: 'https://example.com/${item.id}.m4a',
      bestAudioMimeType: 'audio/mp4',
      bestAudioTrackKey: 'orig_en',
      audioTracks: const [
        AudioTrackOption(
          id: 'orig_en',
          label: 'English (Original)',
          language: 'en',
          isOriginal: true,
          trackType: 'original',
          url: 'https://example.com/en.m4a',
          mimeType: 'audio/mp4',
          bitrateKbps: 128,
          format: 'm4a',
        ),
        AudioTrackOption(
          id: 'dub_ar',
          label: 'Arabic (Dubbed)',
          language: 'ar',
          isOriginal: false,
          trackType: 'dubbed',
          url: 'https://example.com/ar.m4a',
          mimeType: 'audio/mp4',
          bitrateKbps: 128,
          format: 'm4a',
        ),
      ],
      audioOptions: const [
        StreamOption(
          url: 'https://example.com/audio.m4a',
          format: DownloadFormat.audio,
          qualityLabel: '128 kbps M4A',
          extension: 'm4a',
          estimatedBytes: 12000000,
          bitrateKbps: 128,
        ),
      ],
      videoOptions: const [
        StreamOption(
          url: 'https://example.com/video720.mp4',
          format: DownloadFormat.video,
          qualityLabel: '720p MP4',
          extension: 'mp4',
          estimatedBytes: 45000000,
          resolution: '720p',
          muxAudioUrl: 'https://example.com/audio.m4a',
        ),
      ],
    );
  }
}

void main() {
  group('DownloadTask full-state serialization (Bug A fix)', () {
    test('round-trips all 5 statuses and coerces active/queued to paused', () {
      const option = StreamOption(
        url: 'https://example.com/v720.mp4',
        format: DownloadFormat.video,
        qualityLabel: '720p MP4',
        extension: 'mp4',
        estimatedBytes: 50000000,
        resolution: '720p',
        muxAudioUrl: 'https://example.com/a.m4a',
      );

      final states = <DownloadStatus, String>{
        const DownloadQueued(): 'paused',
        const DownloadActive(
          downloadedBytes: 12000000,
          totalBytes: 50000000,
          speedBytesPerSec: 1000000,
          progressPercent: 45,
          phaseLabel: 'Downloading video…',
        ): 'paused',
        const DownloadPaused(
          downloadedBytes: 25000000,
          totalBytes: 50000000,
          progressPercent: 50,
        ): 'paused',
        const DownloadFailed(
          'HTTP 403',
          downloadedBytes: 18000000,
          totalBytes: 50000000,
          progressPercent: 36,
        ): 'failed',
        DownloadCompleted(
          localPath: '/storage/Onda/v720.mp4',
          totalBytes: 50000000,
          completedAt: DateTime(2026, 12, 24),
        ): 'completed',
      };

      for (final entry in states.entries) {
        final task = DownloadTask(
          id: 't_${entry.value}',
          item: _trackA,
          format: option.format,
          contentType: ContentType.lecture,
          qualityLabel: option.qualityLabel,
          streamUrl: option.url,
          fileName: 'test.mp4',
          resolution: '720p',
          muxAudioUrl: option.muxAudioUrl,
          status: entry.key,
        );
        final json = task.toJson();
        expect(json['status'], entry.value);
        final restored = DownloadTask.fromJson(json)!;
        expect(restored.id, task.id);
        expect(restored.muxAudioUrl, option.muxAudioUrl);
        expect(restored.resolution, '720p');
        if (entry.value == 'completed') {
          expect(restored.status, isA<DownloadCompleted>());
        } else if (entry.value == 'failed') {
          final f = restored.status as DownloadFailed;
          expect(f.message, 'HTTP 403');
          expect(f.downloadedBytes, 18000000);
          expect(f.progressPercent, 36);
        } else {
          expect(restored.status, isA<DownloadPaused>());
        }
      }
    });

    test('legacy completedDownloads JSON still parses cleanly', () {
      final legacy = {
        'id': 'dl_legacy',
        'item': _trackA.toJson(),
        'format': 'audio',
        'contentType': 'lecture',
        'qualityLabel': '128 kbps M4A',
        'streamUrl': 'https://example.com/a.m4a',
        'fileName': 'legacy.m4a',
        'localPath': '/storage/Onda/legacy.m4a',
        'totalBytes': 1024,
        'completedAt': '2026-12-20T10:00:00.000Z',
      };
      final restored = DownloadTask.fromCompletedJson(legacy)!;
      expect(restored.status, isA<DownloadCompleted>());
      expect((restored.status as DownloadCompleted).localPath,
          '/storage/Onda/legacy.m4a');
    });

    test('unfinished download survives container restart and reconciles .part bytes',
        () async {
      final store = _MemoryStore();
      final bridge1 = _TestBridge();

      final container1 = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge1),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      await container1.read(downloadsProvider.notifier).enqueueDownload(
            item: _trackA,
            option: const StreamOption(
              url: 'https://example.com/v720.mp4',
              format: DownloadFormat.video,
              qualityLabel: '720p MP4',
              extension: 'mp4',
              estimatedBytes: 40000000,
              resolution: '720p',
              muxAudioUrl: 'https://example.com/a.m4a',
            ),
            contentType: ContentType.lecture,
          );
      // Simulate progress event mid-transfer before app quit.
      bridge1.downloadController.add({
        'downloadId': 'dl_vid_alpha_01_video_720p',
        'status': 'downloading',
        'downloadedBytes': 15000000,
        'totalBytes': 40000000,
        'speedBytesPerSec': 2000000,
        'progressPercent': 38,
        'phaseLabel': 'Downloading video…',
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await container1.read(downloadsProvider.notifier).pause('dl_vid_alpha_01_video_720p');
      container1.dispose();
      bridge1.dispose();

      // App relaunches with a brand-new ProviderContainer & Bridge!
      final bridge2 = _TestBridge()
        ..probeOverride = {
          'exists': true,
          'completed': false,
          'localPath': '/storage/Onda/v720.mp4',
          'finalBytes': 0,
          'partialBytes': 17500000,
        };
      final container2 = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge2),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      addTearDown(() {
        container2.dispose();
        bridge2.dispose();
      });

      container2.read(downloadsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 60));

      final tasks = container2.read(downloadsProvider);
      expect(tasks, hasLength(1));
      expect(tasks.first.status, isA<DownloadPaused>());
      final paused = tasks.first.status as DownloadPaused;
      expect(paused.downloadedBytes, 17500000);
      expect(paused.progressPercent, 38);
    });

    test('muxing progress stays honest <100% until completed (Bug B fix)',
        () async {
      final store = _MemoryStore();
      final bridge = _TestBridge();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      addTearDown(() {
        container.dispose();
        bridge.dispose();
      });

      final id = await container.read(downloadsProvider.notifier).enqueueDownload(
            item: _trackA,
            option: const StreamOption(
              url: 'https://example.com/v720.mp4',
              format: DownloadFormat.video,
              qualityLabel: '720p MP4',
              extension: 'mp4',
              estimatedBytes: 40000000,
              resolution: '720p',
              muxAudioUrl: 'https://example.com/a.m4a',
            ),
            contentType: ContentType.lecture,
          );

      bridge.downloadController.add({
        'downloadId': id,
        'status': 'muxing',
        'downloadedBytes': 39000000,
        'totalBytes': 39000000,
        'speedBytesPerSec': 0,
        'progressPercent': 94,
        'phaseLabel': 'Merging video & audio…',
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));

      var active = container.read(downloadsProvider).first.status as DownloadActive;
      expect(active.isMuxing, isTrue);
      expect(active.phaseLabel, 'Merging video & audio…');
      expect(active.progress, closeTo(0.94, 0.001));
      expect(active.progress < 1.0, isTrue);

      // Even if someone passes progressPercent=100 while downloading, clamp <= 0.99.
      bridge.downloadController.add({
        'downloadId': id,
        'status': 'downloading',
        'downloadedBytes': 40000000,
        'totalBytes': 40000000,
        'speedBytesPerSec': 0,
        'progressPercent': 100,
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));
      active = container.read(downloadsProvider).first.status as DownloadActive;
      expect(active.progress, lessThanOrEqualTo(0.99));
    });
  });

  group('Session Restore & Audio <-> Video Handoff', () {
    test('session restores paused at saved position and never auto-plays',
        () async {
      final store = _MemoryStore()
        ..session = PlaybackSession(
          queue: const [_trackA, _trackB],
          queueIndex: 1,
          positionSeconds: 185,
          chapters: const [MediaChapter(title: 'Intro', startSeconds: 0)],
        );
      final bridge = _TestBridge();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      addTearDown(() {
        container.dispose();
        bridge.dispose();
      });

      container.read(audioPlayerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final state = container.read(audioPlayerProvider);
      expect(state.currentItem?.id, _trackB.id);
      expect(state.status, PlaybackStatus.paused);
      expect(state.position, const Duration(seconds: 185));
      expect(state.queue, hasLength(2));
      expect(bridge.playAudioCalls, 0); // NEVER auto-plays!
    });

    test('openInVideoPlayer passes SponsorBlock & video prefs and resumes audio on handoff',
        () async {
      final store = _MemoryStore();
      final bridge = _TestBridge()
        ..nextVideoResult = const VideoPlayerResult(
          positionMs: 125000,
          switchToAudio: true,
          audioTrackKey: 'orig_en',
          speed: 1.5,
        );
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      addTearDown(() {
        container.dispose();
        bridge.dispose();
      });

      await container.read(settingsProvider.notifier).setVideoSkipSeconds(15);
      await container
          .read(settingsProvider.notifier)
          .setSponsorBlockMode('intro', 'autoSkip');
      await container.read(audioPlayerProvider.notifier).playLiveAudio(_trackA);

      final res =
          await container.read(audioPlayerProvider.notifier).openInVideoPlayer();
      expect(res?.switchToAudio, isTrue);
      expect(bridge.lastOpenVideoArgs?['skipSeconds'], 15);
      final sb = jsonDecode(bridge.lastOpenVideoArgs?['sponsorBlockJson'] as String)
          as Map<String, dynamic>;
      expect(sb['intro'], 'autoSkip');
      expect(bridge.lastStartPositionMs, 125000);
      expect(bridge.lastSpeed, 1.5);
    });
  });

  group('Backup Schema v2, Bookmarks Notes, Feed & Wi-Fi Retry', () {
    test('Backup v2 round-trips notes, pending downloads, SponsorBlock & session; v1 works',
        () async {
      final store1 = _MemoryStore();
      final bridge1 = _TestBridge();
      final c1 = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store1),
          nativeBridgeProvider.overrideWithValue(bridge1),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );

      c1.read(mediaListsProvider.notifier).createList(
            name: 'Favorites',
            accentType: ContentType.lecture,
            initialItem: _trackA,
          );
      c1.read(bookmarksProvider.notifier).addBookmark(
            track: _trackA,
            position: const Duration(seconds: 90),
            label: 'Attention',
            note: 'Best explanation of Q/K/V',
          );
      await c1.read(downloadsProvider.notifier).enqueueDownload(
            item: _trackA,
            option: const StreamOption(
              url: 'https://example.com/a.m4a',
              format: DownloadFormat.audio,
              qualityLabel: '128k',
              extension: 'm4a',
              estimatedBytes: 1000,
            ),
            contentType: ContentType.lecture,
          );
      await c1
          .read(settingsProvider.notifier)
          .setSponsorBlockMode('outro', 'autoSkip');
      await c1.read(settingsProvider.notifier).setVideoPreferCodec('vp9');
      await store1.saveResumePositions({'vid_alpha_01': 333});

      final jsonV2 =
          await c1.read(settingsProvider.notifier).buildBackupJsonAsync();
      final decoded = jsonDecode(jsonV2) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], 2);
      expect((decoded['pendingDownloads'] as List).length, 1);

      c1.dispose();
      bridge1.dispose();

      // Restore into a fresh empty install!
      final store2 = _MemoryStore();
      final bridge2 = _TestBridge()..diskAutoBackup = jsonV2;
      final c2 = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store2),
          nativeBridgeProvider.overrideWithValue(bridge2),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      addTearDown(() {
        c2.dispose();
        bridge2.dispose();
      });

      expect(c2.read(settingsProvider.notifier).isFreshInstallEmpty(), isTrue);
      expect(await c2.read(settingsProvider.notifier).hasAutoBackupOnDisk(),
          isTrue);
      final count =
          await c2.read(settingsProvider.notifier).restoreLatestAutoBackup();
      expect(count, 1);
      expect(c2.read(bookmarksProvider).first.note, 'Best explanation of Q/K/V');
      expect(c2.read(downloadsProvider), hasLength(1));
      expect(c2.read(downloadsProvider).first.status, isA<DownloadPaused>());
      expect(c2.read(settingsProvider).videoPreferCodec, 'vp9');
      expect(c2.read(settingsProvider).sponsorBlockCategories['outro'],
          'autoSkip');

      // Ensure legacy v1 backup restores safely without crashing.
      final v1Json = jsonEncode({
        'app': 'onda',
        'schemaVersion': 1,
        'lists': [
          const MediaList(
            id: 'v1_list',
            name: 'Legacy List',
            accentType: ContentType.podcast,
            items: [],
          ).toJson(),
        ],
        'settings': {'themeMode': 'dark', 'videoSkipSeconds': 999},
      });
      await c2.read(settingsProvider.notifier).restoreFromBackupJson(v1Json);
      expect(c2.read(settingsProvider).videoSkipSeconds, 60); // clamped!
      expect(c2.read(mediaListsProvider).any((l) => l.name == 'Legacy List'),
          isTrue);
    });

    test('Bookmarks export Markdown and update notes cleanly', () {
      final store = _MemoryStore();
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);

      c.read(bookmarksProvider.notifier).addBookmark(
            track: _trackA,
            position: const Duration(seconds: 75),
            label: 'Intro',
            note: 'Initial note',
          );
      final bmId = c.read(bookmarksProvider).first.id;
      c.read(bookmarksProvider.notifier).updateBookmarkNote(
            bmId,
            label: 'Core Idea',
            note: 'Updated note text',
          );
      final md = c.read(bookmarksProvider.notifier).exportBookmarksMarkdown();
      expect(md, contains('[1:15] Core Idea'));
      expect(md, contains('> Updated note text'));
      expect(md, contains('&t=75s'));
    });

    test('followedFeedProvider deduplicates and isolates failing channels',
        () async {
      final store = _MemoryStore();
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
      );
      addTearDown(c.dispose);

      c.read(followedChannelsProvider.notifier).toggleFollow(_chOne);
      c.read(followedChannelsProvider.notifier).toggleFollow(_chTwo);

      final items = await c.read(followedFeedProvider.future);
      expect(items.map((e) => e.id).toList(), [_trackA.id, _trackB.id]);
    });

    test('retryAllPendingOnWifi respects Wi-Fi connectivity', () async {
      final store = _MemoryStore()
        ..downloads = const [
          DownloadTask(
            id: 'dl_paused_1',
            item: _trackA,
            format: DownloadFormat.audio,
            contentType: ContentType.lecture,
            qualityLabel: '128k',
            streamUrl: 'https://example.com/a.m4a',
            fileName: 'a.m4a',
            status: DownloadPaused(downloadedBytes: 500, totalBytes: 1000),
          ),
        ];
      final bridge = _TestBridge()..wifiConnected = false;
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
        ],
      );
      addTearDown(() {
        c.dispose();
        bridge.dispose();
      });

      c.read(downloadsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(await c.read(downloadsProvider.notifier).retryAllPendingOnWifi(), 0);
      expect(bridge.startedDownloads, isEmpty);

      bridge.wifiConnected = true;
      expect(await c.read(downloadsProvider.notifier).retryAllPendingOnWifi(), 1);
      expect(bridge.startedDownloads, ['dl_paused_1']);
    });

    test('AppSettings clamps invalid ranges and SponsorBlock modes', () {
      final parsed = AppSettings.fromJson({
        'videoPreferCodec': 'divx',
        'videoSkipSeconds': 2,
        'subtitleFontSize': 88.0,
        'subtitleBgOpacity': 3.0,
        'sponsorBlockCategories': {'sponsor': 'bogus', 'intro': 'autoSkip'},
      });
      expect(parsed.videoPreferCodec, 'auto');
      expect(parsed.videoSkipSeconds, 5);
      expect(parsed.subtitleFontSize, 28.0);
      expect(parsed.subtitleBgOpacity, 1.0);
      expect(parsed.sponsorBlockCategories['sponsor'], 'autoSkip'); // default
      expect(parsed.sponsorBlockCategories['intro'], 'autoSkip');
    });

    test('corrupt PlaybackSession JSON returns null safely', () {
      expect(PlaybackSession.fromJson({'queue': 'bad'}), isNull);
      expect(PlaybackSession.fromJson({'queue': []}), isNull);
    });

    test('VideoPlayerResult parses caught native error cleanly', () {
      final res = VideoPlayerResult.fromNativeMap({
        'positionMs': 4200,
        'switchToAudio': false,
        'speed': 1.0,
        'error': 'NullPointerException: simulated',
      });
      expect(res.positionMs, 4200);
      expect(res.error, 'NullPointerException: simulated');
    });
  });

  group('UI Verification: Vault muxing state & Library Search', () {
    testWidgets('VaultScreen displays muxing phase label honestly',
        (tester) async {
      final store = _MemoryStore();
      final bridge = _TestBridge();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            nativeBridgeProvider.overrideWithValue(bridge),
          ],
          child: const MaterialApp(home: VaultScreen()),
        ),
      );
      final container =
          ProviderScope.containerOf(tester.element(find.byType(VaultScreen)));
      await container.read(downloadsProvider.notifier).enqueueDownload(
            item: _trackA,
            option: const StreamOption(
              url: 'https://example.com/v.mp4',
              format: DownloadFormat.video,
              qualityLabel: '720p MP4',
              extension: 'mp4',
              estimatedBytes: 1000000,
              resolution: '720p',
              muxAudioUrl: 'https://example.com/a.m4a',
            ),
            contentType: ContentType.lecture,
          );
      bridge.downloadController.add({
        'downloadId': 'dl_vid_alpha_01_video_720p',
        'status': 'muxing',
        'downloadedBytes': 1000000,
        'totalBytes': 1000000,
        'speedBytesPerSec': 0,
        'progressPercent': 94,
        'phaseLabel': 'Merging video & audio…',
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('94% · Mux'), findsOneWidget);
      expect(find.text('Merging video & audio…'), findsOneWidget);
      bridge.dispose();
    });

    testWidgets('LibraryScreen filters moments by note content', (tester) async {
      final store = _MemoryStore()
        ..bookmarks = const [
          AudioBookmark(
            id: 'b1',
            trackId: 'vid_alpha_01',
            position: Duration(seconds: 60),
            label: 'Intro Hook',
            note: 'quantum entanglement quote',
            track: _trackA,
          ),
          AudioBookmark(
            id: 'b2',
            trackId: 'vid_beta_02',
            position: Duration(seconds: 120),
            label: 'Closing',
            note: 'cairo architecture',
            track: _trackB,
          ),
        ];
      final bridge = _TestBridge();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(store),
            nativeBridgeProvider.overrideWithValue(bridge),
          ],
          child: const MaterialApp(home: LibraryScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Intro Hook'), findsOneWidget);
      expect(find.text('Closing'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'quantum');
      await tester.pump();

      expect(find.text('Intro Hook'), findsOneWidget);
      expect(find.text('Closing'), findsNothing);
      bridge.dispose();
    });
  });

  // Sanity check that OndaApp still builds cleanly with v1.7.0 providers.
  testWidgets('OndaApp boots cleanly with empty store', (tester) async {
    final store = _MemoryStore();
    final bridge = _TestBridge();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
          mediaRepositoryProvider.overrideWithValue(_TestRepo()),
        ],
        child: const OndaApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Listen'), findsWidgets);
    bridge.dispose();
  });
}
