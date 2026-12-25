import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local_store.dart';
import '../../data/media_repository.dart';
import '../../data/native_channel_bridge.dart';
import '../../domain/media_models.dart';
import '../../../settings/domain/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import 'inline_video_provider.dart';

// ---------------------------------------------------------------------------
// Core Dependency Providers
// ---------------------------------------------------------------------------

final localStoreProvider = Provider<OndaLocalStore>((ref) {
  return OndaLocalStore();
});

final nativeBridgeProvider = Provider<NativeChannelBridge>((ref) {
  return NativeChannelBridge();
});

final mediaRepositoryProvider = Provider<MediaRepository>((ref) {
  return NativeMediaRepository(ref.watch(nativeBridgeProvider));
});

final nativeEngineInfoProvider = FutureProvider<NativeEngineInfo>((ref) {
  return ref.watch(mediaRepositoryProvider).getEngineInfo();
});

// ---------------------------------------------------------------------------
// Navigation Shell Tab Provider (0: Listen, 1: Search, 2: Library, 3: Vault)
// ---------------------------------------------------------------------------

class ActiveTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) => state = index.clamp(0, 3);
}

final activeTabProvider = NotifierProvider<ActiveTabNotifier, int>(
  ActiveTabNotifier.new,
);

// ---------------------------------------------------------------------------
// Listen / Live YouTube Discovery Feed
// ---------------------------------------------------------------------------

class DiscoveryCategoryNotifier extends Notifier<ContentType?> {
  @override
  ContentType? build() => null;

  void select(ContentType? type) => state = type;
}

final discoveryCategoryProvider =
    NotifierProvider<DiscoveryCategoryNotifier, ContentType?>(
  DiscoveryCategoryNotifier.new,
);

class DiscoveryFeedNotifier extends AsyncNotifier<List<MediaItem>> {
  int _seq = 0;

  @override
  Future<List<MediaItem>> build() async {
    final seq = ++_seq;
    final filter = ref.watch(discoveryCategoryProvider);
    final repo = ref.watch(mediaRepositoryProvider);
    final result = await repo.fetchDiscovery(filter: filter);
    if (seq != _seq || !ref.mounted) return const [];
    return result;
  }

  Future<void> refresh() async {
    final seq = ++_seq;
    state = const AsyncLoading();
    final filter = ref.read(discoveryCategoryProvider);
    final repo = ref.read(mediaRepositoryProvider);
    final result =
        await AsyncValue.guard(() => repo.fetchDiscovery(filter: filter));
    if (seq != _seq || !ref.mounted) return;
    state = result;
  }
}

final discoveryFeedProvider =
    AsyncNotifierProvider<DiscoveryFeedNotifier, List<MediaItem>>(
  DiscoveryFeedNotifier.new,
);

// ---------------------------------------------------------------------------
// YouTube Search State: Videos & Channels (Zero Hardcoded Suggestions)
// ---------------------------------------------------------------------------

class SearchModeNotifier extends Notifier<SearchMode> {
  @override
  SearchMode build() => SearchMode.videos;

  void select(SearchMode mode) => state = mode;
}

final searchModeProvider = NotifierProvider<SearchModeNotifier, SearchMode>(
  SearchModeNotifier.new,
);

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
  void clear() => state = '';
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

class SearchFilterNotifier extends Notifier<ContentType?> {
  @override
  ContentType? build() => null;

  void select(ContentType? type) => state = type;
}

final searchFilterProvider =
    NotifierProvider<SearchFilterNotifier, ContentType?>(
  SearchFilterNotifier.new,
);

class RecentSearchesNotifier extends Notifier<List<String>> {
  @override
  List<String> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadRecentSearches();
    if (!ref.mounted || saved == null) return;
    if (state.isEmpty) {
      state = saved;
    } else {
      final seen = <String>{};
      final merged = <String>[];
      for (final term in [...state, ...saved]) {
        final key = term.trim().toLowerCase();
        if (key.isEmpty || !seen.add(key)) continue;
        merged.add(term.trim());
      }
      state = merged.take(10).toList(growable: false);
      ref.read(localStoreProvider).saveRecentSearches(state);
    }
  }

  void add(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final next = [
      trimmed,
      ...state.where((q) => q.toLowerCase() != trimmed.toLowerCase()),
    ].take(10).toList(growable: false);
    state = next;
    ref.read(localStoreProvider).saveRecentSearches(next);
  }

  void remove(String query) {
    final next = state.where((q) => q != query).toList(growable: false);
    state = next;
    ref.read(localStoreProvider).saveRecentSearches(next);
  }

  void clearAll() {
    state = const [];
    ref.read(localStoreProvider).saveRecentSearches(const []);
  }

  void mergeTerms(List<String> incoming) {
    final seen = <String>{};
    final merged = <String>[];
    for (final term in [...state, ...incoming]) {
      final key = term.trim().toLowerCase();
      if (key.isEmpty || !seen.add(key)) continue;
      merged.add(term.trim());
    }
    state = merged.take(10).toList(growable: false);
    ref.read(localStoreProvider).saveRecentSearches(state);
  }
}

final recentSearchesProvider =
    NotifierProvider<RecentSearchesNotifier, List<String>>(
  RecentSearchesNotifier.new,
);

class SearchResultsNotifier extends AsyncNotifier<List<MediaItem>> {
  int _requestSeq = 0;

  @override
  Future<List<MediaItem>> build() async {
    final seq = ++_requestSeq;
    final mode = ref.watch(searchModeProvider);
    final query = ref.watch(searchQueryProvider).trim();
    final filter = ref.watch(searchFilterProvider);
    if (query.isEmpty || mode != SearchMode.videos) return const [];
    final repo = ref.watch(mediaRepositoryProvider);
    final results = await repo.searchYoutube(query, filter: filter);
    if (seq != _requestSeq || !ref.mounted) return const [];
    return results;
  }

  Future<void> retry() async {
    final query = ref.read(searchQueryProvider).trim();
    if (query.isEmpty) return;
    final seq = ++_requestSeq;
    state = const AsyncLoading();
    final filter = ref.read(searchFilterProvider);
    final repo = ref.read(mediaRepositoryProvider);
    final next = await AsyncValue.guard(
      () => repo.searchYoutube(query, filter: filter),
    );
    if (seq != _requestSeq || !ref.mounted) return;
    state = next;
  }
}

final searchResultsProvider =
    AsyncNotifierProvider<SearchResultsNotifier, List<MediaItem>>(
  SearchResultsNotifier.new,
);

class ChannelSearchResultsNotifier extends AsyncNotifier<List<ChannelItem>> {
  int _requestSeq = 0;

  @override
  Future<List<ChannelItem>> build() async {
    final seq = ++_requestSeq;
    final mode = ref.watch(searchModeProvider);
    final query = ref.watch(searchQueryProvider).trim();
    if (query.isEmpty || mode != SearchMode.channels) return const [];
    final repo = ref.watch(mediaRepositoryProvider);
    final results = await repo.searchChannels(query);
    if (seq != _requestSeq || !ref.mounted) return const [];
    return results;
  }

  Future<void> retry() async {
    final query = ref.read(searchQueryProvider).trim();
    if (query.isEmpty) return;
    final seq = ++_requestSeq;
    state = const AsyncLoading();
    final repo = ref.read(mediaRepositoryProvider);
    final next = await AsyncValue.guard(() => repo.searchChannels(query));
    if (seq != _requestSeq || !ref.mounted) return;
    state = next;
  }
}

final channelSearchResultsProvider =
    AsyncNotifierProvider<ChannelSearchResultsNotifier, List<ChannelItem>>(
  ChannelSearchResultsNotifier.new,
);

final channelDetailProvider =
    FutureProvider.family<ChannelPageData, String>((ref, channelUrl) {
  return ref.watch(mediaRepositoryProvider).fetchChannelVideos(channelUrl);
});

// ---------------------------------------------------------------------------
// Personal Library: Persisted Custom Lists (Starts Clean & Empty)
// ---------------------------------------------------------------------------

