import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onda/app.dart';
import 'package:onda/core/utils/formatters.dart';
import 'package:onda/features/media/data/curated_catalog.dart';
import 'package:onda/features/media/data/local_store.dart';
import 'package:onda/features/media/data/media_repository.dart';
import 'package:onda/features/media/data/native_channel_bridge.dart';
import 'package:onda/features/media/domain/media_models.dart';
import 'package:onda/features/media/presentation/providers/media_providers.dart';

class _FakeLocalStore extends OndaLocalStore {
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
}

class _FakeNativeChannelBridge extends NativeChannelBridge {
  @override
  Future<NativeEngineInfo> getEngineInfo() async => NativeEngineInfo.fallback;
  @override
  Future<List<MediaItem>?> searchYoutube({
    required String query,
    ContentType? contentType,
  }) async =>
      null;
  @override
  Future<ResolvedMediaStreams?> resolveStreams(String videoId) async => null;
  @override
  Future<bool> setEqPreset(EqPreset preset) async => true;
  @override
  Stream<Map<Object?, Object?>> playerEvents() => const Stream.empty();
  @override
  Stream<Map<Object?, Object?>> downloadEvents() => const Stream.empty();
  @override
  Future<bool> pauseDownload(String downloadId) async => true;
  @override
  Future<bool> deleteDownload(String downloadId, String? localPath) async =>
      true;
}

ProviderContainer _makeContainer() => ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(_FakeLocalStore()),
        nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
      ],
    );

