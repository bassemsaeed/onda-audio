import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../media/domain/media_models.dart';
import '../../../media/domain/subtitle_models.dart';
import '../../../media/presentation/providers/media_providers.dart';
import '../../domain/app_settings.dart';

/// Persisted AppSettings notifier synced live to Kotlin downloader, Data Saver & Media3 EQ.
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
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

  Future<void> replaceAll(AppSettings settings) => _update(settings);

  /// Serializes all Lists, Bookmarks, History, Followed Channels, Recent Searches & Settings to JSON.
  String buildBackupJson() {
    final payload = <String, dynamic>{
      'app': 'onda',
      'schemaVersion': 1,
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
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Restores Lists, Bookmarks, History, Followed Channels, Recent Searches & Settings from a JSON backup.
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

    final rawSettings = decoded['settings'];
    if (rawSettings is Map<String, dynamic>) {
      await replaceAll(AppSettings.fromJson(rawSettings));
    }

    return importedListsCount;
  }

  Future<void> resetAllAppData() async {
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
  // Re-fetch when download path, subfolder or cache size setting changes.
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