class MediaListsNotifier extends Notifier<List<MediaList>> {
  @override
  List<MediaList> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadLists();
    if (!ref.mounted || saved == null) return;
    if (state.isEmpty) {
      state = saved;
    } else {
      final existingIds = state.map((l) => l.id).toSet();
      state = [
        ...state,
        ...saved.where((l) => !existingIds.contains(l.id)),
      ];
      _save();
    }
  }

  void _save() {
    ref.read(localStoreProvider).saveLists(state);
    ref.read(settingsProvider.notifier).scheduleAutoBackup();
  }

  MediaList createList({
    required String name,
    required ContentType accentType,
    MediaItem? initialItem,
  }) {
    final trimmed = name.trim();
    final list = MediaList(
      id: 'list_${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed.isEmpty ? 'Untitled List' : trimmed,
      accentType: accentType,
      items: initialItem != null ? [initialItem] : const [],
    );
    state = [list, ...state];
    _save();
    return list;
  }

  void restoreList(MediaList list) {
    if (state.any((l) => l.id == list.id)) return;
    state = [list, ...state];
    _save();
  }

  void togglePin(String listId) {
    state = state
        .map((l) => l.id == listId ? l.copyWith(pinned: !l.pinned) : l)
        .toList(growable: false);
    _save();
  }

  void renameList(String listId, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    state = state
        .map((l) => l.id == listId ? l.copyWith(name: trimmed) : l)
        .toList(growable: false);
    _save();
  }

  void deleteList(String listId) {
    state = state.where((l) => l.id != listId).toList(growable: false);
    _save();
  }

  void toggleItemInList(String listId, MediaItem item) {
    state = state.map((l) {
      if (l.id != listId) return l;
      final exists = l.items.any((i) => i.id == item.id);
      final nextItems = exists
          ? l.items.where((i) => i.id != item.id).toList(growable: false)
          : [...l.items, item];
      return l.copyWith(items: nextItems);
    }).toList(growable: false);
    _save();
  }

  void removeItemFromList(String listId, String itemId) {
    state = state.map((l) {
      if (l.id != listId) return l;
      return l.copyWith(
        items: l.items.where((i) => i.id != itemId).toList(growable: false),
      );
    }).toList(growable: false);
    _save();
  }

  void mergeLists(List<MediaList> incoming) {
    final existingIds = state.map((l) => l.id).toSet();
    state = [
      ...state,
      ...incoming.where((l) => !existingIds.contains(l.id)),
    ];
    _save();
  }

  void replaceAll(List<MediaList> next) {
    state = next;
    _save();
  }
}

final mediaListsProvider = NotifierProvider<MediaListsNotifier, List<MediaList>>(
  MediaListsNotifier.new,
);

// ---------------------------------------------------------------------------
// Timestamped Audio Bookmarks (Starts Clean & Empty)
// ---------------------------------------------------------------------------

class BookmarksNotifier extends Notifier<List<AudioBookmark>> {
  @override
  List<AudioBookmark> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadBookmarks();
    if (!ref.mounted || saved == null) return;
    if (state.isEmpty) {
      state = saved;
    } else {
      final existingIds = state.map((b) => b.id).toSet();
      state = [
        ...state,
        ...saved.where((b) => !existingIds.contains(b.id)),
      ];
      _save();
    }
  }

  void _save() {
    ref.read(localStoreProvider).saveBookmarks(state);
    ref.read(settingsProvider.notifier).scheduleAutoBackup();
  }

  void addBookmark({
    required MediaItem track,
    required Duration position,
    String? label,
    String note = '',
  }) {
    final cleanLabel = (label?.trim().isNotEmpty ?? false)
        ? label!.trim()
        : 'Moment ${state.where((b) => b.trackId == track.id).length + 1}';
    final bm = AudioBookmark(
      id: 'bm_${DateTime.now().microsecondsSinceEpoch}',
      trackId: track.id,
      position: position,
      label: cleanLabel,
      note: note.trim(),
      track: track,
    );
    state = [bm, ...state];
    _save();
  }

  void updateBookmarkNote(String id, {String? label, required String note}) {
    final next = state.map((b) {
      if (b.id != id) return b;
      return b.copyWith(
        label: (label != null && label.trim().isNotEmpty)
            ? label.trim()
            : b.label,
        note: note.trim(),
      );
    }).toList(growable: false);
    state = next;
    _save();
  }

  /// Exports all pinned moments and their notes as crisp Markdown.
  String exportBookmarksMarkdown() {
    if (state.isEmpty) return '# Onda Moments\n\n_No saved moments yet._\n';
    final buf = StringBuffer('# Onda Moments\n\n');
    for (final b in state) {
      final secs = b.position.inSeconds;
      final h = secs ~/ 3600;
      final m = (secs % 3600) ~/ 60;
      final s = secs % 60;
      final ts = h > 0
          ? '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}'
          : '$m:${s.toString().padLeft(2, '0')}';
      final title = b.track?.title ?? b.trackId;
      buf.writeln('- **[$ts] ${b.label}** — $title');
      if (b.note.trim().isNotEmpty) {
        buf.writeln('  > ${b.note.trim().replaceAll('\n', '\n  > ')}');
      }
      if (b.track != null && b.track!.url.isNotEmpty) {
        buf.writeln('  ${b.track!.url}&t=${secs}s');
      }
    }
    return buf.toString();
  }

  void deleteBookmark(String id) {
    state = state.where((b) => b.id != id).toList(growable: false);
    _save();
  }

  void mergeBookmarks(List<AudioBookmark> incoming) {
    final existingIds = state.map((b) => b.id).toSet();
    state = [
      ...state,
      ...incoming.where((b) => !existingIds.contains(b.id)),
    ];
    _save();
  }

  void replaceAll(List<AudioBookmark> next) {
    state = next;
    _save();
  }
}

final bookmarksProvider =
    NotifierProvider<BookmarksNotifier, List<AudioBookmark>>(
  BookmarksNotifier.new,
);

// ---------------------------------------------------------------------------
// Watch / Listening History (Persisted, Deduplicated, Max 150)
// ---------------------------------------------------------------------------

class WatchHistoryNotifier extends Notifier<List<HistoryEntry>> {
  static const int _maxEntries = 150;

  @override
  List<HistoryEntry> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadHistory();
    if (!ref.mounted || saved == null) return;
    if (state.isEmpty) {
      state = saved;
    } else {
      final seen = state.map((e) => e.item.id).toSet();
      state = [
        ...state,
        ...saved.where((e) => !seen.contains(e.item.id)),
      ].take(_maxEntries).toList(growable: false);
      _save();
    }
  }

  void _save() => ref.read(localStoreProvider).saveHistory(state);

  void recordPlay(MediaItem item, {int positionSeconds = 0}) {
    final entry = HistoryEntry(
      item: item,
      playedAt: DateTime.now(),
      positionSeconds: positionSeconds,
    );
    state = [
      entry,
      ...state.where((e) => e.item.id != item.id),
    ].take(_maxEntries).toList(growable: false);
    _save();
  }

  void updatePosition(String itemId, int positionSeconds) {
    if (positionSeconds <= 0) return;
    var changed = false;
    final next = state.map((e) {
      if (e.item.id != itemId) return e;
      if (e.positionSeconds == positionSeconds) return e;
      changed = true;
      return e.copyWith(positionSeconds: positionSeconds);
    }).toList(growable: false);
    if (changed) {
      state = next;
      _save();
    }
  }

  void remove(String itemId) {
    state = state.where((e) => e.item.id != itemId).toList(growable: false);
    _save();
  }

  void mergeHistory(List<HistoryEntry> incoming) {
    final byId = <String, HistoryEntry>{};
    for (final e in [...state, ...incoming]) {
      final prev = byId[e.item.id];
      if (prev == null || e.playedAt.isAfter(prev.playedAt)) {
        byId[e.item.id] = e;
      }
    }
    final sorted = byId.values.toList()
      ..sort((a, b) => b.playedAt.compareTo(a.playedAt));
    state = sorted.take(_maxEntries).toList(growable: false);
    _save();
  }

  void clearAll() {
    state = const [];
    _save();
  }
}

final watchHistoryProvider =
    NotifierProvider<WatchHistoryNotifier, List<HistoryEntry>>(
  WatchHistoryNotifier.new,
);

// ---------------------------------------------------------------------------
// Locally Followed YouTube Channels (Zero Login, Persisted & Backed Up)
// ---------------------------------------------------------------------------

class FollowedChannelsNotifier extends Notifier<List<ChannelItem>> {
  @override
  List<ChannelItem> build() {
    _hydrate();
    return const [];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadFollowedChannels();
    if (!ref.mounted || saved == null) return;
    if (state.isEmpty) {
      state = saved;
    } else {
      final seen = state.map((ch) => ch.url).toSet();
      state = [
        ...state,
        ...saved.where((ch) => !seen.contains(ch.url)),
      ];
      _save();
    }
  }

  void _save() {
    ref.read(localStoreProvider).saveFollowedChannels(state);
    ref.read(settingsProvider.notifier).scheduleAutoBackup();
  }

  bool isFollowing(String url) => state.any((ch) => ch.url == url);

  void toggleFollow(ChannelItem channel) {
    if (channel.url.trim().isEmpty) return;
    if (isFollowing(channel.url)) {
      state = state.where((ch) => ch.url != channel.url).toList(growable: false);
    } else {
      state = [channel, ...state];
    }
    _save();
  }

  void unfollow(String url) {
    state = state.where((ch) => ch.url != url).toList(growable: false);
    _save();
  }

  void mergeChannels(List<ChannelItem> incoming) {
    final seen = state.map((ch) => ch.url).toSet();
    state = [
      ...state,
      ...incoming.where((ch) => ch.url.isNotEmpty && seen.add(ch.url)),
    ];
    _save();
  }

