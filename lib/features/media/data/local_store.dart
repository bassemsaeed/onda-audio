import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../settings/domain/app_settings.dart';
import '../domain/media_models.dart';

/// Lightweight, atomic JSON store for persisting user Lists, Bookmarks,
/// Recent Searches, Resume Positions, and completed Vault downloads.
class OndaLocalStore {
  OndaLocalStore();

  static const _fileName = 'onda_state_v1.json';
  Map<String, dynamic> _cache = {};
  bool _loaded = false;
  Future<void>? _writeChain;

  Future<File?> _resolveFile() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return File('${dir.path}/$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = await _resolveFile();
      if (file == null || !await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cache = decoded;
      }
    } catch (e) {
      debugPrint('OndaLocalStore load skipped: $e');
      _cache = {};
    }
  }

  Future<void> _persist(String key, dynamic value) {
    _cache[key] = value;
    // Serialize writes so concurrent mutations never race or truncate the file.
    final next = (_writeChain ?? Future<void>.value()).then((_) async {
      try {
        final file = await _resolveFile();
        if (file == null) return;
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(jsonEncode(_cache), flush: true);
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

  Future<List<DownloadTask>?> loadCompletedDownloads() async {
    await ensureLoaded();
    final raw = _cache['completedDownloads'];
    if (raw is! List<dynamic>) return null;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(DownloadTask.fromCompletedJson)
        .whereType<DownloadTask>()
        .toList(growable: false);
  }

  Future<void> saveCompletedDownloads(List<DownloadTask> tasks) {
    final serialized = tasks
        .map((t) => t.toCompletedJson())
        .whereType<Map<String, dynamic>>()
        .toList(growable: false);
    return _persist('completedDownloads', serialized);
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
    _cache = {};
    final next = (_writeChain ?? Future<void>.value()).then((_) async {
      try {
        final file = await _resolveFile();
        if (file != null && await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint('OndaLocalStore clearAll skipped: $e');
      }
    });
    _writeChain = next;
    await next;
  }
}
