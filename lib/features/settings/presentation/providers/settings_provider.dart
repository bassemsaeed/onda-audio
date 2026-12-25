import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../media/domain/media_models.dart';
import '../../../media/domain/subtitle_models.dart';
import '../../../media/presentation/providers/media_providers.dart';
import '../../domain/app_settings.dart';

/// Persisted AppSettings notifier synced live to Kotlin downloader, Data Saver,
/// Media3 EQ, and automatic external JSON v2 backup mirror.
class SettingsNotifier extends Notifier<AppSettings> {
  Timer? _autoBackupTimer;

  @override
  AppSettings build() {
    ref.onDispose(() {
      _autoBackupTimer?.cancel();
      _autoBackupTimer = null;
    });
    _hydrate();
    return const AppSettings();
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadSettings();
    if (!ref.mounted || saved == null) return;
    state = saved;
    await _syncNative(saved);
  }

  Future<void> _syncNative(AppSettings next) async {
    final bridge = ref.read(nativeBridgeProvider);
    await bridge.configureStorage(
      rootPath: next.customDownloadPath,
      useSubfolders: next.autoSubfolders,
    );
    await bridge.configureDataSaver(
      dataSaverEnabled: next.dataSaverEnabled,
      streamCacheMb: next.streamCacheMb,
      mlKitWifiOnly: next.mlKitWifiOnly,
    );
    await bridge.setEqPreset(next.defaultEqPreset);
    await bridge.setPreampDb(next.preampDb);
  }

  Future<void> _update(AppSettings next) async {
    state = next;
    await ref.read(localStoreProvider).saveSettings(next);
    await _syncNative(next);
    scheduleAutoBackup();
  }

  /// Debounced external JSON backup mirror written to
  /// `<downloadDir>/backups/onda_auto_backup.json` so user data survives
  /// uninstall/reinstall across ephemeral CI debug-signed APK updates.
  void scheduleAutoBackup() {
    if (!state.autoBackupEnabled) return;
    _autoBackupTimer?.cancel();
    _autoBackupTimer = Timer(const Duration(seconds: 2), () async {
      if (!ref.mounted || !state.autoBackupEnabled) return;
      try {
        final hasMeaningfulData = ref.read(mediaListsProvider).isNotEmpty ||
            ref.read(bookmarksProvider).isNotEmpty ||
            ref.read(watchHistoryProvider).isNotEmpty ||
            ref.read(followedChannelsProvider).isNotEmpty ||
            ref.read(downloadsProvider).isNotEmpty;
        if (!hasMeaningfulData) return;
        final json = await buildBackupJsonAsync();
        if (!ref.mounted) return;
        await ref.read(nativeBridgeProvider).writeAutoBackup(json);
      } catch (_) {}
    });
  }

  Future<void> writeAutoBackupNow() async {
    final json = await buildBackupJsonAsync();
    if (!ref.mounted) return;
    await ref.read(nativeBridgeProvider).writeAutoBackup(json);
  }

  Future<bool> hasAutoBackupOnDisk() async {
    final raw = await ref.read(nativeBridgeProvider).readAutoBackup();
    return raw != null && raw.trim().startsWith('{');
  }

  Future<int?> restoreLatestAutoBackup() async {
    final raw = await ref.read(nativeBridgeProvider).readAutoBackup();
    if (raw == null || raw.trim().isEmpty) return null;
    return restoreFromBackupJson(raw);
  }

