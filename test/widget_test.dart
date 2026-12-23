import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onda/app.dart';
import 'package:onda/core/utils/formatters.dart';
import 'package:onda/features/media/data/local_store.dart';
import 'package:onda/features/media/data/media_repository.dart';
import 'package:onda/features/media/data/native_channel_bridge.dart';
import 'package:onda/features/media/domain/media_models.dart';
import 'package:onda/features/media/domain/subtitle_models.dart';
import 'package:onda/features/media/presentation/providers/media_providers.dart';
import 'package:onda/features/settings/domain/app_settings.dart';
import 'package:onda/features/settings/presentation/providers/settings_provider.dart';

const List<MediaItem> _fixtureItems = [
  MediaItem(
    id: 'kCc8FmEb1nY',
    url: 'https://www.youtube.com/watch?v=kCc8FmEb1nY',
    title: "Let's build GPT: from scratch",
    channel: 'Andrej Karpathy',
    durationSeconds: 6978,
    thumbnailUrl: '',
    contentType: ContentType.lecture,
  ),
  MediaItem(
    id: 'aircAruvnKk',
    url: 'https://www.youtube.com/watch?v=aircAruvnKk',
    title: 'But what is a neural network?',
    channel: '3Blue1Brown',
    durationSeconds: 1153,
    thumbnailUrl: '',
    contentType: ContentType.lecture,
  ),
  MediaItem(
    id: 'jfKfPfyJRdk',
    url: 'https://www.youtube.com/watch?v=jfKfPfyJRdk',
    title: 'lofi hip hop radio',
    channel: 'Lofi Girl',
    durationSeconds: 3600,
    thumbnailUrl: '',
    contentType: ContentType.fun,
    isLive: true,
  ),
];

const _fixtureChannel = ChannelItem(
  id: 'ch_3b1b',
  url: 'https://www.youtube.com/@3blue1brown',
  name: '3Blue1Brown',
  avatarUrl: '',
  subscriberCount: 6500000,
  description: 'Animated math explanations',
  verified: true,
);

class _FakeLocalStore extends OndaLocalStore {
  _FakeLocalStore({this.initialLists});
  final List<MediaList>? initialLists;
  List<MediaList>? savedLists;
  List<HistoryEntry>? savedHistory;
  List<ChannelItem>? savedFollowedChannels;
  AppSettings? savedSettings;
  bool cleared = false;

  @override
  Future<void> ensureLoaded() async {}
  @override
  Future<List<MediaList>?> loadLists() async => initialLists ?? savedLists;
  @override
  Future<void> saveLists(List<MediaList> lists) async {
    savedLists = lists;
  }
  @override
  Future<List<AudioBookmark>?> loadBookmarks() async => null;
  @override
  Future<void> saveBookmarks(List<AudioBookmark> bookmarks) async {}
  @override
  Future<List<HistoryEntry>?> loadHistory() async => savedHistory;
  @override
  Future<void> saveHistory(List<HistoryEntry> entries) async {
    savedHistory = entries;
  }
  @override
  Future<List<ChannelItem>?> loadFollowedChannels() async =>
      savedFollowedChannels;
  @override
  Future<void> saveFollowedChannels(List<ChannelItem> channels) async {
    savedFollowedChannels = channels;
  }
  @override
  Future<List<String>?> loadRecentSearches() async => null;
  @override
  Future<void> saveRecentSearches(List<String> searches) async {}
  @override
  Future<Map<String, int>> loadResumePositions() async => {};
  @override
  Future<void> saveResumePositions(Map<String, int> positions) async {}
  @override
  Future<List<DownloadTask>?> loadCompletedDownloads() async => null;
  @override
  Future<void> saveCompletedDownloads(List<DownloadTask> tasks) async {}
  @override
  Future<AppSettings?> loadSettings() async => savedSettings;
  @override
  Future<void> saveSettings(AppSettings settings) async {
    savedSettings = settings;
  }
  @override
  Future<void> clearAll() async {
    cleared = true;
    savedLists = null;
    savedHistory = null;
    savedSettings = null;
  }
}

class _FakeNativeBridge extends NativeChannelBridge {
  _FakeNativeBridge({this.failStreams = false});
  final bool failStreams;

  @override
  Future<NativeEngineInfo> getEngineInfo() async => NativeEngineInfo.fallback;

  @override
  Future<List<MediaItem>> fetchDiscovery({ContentType? contentType}) async =>
      _fixtureItems;

  @override
  Future<List<MediaItem>> searchYoutube({
    required String query,
    ContentType? contentType,
  }) async =>
      _fixtureItems;

  @override
  Future<List<ChannelItem>> searchChannels(String query) async =>
      const [_fixtureChannel];