  void clearAll() {
    state = const [];
    _save();
  }
}

final followedChannelsProvider =
    NotifierProvider<FollowedChannelsNotifier, List<ChannelItem>>(
  FollowedChannelsNotifier.new,
);

/// Unified latest-uploads feed across all locally followed channels.
/// Uses bounded parallel fetching (3 concurrent) with per-channel error isolation.
final followedFeedProvider = FutureProvider<List<MediaItem>>((ref) async {
  final channels = ref.watch(followedChannelsProvider);
  if (channels.isEmpty) return const [];
  final repo = ref.watch(mediaRepositoryProvider);

  final collected = <MediaItem>[];
  final seenIds = <String>{};
  const batchSize = 3;

  for (var i = 0; i < channels.length; i += batchSize) {
    final slice = channels.skip(i).take(batchSize).toList(growable: false);
    final results = await Future.wait(
      slice.map((ch) async {
        try {
          final page = await repo.fetchChannelVideos(ch.url);
          return page.videos.take(10).toList(growable: false);
        } catch (_) {
          return const <MediaItem>[];
        }
      }),
    );
    for (final list in results) {
      for (final item in list) {
        if (item.id.isNotEmpty && seenIds.add(item.id)) {
          collected.add(item);
        }
      }
    }
    if (!ref.mounted) return const [];
  }

  return collected.take(60).toList(growable: false);
});

/// Extracts a YouTube playlist ID when [raw] is a playlist URL or bare ID.
bool isYoutubePlaylistUrl(String raw) {
  final trimmed = raw.trim();
  if (RegExp(r'^(PL|UU|OLAK5uy_|FL)[A-Za-z0-9_-]{8,}$').hasMatch(trimmed)) {
    return true;
  }
  return RegExp(
    r'https?://(?:www\.|m\.|music\.)?youtube\.com/.*[?&]list=[A-Za-z0-9_-]{8,}',
    caseSensitive: false,
  ).hasMatch(trimmed);
}

/// Returns true when [raw] looks like a YouTube video URL.
bool isYoutubeVideoUrl(String raw) {
  return RegExp(
    r'https?://(?:www\.|m\.|music\.)?(?:youtube\.com/(?:watch\?.*v=|shorts/|live/)|youtu\.be/)[A-Za-z0-9_-]{11}',
    caseSensitive: false,
  ).hasMatch(raw.trim());
}

// ---------------------------------------------------------------------------
// Race-Safe Live Audio Player (Real Media3 Only — Zero Silent Fake Clock)
// ---------------------------------------------------------------------------

class AudioPlayerNotifier extends Notifier<AudioPlayerState> {
  StreamSubscription<Map<Object?, Object?>>? _nativeSub;
  Timer? _sleepTimer;
  int _playSeq = 0;

  final Map<String, Duration> _resumeMemory = {};
  int _lastPersistedSec = -1;

  @override
  AudioPlayerState build() {
    final bridge = ref.watch(nativeBridgeProvider);
    final store = ref.read(localStoreProvider);
    _nativeSub?.cancel();
    _nativeSub = bridge.playerEvents().listen(
          _onNativeEvent,
          onError: (Object _, StackTrace _) {},
        );
    _hydrateResumeMemory();

    ref.onDispose(() {
      _playSeq++;
      if (_resumeMemory.isNotEmpty) {
        store.saveResumePositions(
          _resumeMemory.map((k, v) => MapEntry(k, v.inSeconds)),
        );
      }
      _nativeSub?.cancel();
      _nativeSub = null;
      _sleepTimer?.cancel();
      _sleepTimer = null;
    });

    return const AudioPlayerState();
  }

  Future<void> _hydrateResumeMemory() async {
    final store = ref.read(localStoreProvider);
    final saved = await store.loadResumePositions();
    if (!ref.mounted) return;
    for (final entry in saved.entries) {
      _resumeMemory.putIfAbsent(entry.key, () => Duration(seconds: entry.value));
    }

    // Restore last playback session silently as PAUSED — never auto-plays!
    if (state.currentItem == null) {
      final session = await store.loadSession();
      if (!ref.mounted || state.currentItem != null || session == null) return;
      final item = session.currentItem;
      if (item == null) return;
      final totalDur = Duration(seconds: item.durationSeconds.clamp(0, 359999));
      final pos = totalDur > Duration.zero
          ? _clampDuration(Duration(seconds: session.positionSeconds), totalDur)
          : Duration(seconds: session.positionSeconds);
      state = state.copyWith(
        currentItem: item,
        status: PlaybackStatus.paused,
        position: pos,
        duration: totalDur,
        queue: session.queue,
        queueIndex: session.queueIndex,
        chapters: session.chapters,
      );
    }
  }

  /// Restores a session snapshot (used by Backup v2 restore when player is idle).
  void restoreSessionSnapshot(PlaybackSession session) {
    final item = session.currentItem;
    if (item == null || state.isPlaying) return;
    final totalDur = Duration(seconds: item.durationSeconds.clamp(0, 359999));
    final pos = totalDur > Duration.zero
        ? _clampDuration(Duration(seconds: session.positionSeconds), totalDur)
        : Duration(seconds: session.positionSeconds);
    state = state.copyWith(
      currentItem: item,
      status: PlaybackStatus.paused,
      position: pos,
      duration: totalDur,
      queue: session.queue,
      queueIndex: session.queueIndex,
      chapters: session.chapters,
    );
    ref.read(localStoreProvider).saveSession(session);
  }

  /// Pauses background audio cleanly before inline video starts, preserving
  /// the active item, queue, chapters, speed, and exact timestamp.
  Future<void> pauseForVideoHandoff() async {
    _playSeq++;
    _saveCurrentResumePosition(forcePersist: true);
    if (state.isNativeEngine) {
      await ref.read(nativeBridgeProvider).pauseAudio();
    }
    if (!ref.mounted) return;
    if (state.status == PlaybackStatus.playing ||
        state.status == PlaybackStatus.buffering) {
      state = state.copyWith(status: PlaybackStatus.paused);
    }
  }

  /// Mirrors live inline video or fullscreen video position/duration/status
  /// back into `audioPlayerProvider` without starting audio playback.
  void syncFromVideoHandoff({
    required Duration position,
    Duration? duration,
    double? speed,
    bool completed = false,
    bool? playingState,
  }) {
    final item = state.currentItem;
    if (item == null) return;
    final nextDur = (duration != null && duration > Duration.zero)
        ? duration
        : state.duration;
    final clampedPos =
        nextDur > Duration.zero ? _clampDuration(position, nextDur) : position;
    _resumeMemory[item.id] = clampedPos;
    final nextStatus = completed
        ? PlaybackStatus.completed
        : (playingState == null
            ? state.status
            : (playingState ? PlaybackStatus.playing : PlaybackStatus.paused));
    state = state.copyWith(
      position: clampedPos,
      duration: nextDur,
      speed: speed ?? state.speed,
      status: nextStatus,
    );
    final sec = clampedPos.inSeconds;
    if (sec - _lastPersistedSec >= 10 || completed) {
      _lastPersistedSec = sec;
      _persistSessionNow();
    }
  }

