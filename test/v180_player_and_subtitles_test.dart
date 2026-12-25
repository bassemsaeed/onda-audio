import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onda/core/theme/onda_theme.dart';
import 'package:onda/features/media/data/local_store.dart';
import 'package:onda/features/media/data/native_channel_bridge.dart';
import 'package:onda/features/media/domain/media_models.dart';
import 'package:onda/features/media/domain/subtitle_models.dart';
import 'package:onda/features/media/presentation/providers/inline_video_provider.dart';
import 'package:onda/features/media/presentation/providers/media_providers.dart';
import 'package:onda/features/media/presentation/providers/subtitle_provider.dart';
import 'package:onda/features/media/presentation/widgets/inline_video_player.dart';
import 'package:onda/features/media/presentation/widgets/now_playing_sheet.dart';
import 'package:onda/features/settings/domain/app_settings.dart';
import 'package:onda/features/settings/presentation/screens/settings_screen.dart';

const _sampleTrack = MediaItem(
  id: 'vid_v180_demo',
  url: 'https://www.youtube.com/watch?v=vid_v180_demo',
  title: 'Designing Modern Mobile Players',
  channel: 'Onda Studio',
  durationSeconds: 900,
  thumbnailUrl: '',
  contentType: ContentType.video,
);

class _FakeStore extends OndaLocalStore {
  AppSettings? settings;
  Map<String, int> resume = {};
  PlaybackSession? session;

  @override
  Future<void> ensureLoaded() async {}
  @override
  Future<List<MediaList>?> loadLists() async => const [];
  @override
  Future<void> saveLists(List<MediaList> value) async {}
  @override
  Future<List<AudioBookmark>?> loadBookmarks() async => const [];
  @override
  Future<void> saveBookmarks(List<AudioBookmark> value) async {}
  @override
  Future<List<HistoryEntry>?> loadHistory() async => const [];
  @override
  Future<void> saveHistory(List<HistoryEntry> value) async {}
  @override
  Future<List<ChannelItem>?> loadFollowedChannels() async => const [];
  @override
  Future<void> saveFollowedChannels(List<ChannelItem> value) async {}
  @override
  Future<List<String>?> loadRecentSearches() async => const [];
  @override
  Future<void> saveRecentSearches(List<String> value) async {}
  @override
  Future<Map<String, int>> loadResumePositions() async => Map.from(resume);
  @override
  Future<void> saveResumePositions(Map<String, int> value) async =>
      resume = Map.from(value);
  @override
  Future<List<DownloadTask>?> loadAllDownloads() async => const [];
  @override
  Future<void> saveAllDownloads(List<DownloadTask> value) async {}
  @override
  Future<PlaybackSession?> loadSession() async => session;
  @override
  Future<void> saveSession(PlaybackSession? value) async => session = value;
  @override
  Future<AppSettings?> loadSettings() async => settings;
  @override
  Future<void> saveSettings(AppSettings value) async => settings = value;
  @override
  Future<void> clearAll() async {}
}

class _FakeV180Bridge extends NativeChannelBridge {
  final inlineCtrl = StreamController<Map<Object?, Object?>>.broadcast();
  final modelCtrl = StreamController<Map<Object?, Object?>>.broadcast();
  final playerCtrl = StreamController<Map<Object?, Object?>>.broadcast();

  final List<String> callLog = [];
  int lastStartPosMs = -1;
  int stopReturnPosMs = 123456;
  int? lastSeekMs;
  String? lastSkippedId;
  int? lastPlayAudioStartMs;
  bool shouldFailWifiOnly = false;
  List<String> installedModels = ['en'];
  final Completer<bool> modelCompleter = Completer<bool>();
  bool useManualModelCompleter = false;

  void dispose() {
    inlineCtrl.close();
    modelCtrl.close();
    playerCtrl.close();
  }

  @override
  Stream<Map<Object?, Object?>> inlineVideoEvents() => inlineCtrl.stream;