  @override
  Future<ChannelPageData> fetchChannelVideos(String channelUrl) async =>
      const ChannelPageData(
        url: 'https://www.youtube.com/@3blue1brown',
        name: '3Blue1Brown',
        avatarUrl: '',
        bannerUrl: '',
        subscriberCount: 6500000,
        description: 'Animated math explanations',
        verified: true,
        videos: _fixtureItems,
      );

  @override
  Future<ResolvedMediaStreams> resolveStreams(String videoId) async {
    if (failStreams) {
      throw const NativeExtractorException('Simulated extraction error');
    }
    return ResolvedMediaStreams(
      videoId: videoId,
      bestAudioUrl: 'https://example.com/audio.m4a',
      isNativeResolved: true,
      audioOptions: const [
        StreamOption(
          url: 'https://example.com/audio.m4a',
          format: DownloadFormat.audio,
          qualityLabel: '128 kbps M4A',
          extension: 'm4a',
          estimatedBytes: 18 * 1024 * 1024,
          bitrateKbps: 128,
        ),
      ],
      videoOptions: const [
        StreamOption(
          url: 'https://example.com/video.mp4',
          format: DownloadFormat.video,
          qualityLabel: '360p MP4',
          extension: 'mp4',
          estimatedBytes: 42 * 1024 * 1024,
          resolution: '360p',
        ),
      ],
    );
  }

  String? lastMimeType;
  String? lastAudioTrackKey;
  int lastPreampDb = 0;
  List<FallbackStream> lastFallbacks = const [];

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
    lastMimeType = mimeType;
    lastAudioTrackKey = audioTrackKey;
    lastFallbacks = fallbackStreams;
    return true;
  }

  @override
  Future<bool> pauseAudio() async => true;
  @override
  Future<bool> resumeAudio() async => true;
  @override
  Future<bool> setEqPreset(EqPreset preset) async => true;
  @override
  Future<bool> setPreampDb(int db) async {
    lastPreampDb = db;
    return true;
  }
  @override
  Future<MediaItem> fetchVideoItem(String videoUrlOrId) async =>
      _fixtureItems.first;
  @override
  Future<ImportedPlaylist> importPlaylist(String urlOrId) async =>
      ImportedPlaylist(
        name: 'Imported Course',
        url: urlOrId,
        uploaderName: '3Blue1Brown',
        items: _fixtureItems,
      );
  @override
  Future<String?> saveSubtitleFile({
    required String baseFileName,
    required String content,
    required String extension,
    String category = 'subtitles',
    String? folderName,
    String? siblingMediaPath,
  }) async =>
      '/data/onda/$baseFileName';
  @override
  Future<String?> getPendingSharedUrl() async => null;
  @override
  Stream<String> incomingSharedUrls() => const Stream.empty();
  String? lastDownloadVideoId;
  String? lastMuxAudioUrl;
  String? lastDownloadResolution;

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
    lastDownloadVideoId = videoId;
    lastMuxAudioUrl = muxAudioUrl;
    lastDownloadResolution = resolution;
    return folderName != null
        ? '/data/onda/lists/$folderName/$fileName'
        : '/data/onda/$fileName';
  }
  @override
  Future<String?> writePlaylistManifest({
    required String folderName,
    required List<Map<String, String>> entries,
  }) async =>
      '/data/onda/lists/$folderName/$folderName.m3u';
  @override
  Future<bool> pauseDownload(String downloadId) async => true;
  @override
  Future<bool> deleteDownload(String downloadId, String? localPath) async =>
      true;
  @override
  Stream<Map<Object?, Object?>> playerEvents() => const Stream.empty();
  @override
  Stream<Map<Object?, Object?>> downloadEvents() => const Stream.empty();
  @override
  Future<String?> configureStorage({
    String? rootPath,
    required bool useSubfolders,
  }) async =>
      rootPath ?? '/storage/emulated/0/Download/Onda';
  @override
  Future<Map<String, dynamic>?> getStorageInfo() async => {
        'downloadPath': '/storage/emulated/0/Download/Onda',
        'cacheBytes': 2 * 1024 * 1024,
        'downloadsBytes': 12 * 1024 * 1024,
        'freeBytes': 32 * 1024 * 1024 * 1024,
      };
  @override
  Future<Map<String, String>> getPresetPaths() async => const {
        'downloads': '/storage/emulated/0/Download/Onda',
        'music': '/storage/emulated/0/Music/Onda',
        'app': '/storage/emulated/0/Android/data/com.onda.onda/files/Onda',
      };
  @override
  Future<int> clearTempCache() async => 2 * 1024 * 1024;
  @override
  Future<String?> pickDownloadFolder() async => '/storage/emulated/0/Music/Onda';
  @override
  Future<String?> exportBackupJson({
    required String fileName,
    required String content,
  }) async =>
      fileName;
  @override
  Future<String?> importBackupJson() async => null;
  @override
  Future<bool> configureDataSaver({
    required bool dataSaverEnabled,
    required int streamCacheMb,
    required bool mlKitWifiOnly,
  }) async =>
      true;
  @override
  Future<int> clearStreamCache() async => 1024 * 1024;
  @override
  Future<TranscriptPayload> fetchTranscript({
    required String videoId,
    required String targetLang,
    String? sourceLang,
    bool forceRefresh = false,
  }) async =>
      TranscriptPayload(
        videoId: videoId,
        sourceLang: 'en',
        targetLang: targetLang,
        engineUsed: 'mlkit_offline',
        availableLangs: const [
          SubtitleTrackInfo(code: 'en', name: 'English', autoGenerated: false),
        ],
        cues: const [
          SubtitleCue(
            startMs: 0,
            endMs: 4000,
            text: 'Welcome to this neural network lecture',
            translatedText: 'أهلاً بكم في محاضرة الشبكات العصبية',
          ),
          SubtitleCue(
            startMs: 4000,
            endMs: 8000,
            text: 'Today we build an API from scratch',
            translatedText: 'اليوم هنبني API من الصفر',
          ),
        ],
      );
  @override
  Future<TranscriptPayload> polishTranscript({
    required String videoId,
    required String targetLang,
  }) =>
      fetchTranscript(videoId: videoId, targetLang: targetLang);
  @override
  Future<List<String>> listMlKitModels() async => const ['ar', 'en'];
  @override
  Future<bool> downloadMlKitModel(String langCode) async => true;
  @override
  Future<bool> deleteMlKitModel(String langCode) async => true;
  @override
  Future<bool> saveAiKey(String apiKey) async => true;
  @override
  Future<bool> hasAiKey() async => false;
  @override
  Future<bool> clearAiKey() async => true;
}

