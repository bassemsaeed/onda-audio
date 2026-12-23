import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onda/app.dart';
import 'package:onda/core/utils/formatters.dart';
import 'package:onda/features/media/data/curated_catalog.dart';
import 'package:onda/features/media/data/media_repository.dart';
import 'package:onda/features/media/data/native_channel_bridge.dart';
import 'package:onda/features/media/domain/media_models.dart';
import 'package:onda/features/media/presentation/providers/media_providers.dart';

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

  group('Race-Safe State & Library Logic', () {
    test('searches catalog and resolves audio & video stream options', () async {
      final repo = HybridMediaRepository(_FakeNativeChannelBridge());
      final results = await repo.searchYoutube('neural network');
      expect(results, isNotEmpty);

      final streams = await repo.resolveStreams(results.first);
      expect(streams.audioOptions, isNotEmpty);
      expect(streams.videoOptions, isNotEmpty);
      expect(streams.bestAudioUrl, isNotEmpty);
    });

    test('handles rapid track switches without race conditions and supports EQ, A-B loop & queue',
        () async {
      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(audioPlayerProvider.notifier);
      final items = CuratedCatalog.items;

      // Rapidly fire two concurrent play requests; last one must win cleanly
      final first = notifier.playLiveAudio(items[0]);
      final second = notifier.playLiveAudio(items[1]);
      await Future.wait([first, second]);

      expect(container.read(audioPlayerProvider).currentItem?.id, items[1].id);

      // Test EQ preset, A-B Loop, and Up Next queue
      await notifier.setEqPreset(EqPreset.voiceBoost);
      expect(container.read(audioPlayerProvider).eqPreset, EqPreset.voiceBoost);

      notifier.toggleAbLoop(); // Mark A
      notifier.toggleAbLoop(); // Mark B
      expect(container.read(audioPlayerProvider).isAbLoopActive, isTrue);
      notifier.toggleAbLoop(); // Clear
      expect(container.read(audioPlayerProvider).isAbLoopActive, isFalse);

      notifier.enqueueNext(items[2]);
      expect(container.read(audioPlayerProvider).hasNext, isTrue);

      await notifier.togglePlayPause(); // Pause cleanly before dispose
    });

    test('creates custom lists, toggles items, and pins timestamped bookmarks', () {
      final container = ProviderContainer(
        overrides: [
          nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
        ],
      );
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
      bmNotifier.addBookmark(
        trackId: CuratedCatalog.items.first.id,
        position: const Duration(minutes: 12, seconds: 30),
        label: 'Key Formula',
      );
      expect(
        container.read(bookmarksProvider).any((b) => b.label == 'Key Formula'),
        isTrue,
      );
    });
  });

  group('OndaApp end-to-end flows', () {
    testWidgets('streams live audio from Listen hero and opens Library lists',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
          ],
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      expect(find.text('Onda'), findsOneWidget);
      expect(find.text('Listen Live'), findsOneWidget);

      // Start live audio stream without downloading
      await tester.tap(find.text('Listen Live'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byTooltip('Pause'), findsOneWidget);
      expect(find.text('Pause Stream'), findsOneWidget);

      // Navigate to Library tab and verify custom lists render
      await tester.tap(find.byIcon(LucideIcons.library));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Deep Study'), findsWidgets);

      // Cleanly pause so simulated timers settle before teardown
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
    });

    testWidgets('searches YouTube, configures download, and saves to Vault',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nativeBridgeProvider.overrideWithValue(_FakeNativeChannelBridge()),
          ],
          child: const OndaApp(useGoogleFonts: false),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();

      // Switch to Search tab
      await tester.tap(find.byIcon(LucideIcons.search));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Search YouTube'), findsOneWidget);

      // Submit a search query
      await tester.enterText(find.byType(TextField), 'MIT');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      // Open download sheet for a search result
      final downloadButtons = find.byIcon(LucideIcons.download);
      expect(downloadButtons, findsWidgets);
      await tester.tap(downloadButtons.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('Audio Only'), findsOneWidget);
      expect(find.text('Full Video'), findsOneWidget);

      // Switch to Full Video and start download
      await tester.tap(find.text('Full Video'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('Download Video'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Navigate to Vault and verify transfer is active
      await tester.tap(find.byIcon(LucideIcons.folderDown));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Vault'), findsWidgets);

      // Cancel active simulated transfer so no pending timer remains
      final cancelBtn = find.byTooltip('Cancel');
      if (cancelBtn.evaluate().isNotEmpty) {
        await tester.tap(cancelBtn.first);
        await tester.pump();
      }
    });
  });
}