  /// Opens the current item (or an offline downloaded Vault MP4) in the
  /// fullscreen ad-free native Media3 [OndaVideoActivity]. Handles seamless
  /// Audio <-> Video handoff preserving exact positionMs, audio track & speed!
  Future<VideoPlayerResult?> openInVideoPlayer({
    DownloadTask? offlineTask,
    int? overridePositionMs,
  }) async {
    final item = offlineTask?.item ?? state.currentItem;
    if (item == null) return null;

    final isLocalVideo = offlineTask != null &&
        offlineTask.format == DownloadFormat.video &&
        offlineTask.status is DownloadCompleted;
    final localPath = switch (offlineTask?.status) {
      DownloadCompleted(:final localPath) => localPath,
      _ => null,
    };

    // Ensure inline video is stopped so fullscreen never double-plays!
    if (ref.read(inlineVideoProvider).isActive) {
      await ref.read(inlineVideoProvider.notifier).stopSilently(syncPosition: false);
    }

    final startPosMs = overridePositionMs ??
        (isLocalVideo
            ? (_resumeMemory[item.id]?.inMilliseconds ?? 0)
            : state.position.inMilliseconds);

    // Pause background audio immediately so audio and video never overlap.
    if (state.isPlaying) {
      await pauseForVideoHandoff();
    } else if (state.isNativeEngine) {
      unawaited(ref.read(nativeBridgeProvider).pauseAudio());
    }

    final bridge = ref.read(nativeBridgeProvider);
    final settings = ref.read(settingsProvider);
    String? companionSrt;
    if (isLocalVideo && localPath != null && localPath.isNotEmpty) {
      companionSrt = await bridge.findCompanionSubtitle(localPath);
    }

    final result = await bridge.openVideoPlayer(
      videoId: item.id,
      title: item.title,
      channel: item.channel,
      isLocal: isLocalVideo,
      localPath: localPath,
      companionSrt: companionSrt,
      positionMs: startPosMs,
      speed: state.speed,
      preampDb: settings.preampDb,
      audioTrackKey: state.activeAudioTrackKey,
      wifiMaxHeight: settings.videoWifiQuality.targetHeight,
      cellularMaxHeight: settings.videoCellularQuality.targetHeight,
      preferCodec: settings.videoPreferCodec,
      skipSeconds: settings.videoSkipSeconds,
      subtitleLang: settings.subtitleTargetLang,
      subtitleFontSize: settings.subtitleFontSize,
      subtitleBgOpacity: settings.subtitleBgOpacity,
      sponsorBlockJson: jsonEncode(settings.sponsorBlockCategories),
    );
    if (!ref.mounted || result == null) return null;

    final handedOffPos = Duration(milliseconds: result.positionMs.clamp(0, 86400000));
    _resumeMemory[item.id] = handedOffPos;
    ref.read(watchHistoryProvider.notifier).recordPlay(
          item,
          positionSeconds: handedOffPos.inSeconds,
        );
    unawaited(
      ref.read(localStoreProvider).saveResumePositions(
            _resumeMemory.map((k, v) => MapEntry(k, v.inSeconds)),
          ),
    );

    if (result.switchToAudio && !isLocalVideo) {
      // Seamless Video -> Audio resume at exact handed-off timestamp & speed!
      await playLiveAudio(
        item,
        queue: state.queue.isNotEmpty ? state.queue : [item],
        queueIndex: state.queueIndex >= 0 ? state.queueIndex : 0,
        startAt: handedOffPos,
      );
      if (!ref.mounted) return result;
      if ((result.speed - state.speed).abs() > 0.01) {
        await setSpeed(result.speed);
      }
      final trackKey = result.audioTrackKey;
      if (trackKey != null &&
          trackKey.isNotEmpty &&
          trackKey != state.activeAudioTrackKey) {
        final match = state.audioTracks
            .where((t) => t.id == trackKey)
            .firstOrNull;
        if (match != null) {
          await switchAudioTrack(match);
        }
      }
    } else if (state.currentItem?.id == item.id) {
      state = state.copyWith(
        position: state.duration > Duration.zero
            ? _clampDuration(handedOffPos, state.duration)
            : handedOffPos,
        speed: result.speed,
        status: result.completed ? PlaybackStatus.completed : PlaybackStatus.paused,
      );
      _persistSessionNow();
    }

    return result;
  }

  void _persistSessionNow() {
    if (state.queue.isEmpty || state.queueIndex < 0) return;
    ref.read(localStoreProvider).saveSession(
          PlaybackSession(
            queue: state.queue,
            queueIndex: state.queueIndex,
            positionSeconds: state.position.inSeconds,
            chapters: state.chapters,
            savedAt: DateTime.now(),
          ),
        );
  }