ProviderContainer _makeContainer({bool failStreams = false}) =>
    ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(_FakeLocalStore()),
        nativeBridgeProvider
            .overrideWithValue(_FakeNativeBridge(failStreams: failStreams)),
      ],
    );

void main() {
  group('OndaFormatters', () {
    test('formats tabular durations and sizes', () {
      expect(OndaFormatters.durationSeconds(65), '1:05');
      expect(OndaFormatters.durationSeconds(3661), '1:01:01');
      expect(OndaFormatters.bytes(25 * 1024 * 1024), '25.0 MB');
      expect(OndaFormatters.compactViews(6500000), '6.5M');
    });
  });

  group('Zero-Fake-Data & Channel Logic', () {
    test('starts with completely empty lists, bookmarks, recent searches, and vault',
        () {
      final container = _makeContainer();
      addTearDown(container.dispose);

      expect(container.read(recentSearchesProvider), isEmpty);
      expect(container.read(mediaListsProvider), isEmpty);
      expect(container.read(bookmarksProvider), isEmpty);
      expect(container.read(downloadsProvider), isEmpty);
    });

    test('surfaces real PlaybackStatus.error instead of silent fake playback',
        () async {
      final container = _makeContainer(failStreams: true);
      addTearDown(container.dispose);

      await container
          .read(audioPlayerProvider.notifier)
          .playLiveAudio(_fixtureItems.first);

      final st = container.read(audioPlayerProvider);
      expect(st.status, PlaybackStatus.error);
      expect(st.errorMessage, contains('Simulated extraction error'));
    });

    test('searches channels and fetches channel videos via repository',
        () async {
      final repo = NativeMediaRepository(_FakeNativeBridge());
      final channels = await repo.searchChannels('3blue1brown');
      expect(channels.single.name, '3Blue1Brown');

      final page = await repo.fetchChannelVideos(channels.single.url);
      expect(page.videos.length, 3);
    });

    test('unicode/Arabic download titles produce unique filenames', () async {
      final container = _makeContainer();
      addTearDown(container.dispose);

      const opt = StreamOption(
        url: 'https://example.com/a.m4a',
        format: DownloadFormat.audio,
        qualityLabel: '128 kbps M4A',
        extension: 'm4a',
        estimatedBytes: 1024,
        bitrateKbps: 128,
      );
      final dl = container.read(downloadsProvider.notifier);
      await dl.enqueueDownload(
        item: const MediaItem(
          id: 'vidAlpha123',
          url: 'https://www.youtube.com/watch?v=vidAlpha123',
          title: 'محاضرة الأولى',
          channel: 'قناة',
          durationSeconds: 100,
          thumbnailUrl: '',
          contentType: ContentType.lecture,
        ),
        option: opt,
        contentType: ContentType.lecture,
      );
      await dl.enqueueDownload(
        item: const MediaItem(
          id: 'vidBeta4567',
          url: 'https://www.youtube.com/watch?v=vidBeta4567',
          title: 'محاضرة الثانية',
          channel: 'قناة',
          durationSeconds: 100,
          thumbnailUrl: '',
          contentType: ContentType.lecture,
        ),
        option: opt,
        contentType: ContentType.lecture,
      );
      final tasks = container.read(downloadsProvider);
      expect(tasks[0].fileName, isNot(equals(tasks[1].fileName)));
    });
  });

  group('OndaApp UI flows', () {
    testWidgets('renders solid docked NavigationBar and searches Channels',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(_FakeLocalStore()),
            nativeBridgeProvider.overrideWithValue(_FakeNativeBridge()),
          ],
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(CarouselView), findsOneWidget);

      // Navigate to Search tab
      await tester.tap(find.byIcon(LucideIcons.search).last);
      await tester.pumpAndSettle();
      expect(find.text('Search YouTube'), findsOneWidget);

      // Switch to Channels mode
      await tester.tap(find.text('Channels'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '3Blue1Brown');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(find.text('3Blue1Brown'), findsWidgets);
      expect(find.text('6.5M subscribers'), findsOneWidget);

      // Open channel page and verify its videos render
      await tester.tap(find.text('6.5M subscribers'));
      await tester.pumpAndSettle();

      expect(find.text('Play All Audio'), findsOneWidget);
      expect(find.text("Let's build GPT: from scratch"), findsOneWidget);
    });

    testWidgets('opens SettingsScreen and updates theme, AMOLED, and accent',
        (tester) async {
      final container = _makeContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).themeMode, ThemeMode.light);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).themeMode, ThemeMode.dark);

      await tester.tap(find.text('AMOLED Pure Black'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).amoledBlack, isTrue);

      await tester.tap(find.byTooltip('Emerald'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).accent, OndaAccent.emerald);
    });
  });

  group('Settings & Disk Backup', () {
    test('AppSettings JSON round-trip preserves all fields', () {
      const original = AppSettings(
        themeMode: ThemeMode.light,
        accent: OndaAccent.iris,
        amoledBlack: true,
        customDownloadPath: '/storage/emulated/0/Music/Onda',
        autoSubfolders: false,
        defaultDownloadFormat: DownloadFormat.video,
        defaultAudioQuality: AudioQualityPref.balanced,
        defaultVideoQuality: VideoQualityPref.p1080,
        defaultSpeed: 1.5,
        defaultEqPreset: EqPreset.voiceBoost,
        autoResume: false,
        autoPlayNext: false,
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.themeMode, ThemeMode.light);
      expect(restored.accent, OndaAccent.iris);
      expect(restored.amoledBlack, isTrue);
      expect(restored.customDownloadPath, '/storage/emulated/0/Music/Onda');
      expect(restored.autoSubfolders, isFalse);
      expect(restored.defaultDownloadFormat, DownloadFormat.video);
      expect(restored.defaultAudioQuality, AudioQualityPref.balanced);
      expect(restored.defaultVideoQuality, VideoQualityPref.p1080);
      expect(restored.defaultSpeed, 1.5);
      expect(restored.defaultEqPreset, EqPreset.voiceBoost);
      expect(restored.autoResume, isFalse);
      expect(restored.autoPlayNext, isFalse);
    });

    test('buildBackupJson and restoreFromBackupJson round-trip full state',
        () async {
      final source = _makeContainer();
      addTearDown(source.dispose);

      source
          .read(mediaListsProvider.notifier)
          .createList(name: 'Deep Focus', accentType: ContentType.lecture);
      final createdList = source.read(mediaListsProvider).single;
      source
          .read(mediaListsProvider.notifier)
          .toggleItemInList(createdList.id, _fixtureItems.first);
      source.read(bookmarksProvider.notifier).addBookmark(
            track: _fixtureItems.first,
            position: const Duration(milliseconds: 42000),
            label: 'Key insight',
          );
      source.read(recentSearchesProvider.notifier).add('karpathy gpt');
      await source.read(settingsProvider.notifier).setAccent(OndaAccent.emerald);
      await source
          .read(settingsProvider.notifier)
          .setDefaultAudioQuality(AudioQualityPref.voiceSaver);

      final backupJson =
          source.read(settingsProvider.notifier).buildBackupJson();

      final target = _makeContainer();
      addTearDown(target.dispose);
      final importedCount = await target
          .read(settingsProvider.notifier)
          .restoreFromBackupJson(backupJson);

      expect(importedCount, 1);
      expect(target.read(mediaListsProvider).single.name, 'Deep Focus');
      expect(target.read(mediaListsProvider).single.items.length, 1);
      expect(target.read(bookmarksProvider).single.label, 'Key insight');
      expect(target.read(recentSearchesProvider), contains('karpathy gpt'));
      expect(target.read(settingsProvider).accent, OndaAccent.emerald);
      expect(
        target.read(settingsProvider).defaultAudioQuality,
        AudioQualityPref.voiceSaver,
      );
    });
  });

  group('Subtitles RTL & Data Saver', () {
    test('isRtlText detects Arabic and mixed Arabic/English accurately', () {
      expect(isRtlText('أهلاً بكم في المحاضرة'), isTrue);
      expect(isRtlText('اليوم هنبني API من الصفر'), isTrue);
      expect(isRtlText('Welcome to this lecture'), isFalse);
    });

    test('TranscriptPayload finds active cue with binary search', () {
      const payload = TranscriptPayload(
        videoId: 'v1',
        sourceLang: 'en',
        targetLang: 'ar',
        engineUsed: 'mlkit_offline',
        availableLangs: [],
        cues: [
          SubtitleCue(startMs: 0, endMs: 3000, text: 'one'),
          SubtitleCue(startMs: 3000, endMs: 7000, text: 'two'),
          SubtitleCue(startMs: 7000, endMs: 12000, text: 'three'),
        ],
      );
      expect(payload.findActiveCueIndex(0), 0);
      expect(payload.findActiveCueIndex(4500), 1);
      expect(payload.findActiveCueIndex(11999), 2);
      expect(payload.findActiveCueIndex(15000), 2);
    });

    test('formatCuesAsSrt exports translated Arabic timestamps cleanly', () {
      final srt = formatCuesAsSrt(
        const [
          SubtitleCue(
            startMs: 1500,
            endMs: 4200,
            text: 'Hello world',
            translatedText: 'مرحباً بالعالم',
          ),
        ],
        useTranslated: true,
      );
      expect(srt, contains('00:00:01,500 --> 00:00:04,200'));
      expect(srt, contains('مرحباً بالعالم'));
    });

    test('AppSettings preserves Data Saver and Subtitle preferences', () {
      const s = AppSettings(
        dataSaverEnabled: false,
        streamCacheMb: 500,
        subtitleTargetLang: 'fr',
        subtitleDisplayMode: SubtitleDisplayMode.translatedOnly,
        autoFetchSubtitles: false,
        mlKitWifiOnly: false,
      );
      final restored = AppSettings.fromJson(s.toJson());
      expect(restored.dataSaverEnabled, isFalse);
      expect(restored.streamCacheMb, 500);
      expect(restored.subtitleTargetLang, 'fr');
      expect(restored.subtitleDisplayMode, SubtitleDisplayMode.translatedOnly);
      expect(restored.autoFetchSubtitles, isFalse);
      expect(restored.mlKitWifiOnly, isFalse);
    });

    test('playLiveAudio forwards mimeType and fallbackStreams to native engine',
        () async {
      final fakeBridge = _FakeNativeBridgeWithFallbacks();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(_FakeLocalStore()),
          nativeBridgeProvider.overrideWithValue(fakeBridge),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(audioPlayerProvider.notifier)
          .playLiveAudio(_fixtureItems.first);

      expect(fakeBridge.lastMimeType, 'audio/mp4');
      expect(fakeBridge.lastFallbacks.length, 2);
      expect(fakeBridge.lastFallbacks.first.mimeType, 'audio/webm');
      expect(fakeBridge.lastFallbacks.last.mimeType, 'application/x-mpegURL');
    });

    test('playLiveAudio pauses previous track immediately when switching tracks',
        () async {
      final fakeBridge = _FakeNativeBridgeWithFallbacks();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(_FakeLocalStore()),
          nativeBridgeProvider.overrideWithValue(fakeBridge),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(audioPlayerProvider.notifier);
      await notifier.playLiveAudio(_fixtureItems[0]);
      final pausesBefore = fakeBridge.pauseCount;

      await notifier.playLiveAudio(_fixtureItems[1]);
      expect(fakeBridge.pauseCount, greaterThan(pausesBefore));
    });

    test('original_needs_pack engine label maps cleanly to Original CC', () {
      const p = TranscriptPayload(
        videoId: 'abc12345678',
        sourceLang: 'en',
        targetLang: 'ar',
        engineUsed: 'original_needs_pack',
        availableLangs: [],
        cues: [],
        message: 'Download Arabic pack',
      );
      expect(p.engineBadgeLabel, 'Original CC');
      expect(p.message, 'Download Arabic pack');
    });
  });

  group('v1.5.0 Persistent Lists, Folder Downloads & History', () {
    test('WatchHistoryNotifier deduplicates, updates position, and round-trips backup',
        () async {
      final source = _makeContainer();
      addTearDown(source.dispose);

      final history = source.read(watchHistoryProvider.notifier);
      history.recordPlay(_fixtureItems[0], positionSeconds: 15);
      history.recordPlay(_fixtureItems[1], positionSeconds: 40);
      history.recordPlay(_fixtureItems[0], positionSeconds: 90);
      history.updatePosition(_fixtureItems[0].id, 120);

      final items = source.read(watchHistoryProvider);
      expect(items.length, 2);
      expect(items.first.item.id, _fixtureItems[0].id);
      expect(items.first.positionSeconds, 120);

      final backupJson =
          source.read(settingsProvider.notifier).buildBackupJson();

      final target = _makeContainer();
      addTearDown(target.dispose);
      await target
          .read(settingsProvider.notifier)
          .restoreFromBackupJson(backupJson);

      final restored = target.read(watchHistoryProvider);
      expect(restored.length, 2);
      expect(restored.first.positionSeconds, 120);

      target.read(watchHistoryProvider.notifier).remove(_fixtureItems[0].id);
      expect(target.read(watchHistoryProvider).length, 1);

      target.read(watchHistoryProvider.notifier).clearAll();
      expect(target.read(watchHistoryProvider), isEmpty);
    });

    test('downloadListAsFolder dedupes, skips live, continues past failures, writes m3u, and keeps list intact',
        () async {
      final fakeBridge = _BatchFakeNativeBridge(failVideoId: 'failVid0001');
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(_FakeLocalStore()),
          nativeBridgeProvider.overrideWithValue(fakeBridge),
        ],
      );
      addTearDown(container.dispose);

      final list = MediaList(
        id: 'list_study_1',
        name: 'محاضرات الذكاء',
        accentType: ContentType.lecture,
        items: [
          _fixtureItems[0],
          _fixtureItems[0], // duplicate should be deduped
          const MediaItem(
            id: 'failVid0001',
            url: 'https://www.youtube.com/watch?v=failVid0001',
            title: 'Broken Video',
            channel: 'Test',
            durationSeconds: 300,
            thumbnailUrl: '',
            contentType: ContentType.lecture,
          ),
          _fixtureItems[2], // live stream should be skipped/failed cleanly
          _fixtureItems[1],
        ],
      );
      container.read(mediaListsProvider.notifier).restoreList(list);

      await container.read(downloadsProvider.notifier).downloadListAsFolder(
            list: list,
            format: DownloadFormat.audio,
            audioQuality: AudioQualityPref.highest,
            videoQuality: VideoQualityPref.p720,
          );

      final batch = container.read(listBatchProvider)!;
      expect(batch.isRunning, isFalse);
      expect(batch.total, 4); // duplicate removed
      expect(batch.completed, 2); // _fixtureItems[0] & _fixtureItems[1]
      expect(batch.failed, 2); // Broken Video + live stream
      expect(fakeBridge.lastManifestFolder, 'محاضرات الذكاء');
      expect(fakeBridge.lastManifestEntries.length, 2);
      expect(
        container.read(mediaListsProvider).single.items.length,
        5, // source list untouched!
      );

      // Re-running skips already-completed items cleanly
      await container.read(downloadsProvider.notifier).downloadListAsFolder(
            list: list,
            format: DownloadFormat.audio,
            audioQuality: AudioQualityPref.highest,
            videoQuality: VideoQualityPref.p720,
          );
      final rerun = container.read(listBatchProvider)!;
      expect(rerun.skipped, 2);
      expect(rerun.completed, 0);
    });

    test('delayed hydration merges early created lists without wiping disk lists',
        () async {
      final gate = Completer<List<MediaList>?>();
      final store = _DelayedFakeLocalStore(gate.future);
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(_FakeNativeBridge()),
        ],
      );
      addTearDown(container.dispose);

      // Read triggers _hydrate() while disk read is still pending
      expect(container.read(mediaListsProvider), isEmpty);

      // User creates a new list BEFORE disk finishes loading
      container
          .read(mediaListsProvider.notifier)
          .createList(name: 'New Early', accentType: ContentType.podcast);

      // Disk read finishes with an older persisted list
      gate.complete([
        MediaList(
          id: 'list_saved_1',
          name: 'Saved Study',
          accentType: ContentType.lecture,
          items: [_fixtureItems.first],
        ),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final names = container.read(mediaListsProvider).map((l) => l.name).toList();
      expect(names, containsAll(['New Early', 'Saved Study']));
      expect(store.savedLists?.length, 2);
    });

    testWidgets('Library shows History and confirms List Delete with Undo',
        (tester) async {
      final store = _FakeLocalStore(
        initialLists: [
          MediaList(
            id: 'list_1',
            name: 'Study Mix',
            accentType: ContentType.lecture,
            items: [_fixtureItems.first],
          ),
        ],
      );
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(_FakeNativeBridge()),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(watchHistoryProvider.notifier)
          .recordPlay(_fixtureItems.first, positionSeconds: 120);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(LucideIcons.library).last);
      await tester.pumpAndSettle();

      expect(find.text('History'), findsOneWidget);
      expect(find.text('Study Mix'), findsOneWidget);

      // Open list detail sheet and tap Delete List
      await tester.tap(find.text('Study Mix'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete List'));
      await tester.pumpAndSettle();

      // Confirmation dialog prevents accidental delete
      expect(find.text('Delete "Study Mix"?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(container.read(mediaListsProvider), isEmpty);

      // Undo restores the deleted list
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(mediaListsProvider).single.name, 'Study Mix');
    });
  });

  group('v1.6.0 Original Audio, Compact Bar, Chapters, Follow & Share', () {
    test('FollowedChannelsNotifier toggles, persists, and round-trips backup',
        () async {
      final source = _makeContainer();
      addTearDown(source.dispose);

      source.read(followedChannelsProvider.notifier).toggleFollow(_fixtureChannel);
      expect(source.read(followedChannelsProvider).length, 1);

      final backupJson =
          source.read(settingsProvider.notifier).buildBackupJson();

      final target = _makeContainer();
      addTearDown(target.dispose);
      await target
          .read(settingsProvider.notifier)
          .restoreFromBackupJson(backupJson);
      expect(target.read(followedChannelsProvider).single.name, '3Blue1Brown');

      target.read(followedChannelsProvider.notifier).toggleFollow(_fixtureChannel);
      expect(target.read(followedChannelsProvider), isEmpty);
    });

    test('AppSettings clamps preampDb safely between 0 and 9 dB', () {
      expect(AppSettings.fromJson(const {'preampDb': 25}).preampDb, 9);
      expect(AppSettings.fromJson(const {'preampDb': -4}).preampDb, 0);
      expect(AppSettings.fromJson(const {'preampDb': 6}).preampDb, 6);
    });

    test('URL helpers distinguish YouTube playlists vs videos accurately', () {
      expect(
        isYoutubePlaylistUrl('https://www.youtube.com/playlist?list=PL1234567890'),
        isTrue,
      );
      expect(
        isYoutubePlaylistUrl('PL1234567890abcdef'),
        isTrue,
      );
      expect(
        isYoutubeVideoUrl('https://youtu.be/kCc8FmEb1nY?t=30'),
        isTrue,
      );
      expect(
        isYoutubeVideoUrl('https://example.com/watch?v=kCc8FmEb1nY'),
        isFalse,
      );
    });

    test('forwards original audioTrackKey, loads chapters, and switches track seamlessly',
        () async {
      final fakeBridge = _MultiTrackFakeBridge();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(_FakeLocalStore()),
          nativeBridgeProvider.overrideWithValue(fakeBridge),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(audioPlayerProvider.notifier);
      await notifier.playLiveAudio(_fixtureItems.first);

      final st = container.read(audioPlayerProvider);
      expect(fakeBridge.lastAudioTrackKey, 'en_orig');
      expect(st.activeAudioTrackKey, 'en_orig');
      expect(st.chapters.length, 2);
      expect(st.currentChapterIndex, 0);

      await notifier.switchAudioTrack(st.audioTracks.last);
      expect(fakeBridge.lastAudioTrackKey, 'ar_dub');
      expect(container.read(audioPlayerProvider).activeAudioTrackKey, 'ar_dub');
    });

    test('adaptive video download forwards muxAudioUrl & videoId on enqueue and resume',
        () async {
      final fakeBridge = _FakeNativeBridge();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(_FakeLocalStore()),
          nativeBridgeProvider.overrideWithValue(fakeBridge),
        ],
      );
      addTearDown(container.dispose);

      const hdOption = StreamOption(
        url: 'https://example.com/1080p_video_only.mp4',
        format: DownloadFormat.video,
        qualityLabel: '1080p MP4',
        extension: 'mp4',
        estimatedBytes: 120 * 1024 * 1024,
        resolution: '1080p',
        muxAudioUrl: 'https://example.com/orig_audio.m4a',
      );
      expect(hdOption.needsMux, isTrue);

      final dl = container.read(downloadsProvider.notifier);
      final id = await dl.enqueueDownload(
        item: _fixtureItems.first,
        option: hdOption,
        contentType: ContentType.lecture,
      );
      expect(fakeBridge.lastDownloadVideoId, _fixtureItems.first.id);
      expect(fakeBridge.lastDownloadResolution, '1080p');
      expect(fakeBridge.lastMuxAudioUrl, 'https://example.com/orig_audio.m4a');

      await dl.pause(id);
      fakeBridge.lastDownloadVideoId = null;
      fakeBridge.lastMuxAudioUrl = null;
      await dl.resume(id);
      expect(fakeBridge.lastDownloadVideoId, _fixtureItems.first.id);
      expect(fakeBridge.lastMuxAudioUrl, 'https://example.com/orig_audio.m4a');
    });
  });
}