  @override
  Stream<Map<Object?, Object?>> mlKitModelProgressEvents() => modelCtrl.stream;

  @override
  Stream<Map<Object?, Object?>> playerEvents() => playerCtrl.stream;

  @override
  Future<bool> pauseAudio() async {
    callLog.add('pauseAudio');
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
    callLog.add('playAudio:$startPositionMs');
    lastPlayAudioStartMs = startPositionMs;
    return true;
  }

  @override
  Future<ResolvedMediaStreams> resolveStreams(String videoId) async {
    return const ResolvedMediaStreams(
      videoId: 'vid_v180_demo',
      bestAudioUrl: 'https://example.com/audio.m4a',
      bestAudioMimeType: 'audio/mp4',
      bestAudioTrackKey: 'orig',
      audioOptions: [],
      videoOptions: [],
      isNativeResolved: true,
    );
  }

  @override
  Future<TranscriptPayload> fetchTranscript({
    required String videoId,
    required String targetLang,
    String? sourceLang,
    bool forceRefresh = false,
  }) async {
    return TranscriptPayload.empty;
  }

  @override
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
    callLog.add('startInlineVideo:$positionMs');
    lastStartPosMs = positionMs;
    return true;
  }

  @override
  Future<int> stopInlineVideo() async {
    callLog.add('stopInlineVideo');
    return stopReturnPosMs;
  }

  @override
  Future<bool> seekInlineVideo(int positionMs) async {
    lastSeekMs = positionMs;
    callLog.add('seekInlineVideo:$positionMs');
    return true;
  }

  @override
  Future<bool> skipInlineSponsor({
    required String id,
    required int endMs,
  }) async {
    lastSkippedId = id;
    return true;
  }

  @override
  Future<bool> pauseInlineVideo() async {
    callLog.add('pauseInlineVideo');
    return true;
  }

  @override
  Future<bool> resumeInlineVideo() async {
    callLog.add('resumeInlineVideo');
    return true;
  }

  @override
  Future<List<String>> listMlKitModels() async => installedModels;

  @override
  Future<bool> downloadMlKitModel(String langCode) async {
    callLog.add('downloadModel:$langCode');
    if (shouldFailWifiOnly) {
      modelCtrl.add({
        'langCode': langCode,
        'stage': 'failed',
        'elapsedSec': 0,
        'error':
            'Wi-Fi Only is enabled. Connect to Wi-Fi or turn off Wi-Fi Only to download (~30 MB).',
      });
      throw const NativeExtractorException(
        'Wi-Fi Only is enabled. Connect to Wi-Fi or turn off Wi-Fi Only to download (~30 MB).',
      );
    }
    if (useManualModelCompleter) {
      return modelCompleter.future;
    }
    installedModels = [...installedModels.toSet(), langCode];
    return true;
  }

  @override
  Future<bool> cancelMlKitModel(String langCode) async {
    callLog.add('cancelModel:$langCode');
    return true;
  }
}