  bool isFreshInstallEmpty() {
    return ref.read(mediaListsProvider).isEmpty &&
        ref.read(bookmarksProvider).isEmpty &&
        ref.read(watchHistoryProvider).isEmpty &&
        ref.read(followedChannelsProvider).isEmpty &&
        ref.read(downloadsProvider).isEmpty;
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      _update(state.copyWith(themeMode: mode));

  Future<void> setAccent(OndaAccent accent) =>
      _update(state.copyWith(accent: accent));

  Future<void> setAmoledBlack(bool value) =>
      _update(state.copyWith(amoledBlack: value));

  Future<void> setDownloadPath(String? path) => _update(
        path == null || path.trim().isEmpty
            ? state.copyWith(clearCustomDownloadPath: true)
            : state.copyWith(customDownloadPath: path.trim()),
      );

  Future<void> setAutoSubfolders(bool value) =>
      _update(state.copyWith(autoSubfolders: value));

  Future<void> setDefaultDownloadFormat(DownloadFormat format) =>
      _update(state.copyWith(defaultDownloadFormat: format));

  Future<void> setDefaultAudioQuality(AudioQualityPref q) =>
      _update(state.copyWith(defaultAudioQuality: q));

  Future<void> setDefaultVideoQuality(VideoQualityPref q) =>
      _update(state.copyWith(defaultVideoQuality: q));

  Future<void> setDefaultSpeed(double speed) async {
    await _update(state.copyWith(defaultSpeed: speed));
    await ref.read(audioPlayerProvider.notifier).setSpeed(speed);
  }

  Future<void> setDefaultEqPreset(EqPreset preset) async {
    await _update(state.copyWith(defaultEqPreset: preset));
    await ref.read(audioPlayerProvider.notifier).setEqPreset(preset);
  }

  Future<void> setPreampDb(int db) async {
    final safe = db.clamp(0, 9);
    await _update(state.copyWith(preampDb: safe));
    await ref.read(audioPlayerProvider.notifier).setPreampDb(safe);
  }

  Future<void> setAutoResume(bool value) =>
      _update(state.copyWith(autoResume: value));

  Future<void> setAutoPlayNext(bool value) =>
      _update(state.copyWith(autoPlayNext: value));

  Future<void> setDataSaverEnabled(bool value) =>
      _update(state.copyWith(dataSaverEnabled: value));

  Future<void> setStreamCacheMb(int mb) =>
      _update(state.copyWith(streamCacheMb: mb));

  Future<void> setSubtitleTargetLang(String code) =>
      _update(state.copyWith(subtitleTargetLang: code));

  Future<void> setSubtitleDisplayMode(SubtitleDisplayMode mode) =>
      _update(state.copyWith(subtitleDisplayMode: mode));

  Future<void> setAutoFetchSubtitles(bool value) =>
      _update(state.copyWith(autoFetchSubtitles: value));

  Future<void> setMlKitWifiOnly(bool value) =>
      _update(state.copyWith(mlKitWifiOnly: value));

  Future<void> setVideoWifiQuality(VideoQualityPref q) =>
      _update(state.copyWith(videoWifiQuality: q));

  Future<void> setVideoCellularQuality(VideoQualityPref q) =>
      _update(state.copyWith(videoCellularQuality: q));

  Future<void> setVideoPreferCodec(String codec) =>
      _update(state.copyWith(videoPreferCodec: codec));

  Future<void> setVideoSkipSeconds(int seconds) =>
      _update(state.copyWith(videoSkipSeconds: seconds.clamp(5, 60)));

  Future<void> setSubtitleFontSize(double size) =>
      _update(state.copyWith(subtitleFontSize: size.clamp(12.0, 28.0)));

  Future<void> setSubtitleBgOpacity(double opacity) =>
      _update(state.copyWith(subtitleBgOpacity: opacity.clamp(0.0, 1.0)));

  Future<void> setWifiOnlyAutoRetry(bool value) =>
      _update(state.copyWith(wifiOnlyAutoRetry: value));

  Future<void> setAutoBackupEnabled(bool value) =>
      _update(state.copyWith(autoBackupEnabled: value));

  Future<void> setSponsorBlockMode(String category, String mode) {
    final nextMap = Map<String, String>.from(state.sponsorBlockCategories);
    if (mode == 'off' || mode == 'prompt' || mode == 'autoSkip') {
      nextMap[category] = mode;
    }
    return _update(
      state.copyWith(sponsorBlockCategories: Map.unmodifiable(nextMap)),
    );
  }

  Future<void> replaceAll(AppSettings settings) => _update(settings);

  /// Synchronous Schema v2 backup serializer (lists, bookmarks+notes, history,
  /// followed channels, recent searches, downloads, settings).
  String buildBackupJson({
    Map<String, int>? resumePositions,
    PlaybackSession? sessionState,
  }) {
    final allDownloads = ref.read(downloadsProvider);
    final payload = <String, dynamic>{
      'app': 'onda',
      'schemaVersion': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': state.toJson(),
      'lists': ref
          .read(mediaListsProvider)
          .map((l) => l.toJson())
          .toList(growable: false),
      'bookmarks': ref
          .read(bookmarksProvider)
          .map((b) => b.toJson())
          .toList(growable: false),
      'history': ref
          .read(watchHistoryProvider)
          .map((h) => h.toJson())
          .toList(growable: false),
      'followedChannels': ref
          .read(followedChannelsProvider)
          .map((ch) => ch.toJson())
          .toList(growable: false),
      'recentSearches': ref.read(recentSearchesProvider),
      'downloads': allDownloads.map((t) => t.toJson()).toList(growable: false),
      'completedDownloads': allDownloads
          .map((t) => t.toCompletedJson())
          .whereType<Map<String, dynamic>>()
          .toList(growable: false),
      'pendingDownloads': allDownloads
          .where((t) => t.status is! DownloadCompleted)
          .map((t) => t.toJson())
          .toList(growable: false),
      'resumePositions': ?resumePositions,
      if (sessionState != null) 'sessionState': sessionState.toJson(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Complete Schema v2 backup including persisted resumePositions & sessionState.
  Future<String> buildBackupJsonAsync() async {
    final store = ref.read(localStoreProvider);
    final resume = await store.loadResumePositions();
    final session = await store.loadSession();
    return buildBackupJson(resumePositions: resume, sessionState: session);
  }

  /// Restores Schema v1 or v2 JSON backups cleanly (non-destructive merge for lists/history/channels/downloads).
  /// Returns the count of imported lists.
  Future<int> restoreFromBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid Onda backup file.');
    }

    var importedListsCount = 0;
    final rawLists = decoded['lists'];
    if (rawLists is List<dynamic>) {
      final parsedLists = rawLists
          .whereType<Map<String, dynamic>>()
          .map(MediaList.fromJson)
          .toList(growable: false);
      importedListsCount = parsedLists.length;
      ref.read(mediaListsProvider.notifier).mergeLists(parsedLists);
    }

    final rawBookmarks = decoded['bookmarks'];
    if (rawBookmarks is List<dynamic>) {
      final parsedBookmarks = rawBookmarks
          .whereType<Map<String, dynamic>>()
          .map(AudioBookmark.fromJson)
          .toList(growable: false);
      ref.read(bookmarksProvider.notifier).mergeBookmarks(parsedBookmarks);
    }

    final rawHistory = decoded['history'];
    if (rawHistory is List<dynamic>) {
      final parsedHistory = rawHistory
          .whereType<Map<String, dynamic>>()
          .map(HistoryEntry.fromJson)
          .whereType<HistoryEntry>()
          .toList(growable: false);
      ref.read(watchHistoryProvider.notifier).mergeHistory(parsedHistory);
    }

    final rawChannels = decoded['followedChannels'];
    if (rawChannels is List<dynamic>) {
      final parsedChannels = rawChannels
          .whereType<Map<String, dynamic>>()
          .map(ChannelItem.fromJson)
          .whereType<ChannelItem>()
          .toList(growable: false);
      ref.read(followedChannelsProvider.notifier).mergeChannels(parsedChannels);
    }

    final rawRecent = decoded['recentSearches'];
    if (rawRecent is List<dynamic>) {
      final terms = rawRecent.whereType<String>().toList(growable: false);
      ref.read(recentSearchesProvider.notifier).mergeTerms(terms);
    }

    // Restore downloads (v2 'downloads' or legacy 'completedDownloads'/'pendingDownloads')
    final parsedDownloads = <DownloadTask>[];
    final rawAllDownloads = decoded['downloads'];
    if (rawAllDownloads is List<dynamic>) {
      parsedDownloads.addAll(
        rawAllDownloads
            .whereType<Map<String, dynamic>>()
            .map(DownloadTask.fromJson)
            .whereType<DownloadTask>(),
      );
    } else {
      final rawCompleted = decoded['completedDownloads'];
      if (rawCompleted is List<dynamic>) {
        parsedDownloads.addAll(
          rawCompleted
              .whereType<Map<String, dynamic>>()
              .map(DownloadTask.fromCompletedJson)
              .whereType<DownloadTask>(),
        );
      }
      final rawPending = decoded['pendingDownloads'];
      if (rawPending is List<dynamic>) {
        parsedDownloads.addAll(
          rawPending
              .whereType<Map<String, dynamic>>()
              .map(DownloadTask.fromJson)
              .whereType<DownloadTask>(),
        );
      }
    }
    if (parsedDownloads.isNotEmpty) {
      ref.read(downloadsProvider.notifier).mergeRestoredDownloads(parsedDownloads);
    }

    // Restore resume positions
    final rawResume = decoded['resumePositions'];
    if (rawResume is Map<String, dynamic>) {
      final store = ref.read(localStoreProvider);
      final current = await store.loadResumePositions();
      final merged = Map<String, int>.from(current);
      rawResume.forEach((k, v) {
        final sec = (v as num?)?.toInt();
        if (sec != null && sec > 0) merged.putIfAbsent(k, () => sec);
      });
      await store.saveResumePositions(merged);
    }

    // Restore session paused if player is currently idle
    final rawSession = decoded['sessionState'];
    if (rawSession is Map<String, dynamic>) {
      final session = PlaybackSession.fromJson(rawSession);
      if (session != null) {
        ref.read(audioPlayerProvider.notifier).restoreSessionSnapshot(session);
      }
    }

    final rawSettings = decoded['settings'];
    if (rawSettings is Map<String, dynamic>) {
      await replaceAll(AppSettings.fromJson(rawSettings));
    }

    return importedListsCount;
  }

  Future<void> resetAllAppData() async {
    _autoBackupTimer?.cancel();
    await ref.read(localStoreProvider).clearAll();
    ref.read(mediaListsProvider.notifier).replaceAll(const []);
    ref.read(bookmarksProvider.notifier).replaceAll(const []);
    ref.read(watchHistoryProvider.notifier).clearAll();
    ref.read(followedChannelsProvider.notifier).clearAll();
    ref.read(recentSearchesProvider.notifier).clearAll();
    state = const AppSettings();
    await _syncNative(state);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

final storageTelemetryProvider = FutureProvider<StorageTelemetry>((ref) async {
  ref.watch(settingsProvider.select((s) => s.customDownloadPath));
  ref.watch(settingsProvider.select((s) => s.autoSubfolders));
  ref.watch(settingsProvider.select((s) => s.streamCacheMb));
  final raw = await ref.watch(nativeBridgeProvider).getStorageInfo();
  if (raw == null) return StorageTelemetry.empty;
  return StorageTelemetry(
    downloadPath: (raw['downloadPath'] as String?) ?? 'Downloads/Onda',
    cacheBytes: (raw['cacheBytes'] as num?)?.toInt() ?? 0,
    streamCacheBytes: (raw['streamCacheBytes'] as num?)?.toInt() ?? 0,
    downloadsBytes: (raw['downloadsBytes'] as num?)?.toInt() ?? 0,
    freeBytes: (raw['freeBytes'] as num?)?.toInt() ?? 0,
  );
});

final presetPathsProvider = FutureProvider<Map<String, String>>((ref) {
  return ref.watch(nativeBridgeProvider).getPresetPaths();
});