class _MultiTrackFakeBridge extends _FakeNativeBridge {
  @override
  Future<ResolvedMediaStreams> resolveStreams(String videoId) async {
    return const ResolvedMediaStreams(
      videoId: 'kCc8FmEb1nY',
      bestAudioUrl: 'https://example.com/en_orig.m4a',
      bestAudioMimeType: 'audio/mp4',
      bestAudioTrackKey: 'en_orig',
      isNativeResolved: true,
      audioOptions: [],
      videoOptions: [],
      audioTracks: [
        AudioTrackOption(
          id: 'en_orig',
          label: 'English (Original)',
          language: 'en',
          isOriginal: true,
          trackType: 'original',
          url: 'https://example.com/en_orig.m4a',
          mimeType: 'audio/mp4',
          bitrateKbps: 128,
          format: 'm4a',
        ),
        AudioTrackOption(
          id: 'ar_dub',
          label: 'العربية (Dubbed)',
          language: 'ar',
          isOriginal: false,
          trackType: 'dubbed',
          url: 'https://example.com/ar_dub.m4a',
          mimeType: 'audio/mp4',
          bitrateKbps: 128,
          format: 'm4a',
        ),
      ],
      chapters: [
        MediaChapter(title: 'Intro', startSeconds: 0),
        MediaChapter(title: 'Main Topic', startSeconds: 300),
      ],
    );
  }
}