  /// Streams a real YouTube audio stream via Kotlin Media3 MediaSessionService.
  /// Surfaces real errors instead of ever faking silent playback!
  Future<void> playLiveAudio(
    MediaItem item, {
    List<MediaItem>? queue,
    int? queueIndex,
    Duration? startAt,
  }) async {
    final seq = ++_playSeq;
    if (ref.read(inlineVideoProvider).isActive) {
      await ref.read(inlineVideoProvider.notifier).stopSilently(syncPosition: false);
      if (seq != _playSeq || !ref.mounted) return;
    }
    _saveCurrentResumePosition(forcePersist: true);

    final settings = ref.read(settingsProvider);
    final savedPos = startAt ??
        (settings.autoResume
            ? (_resumeMemory[item.id] ??
                Duration(seconds: item.resumePositionSeconds))
            : Duration.zero);
    final totalDur = Duration(seconds: item.durationSeconds.clamp(0, 359999));

    final effectiveQueue = queue ??
        (state.queue.any((q) => q.id == item.id)
            ? state.queue
            : [item, ...state.queue.where((q) => q.id != item.id)]);
    final effectiveIndex = queueIndex ??
        effectiveQueue
            .indexWhere((q) => q.id == item.id)
            .clamp(0, effectiveQueue.length - 1);

    state = state.copyWith(
      currentItem: item,
      status: PlaybackStatus.buffering,
      position: totalDur > Duration.zero
          ? _clampDuration(savedPos, totalDur)
          : Duration.zero,
      buffered: Duration.zero,
      duration: totalDur,
      isOfflineSource: false,
      queue: effectiveQueue,
      queueIndex: effectiveIndex,
      audioTracks: const [],
      activeAudioTrackKey: 'orig',
      chapters: const [],
      clearAbLoop: true,
      clearError: true,
    );

    ref.read(watchHistoryProvider.notifier).recordPlay(
          item,
          positionSeconds: savedPos.inSeconds,
        );

    final repo = ref.read(mediaRepositoryProvider);
    final bridge = ref.read(nativeBridgeProvider);

    // Stop previous track audio immediately so old audio never plays over loading new track.
    if (state.isNativeEngine) {
      unawaited(bridge.pauseAudio());
    }

    try {
      final streams = await repo.resolveStreams(item);
      if (seq != _playSeq || !ref.mounted) return;

      if (streams.bestAudioUrl.isEmpty) {
        state = state.copyWith(
          status: PlaybackStatus.error,
          errorMessage: 'No playable audio stream found.',
        );
        return;
      }

      final started = await bridge.playAudio(
        trackId: item.id,
        streamUrl: streams.bestAudioUrl,
        title: item.title,
        artist: item.channel,
        artworkUrl: item.thumbnailUrl,
        isLocal: false,
        startPositionMs: savedPos.inMilliseconds,
        mimeType: streams.bestAudioMimeType.isNotEmpty
            ? streams.bestAudioMimeType
            : null,
        audioTrackKey: streams.bestAudioTrackKey,
        fallbackStreams: streams.fallbackStreams,
      );
      if (seq != _playSeq || !ref.mounted) return;
      if (!started) {
        state = state.copyWith(
          status: PlaybackStatus.error,
          errorMessage: 'Native Media3 engine unavailable on this device.',
        );
        return;
      }
      await bridge.setAudioSpeed(settings.defaultSpeed);
      await bridge.setEqPreset(settings.defaultEqPreset);
      await bridge.setPreampDb(settings.preampDb);
      if (seq != _playSeq || !ref.mounted) return;
      state = state.copyWith(
        isNativeEngine: true,
        speed: settings.defaultSpeed,
        eqPreset: settings.defaultEqPreset,
        preampDb: settings.preampDb,
        audioTracks: streams.audioTracks,
        activeAudioTrackKey: streams.bestAudioTrackKey,
        chapters: streams.chapters,
        status: PlaybackStatus.buffering,
      );
    } on NativeExtractorException catch (e) {
      if (seq != _playSeq || !ref.mounted) return;
      state = state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: e.message,
      );
    } catch (_) {
      if (seq != _playSeq || !ref.mounted) return;
      state = state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: 'Unable to open audio stream. Tap retry.',
      );
    }
  }

  /// Switches the live audio track (e.g., Original <-> Dubbed) seamlessly at current position.
  Future<void> switchAudioTrack(AudioTrackOption track) async {
    final item = state.currentItem;
    if (item == null || state.isOfflineSource) return;
    if (track.id == state.activeAudioTrackKey) return;
    final seq = ++_playSeq;
    final resumePos = state.position;
    state = state.copyWith(
      status: PlaybackStatus.buffering,
      activeAudioTrackKey: track.id,
      clearError: true,
    );

    final started = await ref.read(nativeBridgeProvider).playAudio(
          trackId: item.id,
          streamUrl: track.url,
          title: item.title,
          artist: item.channel,
          artworkUrl: item.thumbnailUrl,
          isLocal: false,
          startPositionMs: resumePos.inMilliseconds,
          mimeType: track.mimeType.isNotEmpty ? track.mimeType : null,
          audioTrackKey: track.id,
          fallbackStreams: track.fallbackStreams,
        );
    if (seq != _playSeq || !ref.mounted) return;
    if (!started) {
      state = state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: 'Could not switch audio track.',
      );
    }
  }

  Future<void> retryCurrent() async {
    final item = state.currentItem;
    if (item == null) return;
    await playLiveAudio(item, queue: state.queue, queueIndex: state.queueIndex);
  }

  Future<void> playList(List<MediaItem> items, {int startIndex = 0}) async {
    if (items.isEmpty) return;
    final safeIdx = startIndex.clamp(0, items.length - 1);
    await playLiveAudio(items[safeIdx], queue: items, queueIndex: safeIdx);
  }

  void enqueueNext(MediaItem item) {
    if (!state.hasTrack) {
      playLiveAudio(item);
      return;
    }
    final nextQueue = [...state.queue.where((q) => q.id != item.id)];
    final insertAt = (state.queueIndex + 1).clamp(0, nextQueue.length);
    nextQueue.insert(insertAt, item);
    final currentId = state.currentItem?.id;
    final nextIdx = currentId == null
        ? state.queueIndex
        : nextQueue.indexWhere((i) => i.id == currentId);
    state = state.copyWith(queue: nextQueue, queueIndex: nextIdx);
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= state.queue.length) return;
    if (index == state.queueIndex) return;
    final next = [...state.queue]..removeAt(index);
    final nextIdx =
        index < state.queueIndex ? state.queueIndex - 1 : state.queueIndex;
    state = state.copyWith(queue: next, queueIndex: nextIdx);
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.queue.length) return;
    final next = [...state.queue];
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex.clamp(0, next.length), moved);
    final currentId = state.currentItem?.id;
    final nextIdx = currentId == null
        ? -1
        : next.indexWhere((i) => i.id == currentId);
    state = state.copyWith(queue: next, queueIndex: nextIdx);
  }

  Future<void> skipNext() async {
    if (!state.hasNext) return;
    final nextIndex = state.queueIndex + 1;
    await playLiveAudio(
      state.queue[nextIndex],
      queue: state.queue,
      queueIndex: nextIndex,
    );
  }

  Future<void> skipPrevious() async {
    if (state.position > const Duration(seconds: 5)) {
      await seekTo(Duration.zero);
      return;
    }
    if (!state.hasPrevious) return;
    final prevIndex = state.queueIndex - 1;
    await playLiveAudio(
      state.queue[prevIndex],
      queue: state.queue,
      queueIndex: prevIndex,
    );
  }

  Future<void> playOfflineTask(DownloadTask task) async {
    final seq = ++_playSeq;
    if (ref.read(inlineVideoProvider).isActive) {
      await ref.read(inlineVideoProvider.notifier).stopSilently(syncPosition: false);
      if (seq != _playSeq || !ref.mounted) return;
    }
    _saveCurrentResumePosition(forcePersist: true);

    final localPath = switch (task.status) {
      DownloadCompleted(:final localPath) => localPath,
      _ => '',
    };
    if (localPath.isEmpty) return;

    final totalDur = Duration(seconds: task.item.durationSeconds.clamp(0, 359999));

    state = state.copyWith(
      currentItem: task.item,
      status: PlaybackStatus.buffering,
      position: Duration.zero,
      buffered: totalDur,
      duration: totalDur,
      isOfflineSource: true,
      queue: [task.item],
      queueIndex: 0,
      audioTracks: const [],
      activeAudioTrackKey: 'orig',
      chapters: const [],
      clearAbLoop: true,
      clearError: true,
    );

    ref.read(watchHistoryProvider.notifier).recordPlay(task.item);

    final started = await ref.read(nativeBridgeProvider).playAudio(
          trackId: task.item.id,
          streamUrl: localPath,
          title: task.item.title,
          artist: task.item.channel,
          artworkUrl: task.item.thumbnailUrl,
          isLocal: true,
        );
    if (seq != _playSeq || !ref.mounted) return;
    if (!started) {
      state = state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: 'Could not play offline file.',
      );
      return;
    }
    state = state.copyWith(
      isNativeEngine: true,
      status: PlaybackStatus.playing,
    );
  }

  Future<void> togglePlayPause() async {
    if (!state.hasTrack) return;
    if (ref.read(inlineVideoProvider).isActive) {
      await ref.read(inlineVideoProvider.notifier).togglePlayPause();
      return;
    }
    if (state.status == PlaybackStatus.error) {
      await retryCurrent();
      return;
    }
    final bridge = ref.read(nativeBridgeProvider);

    if (state.isPlaying) {
      _saveCurrentResumePosition(forcePersist: true);
      if (state.isNativeEngine) {
        await bridge.pauseAudio();
      }
      if (!ref.mounted) return;
      state = state.copyWith(status: PlaybackStatus.paused);
    } else {
      if (state.isNativeEngine) {
        await bridge.resumeAudio();
      }
      if (!ref.mounted) return;
      state = state.copyWith(status: PlaybackStatus.playing);
    }
  }

  Future<void> seekTo(Duration position) async {
    if (!state.hasTrack) return;
    final clamped = _clampDuration(position, state.duration);
    state = state.copyWith(position: clamped);
    _saveCurrentResumePosition(forcePersist: true);
    if (ref.read(inlineVideoProvider).isActive) {
      await ref
          .read(inlineVideoProvider.notifier)
          .seekTo(clamped.inMilliseconds);
      return;
    }
    if (state.isNativeEngine) {
      await ref
          .read(nativeBridgeProvider)
          .seekAudio(clamped.inMilliseconds);
    }
  }

  Future<void> seekBy(Duration delta) => seekTo(state.position + delta);

  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.5);
    state = state.copyWith(speed: clamped);
    if (ref.read(inlineVideoProvider).isActive) {
      await ref.read(inlineVideoProvider.notifier).setSpeed(clamped);
    } else if (state.isNativeEngine) {
      await ref.read(nativeBridgeProvider).setAudioSpeed(clamped);
    }
  }

  Future<void> setEqPreset(EqPreset preset) async {
    state = state.copyWith(eqPreset: preset);
    await ref.read(nativeBridgeProvider).setEqPreset(preset);
  }

  Future<void> setPreampDb(int db) async {
    final safe = db.clamp(0, 9);
    state = state.copyWith(preampDb: safe);
    if (ref.read(inlineVideoProvider).isActive) {
      await ref.read(inlineVideoProvider.notifier).setPreampDb(safe);
    }
    await ref.read(nativeBridgeProvider).setPreampDb(safe);
  }

  void toggleAbLoop() {
    if (!state.hasTrack) return;
    if (state.abLoopStart == null) {
      state = state.copyWith(abLoopStart: state.position);
    } else if (state.abLoopEnd == null) {
      final a = state.abLoopStart!;
      final b = state.position > a + const Duration(seconds: 2)
          ? state.position
          : _clampDuration(a + const Duration(seconds: 15), state.duration);
      state = state.copyWith(abLoopEnd: b);
    } else {
      state = state.copyWith(clearAbLoop: true);
    }
  }

  void setSleepTimer(Duration? duration, {bool endOfTrack = false}) {
    _sleepTimer?.cancel();
    if (endOfTrack) {
      state = state.copyWith(clearSleepTimer: true, sleepAtEndOfTrack: true);
      return;
    }
    if (duration == null) {
      state = state.copyWith(clearSleepTimer: true, sleepAtEndOfTrack: false);
      return;
    }
    state = state.copyWith(
      sleepTimerRemaining: duration,
      sleepAtEndOfTrack: false,
    );
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!ref.mounted) {
        timer.cancel();
        return;
      }
      final remaining = state.sleepTimerRemaining;
      if (remaining == null || remaining <= const Duration(seconds: 1)) {
        timer.cancel();
        state = state.copyWith(clearSleepTimer: true);
        if (state.isPlaying) {
          togglePlayPause();
        }
      } else {
        state = state.copyWith(
          sleepTimerRemaining: remaining - const Duration(seconds: 1),
        );
      }
    });
  }

  void _saveCurrentResumePosition({bool forcePersist = false}) {
    final item = state.currentItem;
    if (item == null || state.position <= Duration.zero) return;
    _resumeMemory[item.id] = state.position;

    final sec = state.position.inSeconds;
    if (forcePersist || (sec - _lastPersistedSec).abs() >= 10) {
      _lastPersistedSec = sec;
      ref.read(localStoreProvider).saveResumePositions(
            _resumeMemory.map((k, v) => MapEntry(k, v.inSeconds)),
          );
      ref.read(watchHistoryProvider.notifier).updatePosition(item.id, sec);
    }
  }

  void _onNativeEvent(Map<Object?, Object?> event) {
    if (!ref.mounted) return;
    final eventTrackId = event['trackId'] as String?;
    final activeTrackId = state.currentItem?.id;

    if (eventTrackId != null &&
        activeTrackId != null &&
        eventTrackId != activeTrackId) {
      return;
    }

    final type = event['type'] as String?;
    if (type == 'error') {
      state = state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: (event['message'] as String?) ?? 'Audio stream failed',
      );
      return;
    }

    final statusKey = event['status'] as String?;
    final parsedStatus = switch (statusKey) {
      'buffering' => PlaybackStatus.buffering,
      'playing' => PlaybackStatus.playing,
      'paused' => PlaybackStatus.paused,
      'completed' => PlaybackStatus.completed,
      _ => PlaybackStatus.idle,
    };

    final posMs = (event['positionMs'] as num?)?.toInt() ?? 0;
    final bufMs = (event['bufferedMs'] as num?)?.toInt() ?? 0;
    final durMs = (event['durationMs'] as num?)?.toInt() ?? 0;
    final spd = (event['speed'] as num?)?.toDouble() ?? state.speed;
    final pos = Duration(milliseconds: posMs);

    if (state.isAbLoopActive && pos >= state.abLoopEnd!) {
      seekTo(state.abLoopStart!);
      return;
    }

    state = state.copyWith(
      status: parsedStatus,
      position: pos,
      buffered: Duration(milliseconds: bufMs),
      duration: durMs > 0 ? Duration(milliseconds: durMs) : state.duration,
      speed: spd,
      isNativeEngine: true,
    );
    _saveCurrentResumePosition();

    if (parsedStatus == PlaybackStatus.completed) {
      _handleTrackCompleted();
    }
  }

  void _handleTrackCompleted() {
    if (state.sleepAtEndOfTrack) {
      state = state.copyWith(sleepAtEndOfTrack: false);
      return;
    }
    if (state.hasNext && ref.read(settingsProvider).autoPlayNext) {
      skipNext();
    }
  }

  Duration _clampDuration(Duration value, Duration max) {
    if (value < Duration.zero) return Duration.zero;
    if (max > Duration.zero && value > max) return max;
    return value;
  }
}

