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
  AppSettings? savedSettings;
  bool cleared = false;

  @override
  Future<void> ensureLoaded() async {}
  @override
  Future<List<MediaList>?> loadLists() async => null;
  @override
  Future<void> saveLists(List<MediaList> lists) async {}
  @override
  Future<List<AudioBookmark>?> loadBookmarks() async => null;
  @override
  Future<void> saveBookmarks(List<AudioBookmark> bookmarks) async {}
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
    List<FallbackStream> fallbackStreams = const [],
  }) async {
    lastMimeType = mimeType;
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
  Future<String?> startDownload({
    required String downloadId,
    required String streamUrl,
    required String fileName,
    required ContentType category,
  }) async =>
      '/data/onda/$fileName';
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