class _DelayedFakeLocalStore extends _FakeLocalStore {
  _DelayedFakeLocalStore(this._listsFuture);
  final Future<List<MediaList>?> _listsFuture;

  @override
  Future<List<MediaList>?> loadLists() => _listsFuture;
}

class _BatchFakeNativeBridge extends _FakeNativeBridge {
  _BatchFakeNativeBridge({this.failVideoId});
  final String? failVideoId;
  final StreamController<Map<Object?, Object?>> _dlController =
      StreamController<Map<Object?, Object?>>.broadcast();
  String? lastManifestFolder;
  List<Map<String, String>> lastManifestEntries = const [];

  @override
  Stream<Map<Object?, Object?>> downloadEvents() => _dlController.stream;

  @override
  Future<ResolvedMediaStreams> resolveStreams(String videoId) async {
    if (videoId == failVideoId) {
      throw const NativeExtractorException('Extraction failed');
    }
    return super.resolveStreams(videoId);
  }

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
    final path = '/data/onda/lists/${folderName ?? ''}/$fileName';
    scheduleMicrotask(() {
      _dlController.add({
        'downloadId': downloadId,
        'status': 'completed',
        'downloadedBytes': 1024,
        'totalBytes': 1024,
        'speedBytesPerSec': 0,
        'localPath': path,
      });
    });
    return path;
  }

  @override
  Future<String?> writePlaylistManifest({
    required String folderName,
    required List<Map<String, String>> entries,
  }) async {
    lastManifestFolder = folderName;
    lastManifestEntries = entries;
    return '/data/onda/lists/$folderName/$folderName.m3u';
  }
}

class _FakeNativeBridgeWithFallbacks extends _FakeNativeBridge {
  int pauseCount = 0;

  @override
  Future<bool> pauseAudio() async {
    pauseCount++;
    return true;
  }

  @override
  Future<ResolvedMediaStreams> resolveStreams(String videoId) async {
    return ResolvedMediaStreams(
      videoId: videoId,
      bestAudioUrl: 'https://example.com/audio.m4a',
      bestAudioMimeType: 'audio/mp4',
      fallbackStreams: const [
        FallbackStream(
          url: 'https://example.com/audio.webm',
          mimeType: 'audio/webm',
        ),
        FallbackStream(
          url: 'https://example.com/live.m3u8',
          mimeType: 'application/x-mpegURL',
        ),
      ],
      isNativeResolved: true,
      audioOptions: const [],
      videoOptions: const [],
    );
  }
}