void main() {
  test('Audio -> Inline Video -> Audio handoff preserves position with zero overlap',
      () async {
    final store = _FakeStore()
      ..session = PlaybackSession(
        queue: const [_sampleTrack],
        queueIndex: 0,
        positionSeconds: 45,
        chapters: const [],
        savedAt: DateTime(2026, 12, 25),
      );
    final bridge = _FakeV180Bridge()..stopReturnPosMs = 112000;
    addTearDown(bridge.dispose);

    final container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        nativeBridgeProvider.overrideWithValue(bridge),
      ],
    );
    addTearDown(container.dispose);

    // Wait for session hydration so currentItem is _sampleTrack at 45s.
    container.read(audioPlayerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 30));

    // Switch Audio -> Inline Video
    await container.read(inlineVideoProvider.notifier).switchToVideo();
    expect(container.read(inlineVideoProvider).isActive, isTrue);
    expect(bridge.lastStartPosMs, 45000);
    expect(
      bridge.callLog.indexOf('pauseAudio') <
          bridge.callLog.indexOf('startInlineVideo:45000'),
      isTrue,
      reason: 'Background audio MUST pause before inline video starts',
    );

    // Simulate live native playback event & SponsorBlock prompt
    bridge.inlineCtrl.add({
      'type': 'state',
      'videoId': _sampleTrack.id,
      'status': 'playing',
      'positionMs': 95000,
      'bufferedMs': 180000,
      'durationMs': 900000,
      'qualityLabel': '720p H264',
      'qualities': [
        {'height': 720, 'label': '720p H264', 'codec': 'h264', 'fps': 30},
        {'height': 480, 'label': '480p H264', 'codec': 'h264', 'fps': 30},
      ],
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(inlineVideoProvider).isPlaying, isTrue);
    expect(container.read(inlineVideoProvider).qualityLabel, '720p H264');
    expect(container.read(inlineVideoProvider).qualities.length, 2);
    expect(
      container.read(audioPlayerProvider).position,
      const Duration(milliseconds: 95000),
    );

    // Switch back Inline Video -> Audio
    await container.read(inlineVideoProvider.notifier).switchToAudio();
    expect(container.read(inlineVideoProvider).isActive, isFalse);
    expect(bridge.lastPlayAudioStartMs, 112000);
    expect(
      bridge.callLog.indexOf('stopInlineVideo') <
          bridge.callLog.indexOf('playAudio:112000'),
      isTrue,
      reason: 'Inline video MUST stop before background audio resumes',
    );
  });

  test('Inline Video SponsorBlock skip & undo work cleanly', () async {
    final store = _FakeStore()
      ..session = PlaybackSession(
        queue: const [_sampleTrack],
        queueIndex: 0,
        positionSeconds: 10,
        chapters: const [],
        savedAt: DateTime(2026, 12, 25),
      );
    final bridge = _FakeV180Bridge();
    addTearDown(bridge.dispose);

    final container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        nativeBridgeProvider.overrideWithValue(bridge),
      ],
    );
    addTearDown(container.dispose);

    container.read(audioPlayerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await container.read(inlineVideoProvider.notifier).switchToVideo();

    bridge.inlineCtrl.add({
      'type': 'sponsor',
      'action': 'prompt',
      'id': 'seg_99',
      'category': 'sponsor',
      'label': 'Sponsor',
      'startMs': 15000,
      'endMs': 45000,
      'color': 0xFF00D400,
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(inlineVideoProvider).sponsorEvent?.id, 'seg_99');

    await container.read(inlineVideoProvider.notifier).skipSponsor();
    expect(bridge.lastSkippedId, 'seg_99');
    expect(container.read(inlineVideoProvider).sponsorEvent, isNull);

    // Undo after auto-skip
    bridge.inlineCtrl.add({
      'type': 'sponsor',
      'action': 'skipped',
      'id': 'seg_100',
      'category': 'intro',
      'label': 'Intro',
      'startMs': 2000,
      'endMs': 14000,
      'color': 0xFF00FFFF,
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await container.read(inlineVideoProvider.notifier).undoSponsorSkip();
    expect(bridge.lastSeekMs, 2000);
  });

  test('ML Kit progress lifecycle ignores stale ticks after cancel', () async {
    final store = _FakeStore();
    final bridge = _FakeV180Bridge()..useManualModelCompleter = true;
    addTearDown(bridge.dispose);

    final container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        nativeBridgeProvider.overrideWithValue(bridge),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(mlKitDownloadsProvider.notifier);
    unawaited(notifier.startDownload('ar'));
    await Future<void>.delayed(const Duration(milliseconds: 10));

    bridge.modelCtrl.add({
      'langCode': 'ar',
      'stage': 'downloading',
      'elapsedSec': 18,
      'message': 'Downloading offline pack (~30 MB)…',
    });
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final active = container.read(mlKitDownloadsProvider)['ar']!;
    expect(active.isActive, isTrue);
    expect(active.elapsedSec, 18);
    expect(active.estimatedFraction, greaterThan(0.4));

    // Cancel and send a late tick — must stay cancelled!
    await notifier.cancelDownload('ar');
    bridge.modelCtrl.add({
      'langCode': 'ar',
      'stage': 'downloading',
      'elapsedSec': 22,
      'message': 'Should be ignored',
    });
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(container.read(mlKitDownloadsProvider)['ar']!.isCancelled, isTrue);
    expect(bridge.callLog, contains('cancelModel:ar'));
    bridge.modelCompleter.complete(false);
  });

  testWidgets('NowPlayingSheet renders Audio | Video switcher cleanly on 360x780',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _FakeStore()
      ..session = PlaybackSession(
        queue: const [_sampleTrack],
        queueIndex: 0,
        positionSeconds: 12,
        chapters: const [],
        savedAt: DateTime(2026, 12, 25),
      );
    final bridge = _FakeV180Bridge();
    addTearDown(bridge.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
        ],
        child: MaterialApp(
          theme: OndaTheme.dark(),
          home: const Scaffold(body: NowPlayingSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final audioSeg = find.byKey(const ValueKey('mode_switcher_audio'));
    final videoSeg = find.byKey(const ValueKey('mode_switcher_video'));
    expect(audioSeg, findsOneWidget);
    expect(videoSeg, findsOneWidget);
    expect(find.byType(InlineVideoPlayer), findsNothing);
    expect(tester.takeException(), isNull);

    // Tap Video switcher -> swaps thumbnail slot to InlineVideoPlayer!
    await tester.tap(videoSeg);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(InlineVideoPlayer), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tap Audio switcher -> swaps back to artwork!
    await tester.tap(audioSeg);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(InlineVideoPlayer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MlKitModelsSheet shows live progress, Cancel, and Wi-Fi Only 1-tap retry',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _FakeStore()
      ..settings = const AppSettings(mlKitWifiOnly: true);
    final bridge = _FakeV180Bridge()..shouldFailWifiOnly = true;
    addTearDown(bridge.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
        ],
        child: MaterialApp(
          theme: OndaTheme.dark(),
          home: const Scaffold(body: MlKitModelsSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offline Language Packs'), findsOneWidget);
    expect(
      find.textContaining('auto-translated captions already work online'),
      findsOneWidget,
    );

    // Tap Get on Arabic (first item) -> triggers fast Wi-Fi Only error with 1-tap retry
    await tester.tap(find.text('Get').first);
    await tester.pumpAndSettle();

    expect(find.text('Use Mobile Data & Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Now test 1-tap retry disables Wi-Fi Only and succeeds!
    bridge.shouldFailWifiOnly = false;
    await tester.tap(find.text('Use Mobile Data & Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Offline Ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MlKitModelsSheet renders live progress, timer, and Cancel button',
      (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _FakeStore()
      ..settings = const AppSettings(mlKitWifiOnly: false);
    final bridge = _FakeV180Bridge()..useManualModelCompleter = true;
    addTearDown(bridge.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nativeBridgeProvider.overrideWithValue(bridge),
        ],
        child: MaterialApp(
          theme: OndaTheme.dark(),
          home: const Scaffold(body: MlKitModelsSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Get').first);
    await tester.pump();
    bridge.modelCtrl.add({
      'langCode': 'ar',
      'stage': 'downloading',
      'elapsedSec': 14,
      'message': 'Downloading offline pack (~30 MB)…',
    });
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Downloading offline pack (~30 MB)…'), findsOneWidget);
    expect(find.text('14s'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsNothing);
    expect(bridge.callLog, contains('cancelModel:ar'));
    bridge.modelCompleter.complete(false);
  });
}