final audioPlayerProvider =
    NotifierProvider<AudioPlayerNotifier, AudioPlayerState>(
  AudioPlayerNotifier.new,
);

// ---------------------------------------------------------------------------
// Downloads Vault (100% Real OkHttp Transfers — Zero Fake Simulations)
// ---------------------------------------------------------------------------

class VaultTypeFilterNotifier extends Notifier<ContentType?> {
  @override
  ContentType? build() => null;

  void select(ContentType? type) => state = type;
}

final vaultTypeFilterProvider =
    NotifierProvider<VaultTypeFilterNotifier, ContentType?>(
  VaultTypeFilterNotifier.new,
);

class VaultFormatFilterNotifier extends Notifier<DownloadFormat?> {
  @override
  DownloadFormat? build() => null;

  void select(DownloadFormat? format) => state = format;
}

final vaultFormatFilterProvider =
    NotifierProvider<VaultFormatFilterNotifier, DownloadFormat?>(
  VaultFormatFilterNotifier.new,
);

class ListBatchProgress {
  const ListBatchProgress({
    required this.listId,
    required this.listName,
    required this.total,
    required this.completed,
    required this.skipped,
    required this.failed,
    required this.isRunning,
    required this.currentTitle,
    required this.targetFolder,
    this.failedTitles = const [],
    this.cancelled = false,
  });

  final String listId;
  final String listName;
  final int total;
  final int completed;
  final int skipped;
  final int failed;
  final bool isRunning;
  final String currentTitle;
  final String targetFolder;
  final List<String> failedTitles;
  final bool cancelled;

  int get doneCount => completed + skipped + failed;
  double get progress => total > 0 ? (doneCount / total).clamp(0.0, 1.0) : 0.0;

  ListBatchProgress copyWith({
    int? completed,
    int? skipped,
    int? failed,
    bool? isRunning,
    String? currentTitle,
    List<String>? failedTitles,
    bool? cancelled,
  }) {
    return ListBatchProgress(
      listId: listId,
      listName: listName,
      total: total,
      completed: completed ?? this.completed,
      skipped: skipped ?? this.skipped,
      failed: failed ?? this.failed,
      isRunning: isRunning ?? this.isRunning,
      currentTitle: currentTitle ?? this.currentTitle,
      targetFolder: targetFolder,
      failedTitles: failedTitles ?? this.failedTitles,
      cancelled: cancelled ?? this.cancelled,
    );
  }
}

class ListBatchNotifier extends Notifier<ListBatchProgress?> {
  @override
  ListBatchProgress? build() => null;

  void update(ListBatchProgress? progress) => state = progress;
  void clear() => state = null;
}

final listBatchProvider =
    NotifierProvider<ListBatchNotifier, ListBatchProgress?>(
  ListBatchNotifier.new,
);

class DownloadsNotifier extends Notifier<List<DownloadTask>> {
  StreamSubscription<Map<Object?, Object?>>? _nativeSub;
  final Map<String, Completer<String>> _terminalWaiters = {};
  int _batchSeq = 0;
  bool _batchCancelRequested = false;
  String? _activeBatchDownloadId;

  Timer? _persistThrottleTimer;

  @override
  List<DownloadTask> build() {
    final bridge = ref.watch(nativeBridgeProvider);
    _nativeSub?.cancel();
    _nativeSub = bridge.downloadEvents().listen(
          _onNativeDownloadEvent,
          onError: (Object _, StackTrace _) {},
        );
    _hydrate();

    ref.onDispose(() {
      _persistThrottleTimer?.cancel();
      _persistThrottleTimer = null;
      _batchSeq++;
      _batchCancelRequested = true;
      for (final waiter in _terminalWaiters.values) {
        if (!waiter.isCompleted) {
          waiter.complete('cancelled');
        }
      }
      _terminalWaiters.clear();
      _nativeSub?.cancel();
      _nativeSub = null;
    });

    return const [];
  }

  Future<void> _hydrate() async {
    final store = ref.read(localStoreProvider);
    final bridge = ref.read(nativeBridgeProvider);
    final saved = await store.loadAllDownloads();
    if (!ref.mounted || saved == null) return;

    final activeIds = state.map((t) => t.id).toSet();
    final merged = [
      ...state,
      ...saved.where((t) => !activeIds.contains(t.id)),
    ];
    state = merged;

    // Reconcile unfinished/paused/failed tasks against real `.part` or completed files on disk.
    final reconciled = <DownloadTask>[];
    var changed = false;
    for (final task in merged) {
      if (task.status is DownloadCompleted) {
        reconciled.add(task);
        continue;
      }
      final probe = await bridge.probePartialBytes(
        fileName: task.fileName,
        category: task.contentType,
        folderName: task.folderName,
      );
      if (!ref.mounted) return;
      if (probe == null) {
        reconciled.add(task);
        continue;
      }
      final isDone = (probe['completed'] as bool?) ?? false;
      final finalBytes = (probe['finalBytes'] as num?)?.toInt() ?? 0;
      final partBytes = (probe['partialBytes'] as num?)?.toInt() ?? 0;
      final localPath = (probe['localPath'] as String?) ?? '';

      if (isDone && finalBytes > 0 && localPath.isNotEmpty) {
        changed = true;
        reconciled.add(
          task.copyWith(
            status: DownloadCompleted(
              localPath: localPath,
              totalBytes: finalBytes,
              completedAt: DateTime.now(),
            ),
          ),
        );
      } else if (partBytes > 0) {
        final prev = task.status;
        if (prev is DownloadPaused && prev.downloadedBytes != partBytes) {
          changed = true;
          reconciled.add(
            task.copyWith(
              status: DownloadPaused(
                downloadedBytes: partBytes,
                totalBytes: prev.totalBytes,
                progressPercent: prev.progressPercent,
              ),
            ),
          );
        } else {
          reconciled.add(task);
        }
      } else {
        reconciled.add(task);
      }
    }

    if (changed && ref.mounted) {
      state = reconciled;
      _persistAll(immediate: true);
    }

    // Optional Wi-Fi-only auto-retry for unfinished/failed downloads.
    if (ref.mounted && ref.read(settingsProvider).wifiOnlyAutoRetry) {
      unawaited(retryAllPendingOnWifi());
    }
  }

  void _persistAll({bool immediate = false, bool triggerAutoBackup = false}) {
    if (immediate) {
      _persistThrottleTimer?.cancel();
      _persistThrottleTimer = null;
      ref.read(localStoreProvider).saveAllDownloads(state);
      if (triggerAutoBackup) {
        ref.read(settingsProvider.notifier).scheduleAutoBackup();
      }
      return;
    }
    _persistThrottleTimer ??= Timer(const Duration(milliseconds: 1200), () {
      _persistThrottleTimer = null;
      if (!ref.mounted) return;
      ref.read(localStoreProvider).saveAllDownloads(state);
    });
  }

  /// Merges restored downloads from Backup v2 without overwriting active/completed local entries.
  void mergeRestoredDownloads(List<DownloadTask> incoming) {
    final existingIds = state.map((t) => t.id).toSet();
    final additions = incoming.where((t) => t.id.isNotEmpty && !existingIds.contains(t.id));
    if (additions.isEmpty) return;
    state = [...state, ...additions];
    _persistAll(immediate: true);
  }

  /// Resumes all paused/failed downloads when connected to Wi-Fi/unmetered network.
  Future<int> retryAllPendingOnWifi() async {
    final bridge = ref.read(nativeBridgeProvider);
    final onWifi = await bridge.isWifiConnected();
    if (!ref.mounted || !onWifi) return 0;

    final pendingIds = state
        .where((t) => t.status is DownloadPaused || t.status is DownloadFailed)
        .map((t) => t.id)
        .toList(growable: false);
    for (final id in pendingIds) {
      if (!ref.mounted) break;
      await resume(id);
    }
    return pendingIds.length;
  }