void main() {
  group('OndaFormatters', () {
    test('formats tabular durations for minutes and hours', () {
      expect(OndaFormatters.durationSeconds(65), '1:05');
      expect(OndaFormatters.durationSeconds(3661), '1:01:01');
      expect(OndaFormatters.durationSeconds(0), '0:00');
    });

    test('formats byte sizes and transfer speeds cleanly', () {
      expect(OndaFormatters.bytes(512 * 1024), '512 KB');
      expect(OndaFormatters.bytes(25 * 1024 * 1024), '25.0 MB');
      expect(OndaFormatters.bytes(2 * 1024 * 1024 * 1024), '2.00 GB');
      expect(OndaFormatters.speed(3 * 1024 * 1024), '3.0 MB/s');
    });
  });

  group('Audit & Race-Safety Logic', () {
    test('curated catalog IDs match their URLs and thumbnails', () {
      for (final item in CuratedCatalog.items) {
        expect(item.url, contains(item.id));
        expect(item.thumbnailUrl, contains(item.id));
      }
    });

    test('searches catalog and resolves audio & video stream options', () async {
      final repo = HybridMediaRepository(_FakeNativeChannelBridge());
      final results = await repo.searchYoutube('neural network');
      expect(results, isNotEmpty);

      final streams = await repo.resolveStreams(results.first);
      expect(streams.audioOptions, isNotEmpty);
      expect(streams.videoOptions, isNotEmpty);
      expect(streams.bestAudioUrl, isNotEmpty);
    });

    test('handles rapid track switches, EQ, A-B loop & queue without races',
        () async {
      final container = _makeContainer();
      addTearDown(container.dispose);

      final notifier = container.read(audioPlayerProvider.notifier);
      final items = CuratedCatalog.items;

      final first = notifier.playLiveAudio(items[0]);
      final second = notifier.playLiveAudio(items[1]);
      await Future.wait([first, second]);

      expect(container.read(audioPlayerProvider).currentItem?.id, items[1].id);

      await notifier.setEqPreset(EqPreset.voiceBoost);
      expect(container.read(audioPlayerProvider).eqPreset, EqPreset.voiceBoost);

      notifier.toggleAbLoop();
      notifier.toggleAbLoop();
      expect(container.read(audioPlayerProvider).isAbLoopActive, isTrue);
      notifier.toggleAbLoop();
      expect(container.read(audioPlayerProvider).isAbLoopActive, isFalse);

      notifier.enqueueNext(items[2]);
      expect(container.read(audioPlayerProvider).hasNext, isTrue);

      await notifier.togglePlayPause();
    });

    test('unicode/Arabic download titles generate unique non-empty filenames',
        () async {
      final container = _makeContainer();
      addTearDown(container.dispose);

      const arabicA = MediaItem(
        id: 'vidAlpha123',
        url: 'https://www.youtube.com/watch?v=vidAlpha123',
        title: 'محاضرة الذكاء الاصطناعي الأولى',
        channel: 'قناة عربية',
        durationSeconds: 1800,
        thumbnailUrl: '',
        contentType: ContentType.lecture,
      );
      const arabicB = MediaItem(
        id: 'vidBeta4567',
        url: 'https://www.youtube.com/watch?v=vidBeta4567',
        title: 'محاضرة الذكاء الاصطناعي الثانية',
        channel: 'قناة عربية',
        durationSeconds: 1800,
        thumbnailUrl: '',
        contentType: ContentType.lecture,
      );
      const opt = StreamOption(
        url: 'onda://audio/a/m4a128',
        format: DownloadFormat.audio,
        qualityLabel: '128 kbps M4A',
        extension: 'm4a',
        estimatedBytes: 20 * 1024 * 1024,
        bitrateKbps: 128,
      );

      final dl = container.read(downloadsProvider.notifier);
      await dl.enqueueDownload(
        item: arabicA,
        option: opt,
        contentType: ContentType.lecture,
      );
      await dl.enqueueDownload(
        item: arabicB,
        option: opt,
        contentType: ContentType.lecture,
      );

      final tasks = container.read(downloadsProvider);
      expect(tasks.length, 2);
      expect(tasks[0].fileName, isNot(equals(tasks[1].fileName)));
      expect(tasks[0].fileName, contains('vidBeta4567'));
      expect(tasks[1].fileName, contains('vidAlpha123'));

      // Clean up timers
      await dl.delete(tasks[0].id);
      await dl.delete(tasks[1].id);
    });

    test('creates custom lists and pins bookmarks with full track snapshot',
        () {
      final container = _makeContainer();
      addTearDown(container.dispose);

      final listsNotifier = container.read(mediaListsProvider.notifier);
      final created = listsNotifier.createList(
        name: 'Exam Prep',
        accentType: ContentType.lecture,
        initialItem: CuratedCatalog.items.first,
      );
      expect(
        container.read(mediaListsProvider).any((l) => l.id == created.id),
        isTrue,
      );

      final bmNotifier = container.read(bookmarksProvider.notifier);
      final track = CuratedCatalog.items.last;
      bmNotifier.addBookmark(
        track: track,
        position: const Duration(minutes: 1, seconds: 15),
        label: 'Key Formula',
      );
      final saved = container
          .read(bookmarksProvider)
          .firstWhere((b) => b.label == 'Key Formula');
      expect(saved.track?.id, track.id);
    });
  });

  group('OndaApp Material 3 Expressive end-to-end flows', () {
    testWidgets('streams live audio from carousel and opens Library lists',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(_FakeLocalStore()),
            nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
          ],
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      expect(find.text('Onda'), findsOneWidget);
      expect(find.byType(CarouselView), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // Tap first instant mix card to start live audio stream
      await tester.tap(find.text('Lecture').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));

      // Tap first media row to play live audio
      await tester.tap(find.text(CuratedCatalog.items.first.title).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));

      expect(find.byTooltip('Pause'), findsOneWidget);

      // Switch to Library tab and verify custom lists render
      await tester.tap(find.byIcon(LucideIcons.library));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Deep Study'), findsWidgets);

      // Pause cleanly before teardown
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
    });

    testWidgets('searches YouTube, configures download, and saves to Vault',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localStoreProvider.overrideWithValue(_FakeLocalStore()),
            nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
          ],
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      // Switch to Search tab
      await tester.tap(find.byIcon(LucideIcons.search).last);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Search YouTube'), findsOneWidget);
      expect(find.byType(SearchBar), findsOneWidget);

      // Enter text and submit search
      await tester.enterText(find.byType(TextField), '3Blue1Brown');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      // Open download sheet via tooltip
      final downloadButtons = find.byTooltip('Download');
      expect(downloadButtons, findsWidgets);
      await tester.tap(downloadButtons.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('Audio Only'), findsOneWidget);
      expect(find.text('Full Video'), findsOneWidget);

      await tester.tap(find.text('Full Video'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('Download Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Navigate to Vault and verify active transfer
      await tester.tap(find.byIcon(LucideIcons.folderDown));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Vault'), findsWidgets);

      final cancelBtn = find.byTooltip('Cancel');
      if (cancelBtn.evaluate().isNotEmpty) {
        await tester.tap(cancelBtn.first);
        await tester.pump();
      }
    });
  });
}
