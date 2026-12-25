import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../settings/domain/app_settings.dart';
import '../domain/media_models.dart';

/// Atomic, race-condition-free JSON store for persisting user Lists, Bookmarks,
/// Watch History, Recent Searches, Resume Positions, Settings & Vault downloads.
///
/// Critical fixes over v1.4.x:
/// - Uses an actual in-flight `_loadFuture` instead of setting `_loaded = true`
///   before async disk read finished (which previously caused lists to load empty
///   and get overwritten by `saveResumePositions()` when playing a video!).
/// - Always awaits `ensureLoaded()` inside `_persist()` before touching `_cache`.
/// - Keeps an atomic `.bak` backup copy and recovers automatically if primary JSON
///   is ever corrupted or truncated.
class OndaLocalStore {
  OndaLocalStore();

  static const _fileName = 'onda_state_v1.json';
  static const _backupFileName = 'onda_state_v1.json.bak';

  Map<String, dynamic> _cache = {};
  Future<void>? _loadFuture;
  Future<void>? _writeChain;

  Future<File?> _resolveFile([String name = _fileName]) async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return File('${dir.path}/$name');
    } catch (_) {
      return null;
    }
  }

  Future<void> ensureLoaded() {
    return _loadFuture ??= _performLoad();
  }

  Future<void> _performLoad() async {
    final loaded = await _tryReadJson(_fileName) ??
        await _tryReadJson(_backupFileName);
    if (loaded != null) {
      _cache = loaded;
    }
  }

  Future<Map<String, dynamic>?> _tryReadJson(String name) async {
    try {
      final file = await _resolveFile(name);
      if (file == null || !await file.exists()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (e) {
      debugPrint('OndaLocalStore read failed for $name: $e');
      return null;
    }
  }

  Future<void> _persist(String key, dynamic value) async {
    // Guarantee disk state is loaded BEFORE mutating/writing _cache!
    await ensureLoaded();
    _cache[key] = value;
    final snapshot = jsonEncode(_cache);

    // Serialize writes so concurrent mutations never race or truncate the file.
    final next = (_writeChain ?? Future<void>.value()).then((_) async {
      try {
        final file = await _resolveFile(_fileName);
        if (file == null) return;
        final bak = await _resolveFile(_backupFileName);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(snapshot, flush: true);
        if (bak != null && await file.exists()) {
          try {
            await file.copy(bak.path);
          } catch (_) {}
        }
        await tmp.rename(file.path);
      } catch (e) {
        debugPrint('OndaLocalStore save skipped: $e');
      }
    });
    _writeChain = next;
    return next;
  }

  Future<List<MediaList>?> loadLists() async {
    await ensureLoaded();
    final raw = _cache['lists'];
    if (raw is! List<dynamic>) return null;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(MediaList.fromJson)
        .toList(growable: false);
  }

  Future<void> saveLists(List<MediaList> lists) => _persist(
        'lists',
        lists.map((l) => l.toJson()).toList(growable: false),
      );

  Future<List<AudioBookmark>?> loadBookmarks() async {
    await ensureLoaded();
    final raw = _cache['bookmarks'];
    if (raw is! List<dynamic>) return null;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(AudioBookmark.fromJson)
        .toList(growable: false);
  }

  Future<void> saveBookmarks(List<AudioBookmark> bookmarks) => _persist(
        'bookmarks',
        bookmarks.map((b) => b.toJson()).toList(growable: false),
      );

  Future<List<HistoryEntry>?> loadHistory() async {
    await ensureLoaded();
    final raw = _cache['history'];
    if (raw is! List<dynamic>) return null;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(HistoryEntry.fromJson)
        .whereType<HistoryEntry>()
        .toList(growable: false);
  }

  Future<void> saveHistory(List<HistoryEntry> entries) => _persist(
        'history',
        entries.map((h) => h.toJson()).toList(growable: false),
      );

  Future<List<ChannelItem>?> loadFollowedChannels() async {
    await ensureLoaded();
    final raw = _cache['followedChannels'];
    if (raw is! List<dynamic>) return null;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ChannelItem.fromJson)
        .whereType<ChannelItem>()
        .toList(growable: false);
  }

  Future<void> saveFollowedChannels(List<ChannelItem> channels) => _persist(
        'followedChannels',
        channels.map((ch) => ch.toJson()).toList(growable: false),
      );

  Future<List<String>?> loadRecentSearches() async {
    await ensureLoaded();
    final raw = _cache['recentSearches'];
    if (raw is! List<dynamic>) return null;
    return raw.whereType<String>().toList(growable: false);
  }

  Future<void> saveRecentSearches(List<String> searches) =>
      _persist('recentSearches', searches);

  Future<Map<String, int>> loadResumePositions() async {
    await ensureLoaded();
    final raw = _cache['resumePositions'];
    if (raw is! Map<String, dynamic>) return {};
    return raw.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0));
  }

  Future<void> saveResumePositions(Map<String, int> positions) =>
      _persist('resumePositions', positions);

  Future<List<DownloadTask>?> loadAllDownloads() async {
    await ensureLoaded();
    final raw = _cache['downloads'];
    if (raw is List<dynamic>) {
      return raw
          .whereType<Map<String, dynamic>>()
          .map(DownloadTask.fromJson)
          .whereType<DownloadTask>()
          .toList(growable: false);
    }
    // Seamless migration from v1.6.x 'completedDownloads' key.
    final legacy = _cache['completedDownloads'];
    if (legacy is List<dynamic>) {
      return legacy
          .whereType<Map<String, dynamic>>()
          .map(DownloadTask.fromCompletedJson)
          .whereType<DownloadTask>()
          .toList(growable: false);
    }
    return null;
  }

  Future<void> saveAllDownloads(List<DownloadTask> tasks) {
    final serialized = tasks.map((t) => t.toJson()).toList(growable: false);
    return _persist('downloads', serialized);
  }

  Future<List<DownloadTask>?> loadCompletedDownloads() => loadAllDownloads();

  Future<void> saveCompletedDownloads(List<DownloadTask> tasks) =>
      saveAllDownloads(tasks);

  Future<PlaybackSession?> loadSession() async {
    await ensureLoaded();
    final raw = _cache['sessionState'];
    if (raw is! Map<String, dynamic>) return null;
    return PlaybackSession.fromJson(raw);
  }

  Future<void> saveSession(PlaybackSession? session) =>
      _persist('sessionState', session?.toJson());

  Future<Map<String, dynamic>> getFullSnapshot() async {
    await ensureLoaded();
    return Map<String, dynamic>.from(_cache);
  }

  Future<AppSettings?> loadSettings() async {
    await ensureLoaded();
    final raw = _cache['settings'];
    if (raw is! Map<String, dynamic>) return null;
    return AppSettings.fromJson(raw);
  }

  Future<void> saveSettings(AppSettings settings) =>
      _persist('settings', settings.toJson());

  Future<void> clearAll() async {
    await ensureLoaded();
    _cache = {};
    final next = (_writeChain ?? Future<void>.value()).then((_) async {
      try {
        final file = await _resolveFile(_fileName);
        if (file != null && await file.exists()) {
          await file.delete();
        }
        final bak = await _resolveFile(_backupFileName);
        if (bak != null && await bak.exists()) {
          await bak.delete();
        }
      } catch (e) {
        debugPrint('OndaLocalStore clearAll skipped: $e');
      }
    });
    _writeChain = next;
    await next;
  }
}