  void _resolveWaiter(String downloadId, String status) {
    final waiter = _terminalWaiters.remove(downloadId);
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete(status);
    }
  }

  Future<String> enqueueDownload({
    required MediaItem item,
    required StreamOption option,
    required ContentType contentType,
    String? folderName,
    String? fileNameOverride,
    String? downloadIdOverride,
  }) async {
    final safeId = item.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final qualityTag =
        option.resolution.isNotEmpty ? option.resolution : '${option.bitrateKbps}k';
    final id = downloadIdOverride ??
        'dl_${safeId}_${option.format.name}_$qualityTag';
    final fileName = fileNameOverride ??
        'onda_${safeId}_${option.format.name}_$qualityTag.${option.extension}';

    final totalBytes = option.estimatedBytes;

    final newTask = DownloadTask(
      id: id,
      item: item,
      format: option.format,
      contentType: contentType,
      qualityLabel: option.qualityLabel,
      streamUrl: option.url,
      fileName: fileName,
      folderName: folderName,
      resolution: option.resolution,
      bitrateKbps: option.bitrateKbps,
      muxAudioUrl: option.muxAudioUrl,
      status: DownloadActive(
        downloadedBytes: 0,
        totalBytes: totalBytes,
        speedBytesPerSec: 0,
      ),
    );

    state = [
      newTask,
      ...state.where((t) => t.id != id),
    ];
    // Persist IMMEDIATELY on enqueue so quitting before completion never drops the task!
    _persistAll(immediate: true);

    final localPath = await ref.read(nativeBridgeProvider).startDownload(
          downloadId: id,
          streamUrl: option.url,
          fileName: fileName,
          category: contentType,
          folderName: folderName,
          videoId: item.id,
          format: option.format,
          resolution: option.resolution,
          bitrateKbps: option.bitrateKbps,
          muxAudioUrl: option.muxAudioUrl,
        );
    if (!ref.mounted) return id;
    if (localPath == null) {
      state = state.map((t) {
        if (t.id != id) return t;
        return t.copyWith(
          status: DownloadFailed(
            'Native download engine unavailable.',
            totalBytes: totalBytes,
          ),
        );
      }).toList(growable: false);
      _persistAll(immediate: true);
      _resolveWaiter(id, 'failed');
    }
    return id;
  }

  /// Cancels any active full-list batch download while keeping completed files intact.
  Future<void> cancelListBatch() async {
    _batchCancelRequested = true;
    _batchSeq++;
    final activeId = _activeBatchDownloadId;
    if (activeId != null) {
      await pause(activeId);
      _resolveWaiter(activeId, 'cancelled');
    }
    if (!ref.mounted) return;
    final current = ref.read(listBatchProvider);
    if (current != null && current.isRunning) {
      ref.read(listBatchProvider.notifier).update(
            current.copyWith(
              isRunning: false,
              cancelled: true,
              currentTitle: 'Cancelled',
            ),
          );
    }
  }

  /// Downloads every unique non-live track in [list] into `lists/<list.name>/`
  /// sequentially with just-in-time stream resolution, skip-completed logic,
  /// single-track failure tolerance, and an ordered `.m3u` manifest.
  /// Never modifies or deletes [list].
  Future<void> downloadListAsFolder({
    required MediaList list,
    required DownloadFormat format,
    required AudioQualityPref audioQuality,
    required VideoQualityPref videoQuality,
  }) async {
    // Deduplicate by video ID while preserving user playlist order.
    final seenIds = <String>{};
    final uniqueItems = <MediaItem>[];
    for (final item in list.items) {
      if (item.id.trim().isEmpty || !seenIds.add(item.id)) continue;
      uniqueItems.add(item);
    }
    if (uniqueItems.isEmpty) return;

    final seq = ++_batchSeq;
    _batchCancelRequested = false;
    final previousActiveId = _activeBatchDownloadId;
    if (previousActiveId != null) {
      _activeBatchDownloadId = null;
      await pause(previousActiveId);
      _resolveWaiter(previousActiveId, 'cancelled');
    }
    if (!ref.mounted || seq != _batchSeq) return;
    final folderName = list.name.trim().isEmpty ? 'playlist' : list.name.trim();
    final safeListId =
        list.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').ifEmptyOrFallback('list');
    final qualityTag = format == DownloadFormat.audio
        ? audioQuality.name
        : videoQuality.name;
    final batchNotifier = ref.read(listBatchProvider.notifier);
    final repo = ref.read(mediaRepositoryProvider);
    final bridge = ref.read(nativeBridgeProvider);

    var completed = 0;
    var skipped = 0;
    var failed = 0;
    final failedTitles = <String>[];
    final manifestEntries = <Map<String, String>>[];

    var progress = ListBatchProgress(
      listId: list.id,
      listName: list.name,
      total: uniqueItems.length,
      completed: 0,
      skipped: 0,
      failed: 0,
      isRunning: true,
      currentTitle: uniqueItems.first.title,
      targetFolder: 'lists/$folderName',
    );
    batchNotifier.update(progress);

    for (var i = 0; i < uniqueItems.length; i++) {
      if (_batchCancelRequested || seq != _batchSeq || !ref.mounted) break;

      final item = uniqueItems[i];
      final safeItemId =
          item.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '').ifEmptyOrFallback('v$i');
      final downloadId = 'dl_list_${safeListId}_${safeItemId}_${format.name}_$qualityTag';
      final pad = (i + 1).toString().padLeft(uniqueItems.length >= 100 ? 3 : 2, '0');

      progress = progress.copyWith(currentTitle: item.title);
      batchNotifier.update(progress);

      // Skip live broadcasts cleanly.
      if (item.isLive) {
        failed++;
        failedTitles.add('${item.title} (live)');
        progress = progress.copyWith(
          failed: failed,
          failedTitles: List.unmodifiable(failedTitles),
        );
        batchNotifier.update(progress);
        continue;
      }

      // Skip already completed downloads for the same folder & format.
      final existing = state.where((t) {
        final isCompleted = switch (t.status) {
          DownloadCompleted(:final localPath) => localPath.isNotEmpty,
          _ => false,
        };
        if (!isCompleted) return false;
        return t.id == downloadId ||
            (t.item.id == item.id &&
                t.format == format &&
                t.folderName == folderName);
      }).firstOrNull;
      if (existing != null) {
        skipped++;
        manifestEntries.add({
          'fileName': existing.fileName,
          'title': item.title,
          'durationSeconds': '${item.durationSeconds}',
        });
        progress = progress.copyWith(skipped: skipped);
        batchNotifier.update(progress);
        continue;
      }

      // Resolve stream URL just-in-time so signed googlevideo URLs never expire.
      StreamOption? selected;
      try {
        final streams = await repo.resolveStreams(item);
        if (_batchCancelRequested || seq != _batchSeq || !ref.mounted) break;
        selected = _pickStreamOption(
          streams: streams,
          format: format,
          audioQuality: audioQuality,
          videoQuality: videoQuality,
        );
      } catch (_) {
        selected = null;
      }

      if (selected == null || selected.url.isEmpty) {
        failed++;
        failedTitles.add(item.title);
        progress = progress.copyWith(
          failed: failed,
          failedTitles: List.unmodifiable(failedTitles),
        );
        batchNotifier.update(progress);
        continue;
      }

      final safeTitle = _truncateTitleForFile(item.title);
      final fileName = '${pad}_${safeTitle}_$safeItemId.${selected.extension}';

      final waiter = Completer<String>();
      _terminalWaiters[downloadId] = waiter;
      _activeBatchDownloadId = downloadId;

      await enqueueDownload(
        item: item,
        option: selected,
        contentType: item.contentType,
        folderName: folderName,
        fileNameOverride: fileName,
        downloadIdOverride: downloadId,
      );

      final outcome = await waiter.future;
      _terminalWaiters.remove(downloadId);
      if (_activeBatchDownloadId == downloadId) {
        _activeBatchDownloadId = null;
      }

      if (_batchCancelRequested || seq != _batchSeq || !ref.mounted) {
        break;
      }

      if (outcome == 'completed') {
        completed++;
        manifestEntries.add({
          'fileName': fileName,
          'title': item.title,
          'durationSeconds': '${item.durationSeconds}',
        });
        progress = progress.copyWith(completed: completed);
      } else {
        failed++;
        failedTitles.add(item.title);
        progress = progress.copyWith(
          failed: failed,
          failedTitles: List.unmodifiable(failedTitles),
        );
      }
      batchNotifier.update(progress);
    }

    if (manifestEntries.isNotEmpty) {
      await bridge.writePlaylistManifest(
        folderName: folderName,
        entries: manifestEntries,
      );
    }

    if (!ref.mounted || seq != _batchSeq) return;
    batchNotifier.update(
      progress.copyWith(
        isRunning: false,
        cancelled: _batchCancelRequested,
        currentTitle: _batchCancelRequested
            ? 'Cancelled'
            : (failed == 0 ? 'All saved' : 'Finished with $failed skipped'),
      ),
    );
  }

  StreamOption? _pickStreamOption({
    required ResolvedMediaStreams streams,
    required DownloadFormat format,
    required AudioQualityPref audioQuality,
    required VideoQualityPref videoQuality,
  }) {
    if (format == DownloadFormat.audio) {
      final opts = streams.audioOptions;
      if (opts.isEmpty) {
        if (streams.bestAudioUrl.isEmpty) return null;
        return StreamOption(
          url: streams.bestAudioUrl,
          format: DownloadFormat.audio,
          qualityLabel: 'Best Audio',
          extension: 'm4a',
          estimatedBytes: 0,
        );
      }
      final sorted = [...opts]
        ..sort((a, b) => b.bitrateKbps.compareTo(a.bitrateKbps));
      return switch (audioQuality) {
        AudioQualityPref.highest => sorted.first,
        AudioQualityPref.balanced => sorted.firstWhere(
            (o) => o.bitrateKbps > 0 && o.bitrateKbps <= 136,
            orElse: () => sorted.last,
          ),
        AudioQualityPref.voiceSaver => sorted.firstWhere(
            (o) => o.bitrateKbps > 0 && o.bitrateKbps <= 72,
            orElse: () => sorted.last,
          ),
      };
    }

    final opts = streams.videoOptions;
    if (opts.isEmpty) return null;
    int parseHeight(StreamOption o) {
      final m = RegExp(r'(\d{3,4})').firstMatch(o.resolution);
      return int.tryParse(m?.group(1) ?? '') ?? 0;
    }

    final sorted = [...opts]
      ..sort((a, b) => parseHeight(b).compareTo(parseHeight(a)));
    final target = videoQuality.targetHeight;
    return sorted.firstWhere(
      (o) => parseHeight(o) > 0 && parseHeight(o) <= target,
      orElse: () => sorted.last,
    );
  }

  String _truncateTitleForFile(String raw) {
    final cleaned = raw
        .replaceAll('..', '')
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'^[._]+|[._]+$'), '');
    if (cleaned.isEmpty) return 'track';
    return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
  }

  Future<void> pause(String downloadId) async {
    await ref.read(nativeBridgeProvider).pauseDownload(downloadId);
    if (!ref.mounted) return;

    state = state.map((task) {
      if (task.id != downloadId) return task;
      return switch (task.status) {
        DownloadActive(
          :final downloadedBytes,
          :final totalBytes,
          :final progressPercent,
        ) =>
          task.copyWith(
            status: DownloadPaused(
              downloadedBytes: downloadedBytes,
              totalBytes: totalBytes,
              progressPercent: progressPercent,
            ),
          ),
        _ => task,
      };
    }).toList(growable: false);
    _persistAll(immediate: true);
    _resolveWaiter(downloadId, 'paused');
  }

  Future<void> resume(String downloadId) async {
    final task = state.where((t) => t.id == downloadId).firstOrNull;
    if (task == null) return;

    final (downloaded, total, prevPct) = switch (task.status) {
      DownloadPaused(
        :final downloadedBytes,
        :final totalBytes,
        :final progressPercent,
      ) =>
        (downloadedBytes, totalBytes, progressPercent),
      DownloadFailed(
        :final downloadedBytes,
        :final totalBytes,
        :final progressPercent,
      ) =>
        (downloadedBytes, totalBytes, progressPercent),
      _ => (0, 0, null),
    };

    state = state.map((t) {
      if (t.id != downloadId) return t;
      return t.copyWith(
        status: DownloadActive(
          downloadedBytes: downloaded,
          totalBytes: total,
          speedBytesPerSec: 0,
          progressPercent: prevPct,
        ),
      );
    }).toList(growable: false);
    _persistAll(immediate: true);

    final localPath = await ref.read(nativeBridgeProvider).startDownload(
          downloadId: task.id,
          streamUrl: task.streamUrl,
          fileName: task.fileName,
          category: task.contentType,
          folderName: task.folderName,
          videoId: task.item.id,
          format: task.format,
          resolution: task.resolution,
          bitrateKbps: task.bitrateKbps,
          muxAudioUrl: task.muxAudioUrl,
        );
    if (!ref.mounted) return;
    if (localPath == null) {
      state = state.map((t) {
        if (t.id != task.id) return t;
        return t.copyWith(
          status: DownloadFailed(
            'Could not restart download.',
            downloadedBytes: downloaded,
            totalBytes: total,
            progressPercent: prevPct,
          ),
        );
      }).toList(growable: false);
      _persistAll(immediate: true);
      _resolveWaiter(task.id, 'failed');
    }
  }

  Future<void> delete(String downloadId) async {
    final task = state.where((t) => t.id == downloadId).firstOrNull;
    final localPath = switch (task?.status) {
      DownloadCompleted(:final localPath) => localPath,
      _ => null,
    };

    await ref.read(nativeBridgeProvider).deleteDownload(downloadId, localPath);
    if (!ref.mounted) return;
    state = state.where((t) => t.id != downloadId).toList(growable: false);
    _resolveWaiter(downloadId, 'cancelled');
    _persistAll(immediate: true, triggerAutoBackup: true);
  }

  void _onNativeDownloadEvent(Map<Object?, Object?> event) {
    if (!ref.mounted) return;
    final id = event['downloadId'] as String?;
    if (id == null) return;
    final status = event['status'] as String?;
    final downloaded = (event['downloadedBytes'] as num?)?.toInt() ?? 0;
    final incomingTotal = (event['totalBytes'] as num?)?.toInt() ?? 0;
    final speed = (event['speedBytesPerSec'] as num?)?.toInt() ?? 0;
    final localPath = (event['localPath'] as String?) ?? '';
    final error = event['error'] as String?;
    final progressPercent = (event['progressPercent'] as num?)?.toInt();
    final phaseLabel = event['phaseLabel'] as String?;

    var terminalState = false;
    var finishedCompleted = false;
    state = state.map((task) {
      if (task.id != id) return task;
      final prevTotal = switch (task.status) {
        DownloadActive(:final totalBytes) => totalBytes,
        DownloadPaused(:final totalBytes) => totalBytes,
        DownloadFailed(:final totalBytes) => totalBytes,
        DownloadCompleted(:final totalBytes) => totalBytes,
        _ => 0,
      };
      final prevPct = switch (task.status) {
        DownloadActive(:final progressPercent) => progressPercent,
        DownloadPaused(:final progressPercent) => progressPercent,
        DownloadFailed(:final progressPercent) => progressPercent,
        _ => null,
      };
      final resolvedTotal = incomingTotal > 0 ? incomingTotal : prevTotal;
      final resolvedPct = progressPercent ?? prevPct;

      final nextStatus = switch (status) {
        'downloading' => DownloadActive(
            downloadedBytes: downloaded,
            totalBytes: resolvedTotal,
            speedBytesPerSec: speed,
            progressPercent: resolvedPct,
            phaseLabel: phaseLabel,
            isMuxing: false,
          ),
        'muxing' => DownloadActive(
            downloadedBytes: downloaded,
            totalBytes: resolvedTotal,
            speedBytesPerSec: 0,
            progressPercent: resolvedPct ?? 90,
            phaseLabel: phaseLabel ?? 'Merging video & audio…',
            isMuxing: true,
          ),
        'paused' => () {
            terminalState = true;
            return DownloadPaused(
              downloadedBytes: downloaded,
              totalBytes: resolvedTotal,
              progressPercent: resolvedPct,
            );
          }(),
        'completed' => () {
            terminalState = true;
            finishedCompleted = true;
            return DownloadCompleted(
              localPath: localPath,
              totalBytes: resolvedTotal > 0 ? resolvedTotal : downloaded,
              completedAt: DateTime.now(),
            );
          }(),
        'failed' => () {
            terminalState = true;
            return DownloadFailed(
              error ?? 'Download interrupted',
              downloadedBytes: downloaded,
              totalBytes: resolvedTotal,
              progressPercent: resolvedPct,
            );
          }(),
        _ => task.status,
      };
      return task.copyWith(status: nextStatus);
    }).toList(growable: false);

    if (terminalState) {
      _persistAll(immediate: true, triggerAutoBackup: finishedCompleted);
    } else if (status == 'downloading' || status == 'muxing') {
      _persistAll(immediate: false);
    }
    if (status == 'completed' || status == 'failed' || status == 'paused') {
      _resolveWaiter(id, status!);
    }
  }
}

extension on String {
  String ifEmptyOrFallback(String fallback) => isEmpty ? fallback : this;
}

final downloadsProvider = NotifierProvider<DownloadsNotifier, List<DownloadTask>>(
  DownloadsNotifier.new,
);
