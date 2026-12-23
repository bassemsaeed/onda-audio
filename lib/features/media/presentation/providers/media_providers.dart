import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/curated_catalog.dart';
import '../../data/local_store.dart';
import '../../data/media_repository.dart';
import '../../data/native_channel_bridge.dart';
import '../../domain/media_models.dart';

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
  return HybridMediaRepository(ref.watch(nativeBridgeProvider));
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
// Listen / Discovery Feed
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
// YouTube Search State (Race-Safe + Persisted Recent Queries)
// ---------------------------------------------------------------------------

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
    return const [
      'MIT deep learning lecture',
      'Huberman focus podcast',
      '3Blue1Brown neural networks',
      'Veritasium math',
      'lofi hip hop radio',
    ];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadRecentSearches();
    if (!ref.mounted || saved == null) return;
    state = saved;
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
    final query = ref.watch(searchQueryProvider).trim();
    final filter = ref.watch(searchFilterProvider);
    if (query.isEmpty) return const [];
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

// ---------------------------------------------------------------------------
// Personal Library: Persisted Custom Lists / Playlists
// ---------------------------------------------------------------------------

class MediaListsNotifier extends Notifier<List<MediaList>> {
  @override
  List<MediaList> build() {
    _hydrate();
    final all = CuratedCatalog.items;
    return [
      MediaList(
        id: 'list_deep_study',
        name: 'Deep Study',
        accentType: ContentType.lecture,
        pinned: true,
        items: [all[0], all[1], all[6], all[7]],
      ),
      MediaList(
        id: 'list_commute_pods',
        name: 'Commute Pods',
        accentType: ContentType.podcast,
        pinned: true,
        items: [all[2], all[11]],
      ),
      MediaList(
        id: 'list_late_night',
        name: 'Late Night',
        accentType: ContentType.fun,
        items: [all[8], all[10], all[5]],
      ),
    ];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadLists();
    if (!ref.mounted || saved == null) return;
    state = saved;
  }

  void _save() => ref.read(localStoreProvider).saveLists(state);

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
}

final mediaListsProvider = NotifierProvider<MediaListsNotifier, List<MediaList>>(
  MediaListsNotifier.new,
);

// ---------------------------------------------------------------------------
// Timestamped Audio Bookmarks (Persisted with Track Snapshot)
// ---------------------------------------------------------------------------

class BookmarksNotifier extends Notifier<List<AudioBookmark>> {
  @override
  List<AudioBookmark> build() {
    _hydrate();
    return [
      AudioBookmark(
        id: 'bm_1',
        trackId: CuratedCatalog.items[0].id,
        position: const Duration(minutes: 24, seconds: 10),
        label: 'Self-Attention Math',
        track: CuratedCatalog.items[0],
      ),
      AudioBookmark(
        id: 'bm_2',
        trackId: CuratedCatalog.items[0].id,
        position: const Duration(minutes: 51, seconds: 42),
        label: 'Multi-Head Code',
        track: CuratedCatalog.items[0],
      ),
    ];
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadBookmarks();
    if (!ref.mounted || saved == null) return;
    state = saved;
  }

  void _save() => ref.read(localStoreProvider).saveBookmarks(state);

  void addBookmark({
    required MediaItem track,
    required Duration position,
    String? label,
  }) {
    final cleanLabel = (label?.trim().isNotEmpty ?? false)
        ? label!.trim()
        : 'Moment ${state.where((b) => b.trackId == track.id).length + 1}';
    final bm = AudioBookmark(
      id: 'bm_${DateTime.now().microsecondsSinceEpoch}',
      trackId: track.id,
      position: position,
      label: cleanLabel,
      track: track,
    );
    state = [bm, ...state];
    _save();
  }

  void deleteBookmark(String id) {
    state = state.where((b) => b.id != id).toList(growable: false);
    _save();
  }
}

final bookmarksProvider =
    NotifierProvider<BookmarksNotifier, List<AudioBookmark>>(
  BookmarksNotifier.new,
);

// ---------------------------------------------------------------------------
// Race-Safe Live Audio Player (Media3 Background Service + Queue + A-B + EQ)
// ---------------------------------------------------------------------------

class AudioPlayerNotifier extends Notifier<AudioPlayerState> {
  StreamSubscription<Map<Object?, Object?>>? _nativeSub;
  Timer? _simTimer;
  Timer? _sleepTimer;
  int _playSeq = 0;

  /// Persisted auto-resume memory per track ID.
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
      _simTimer?.cancel();
      _simTimer = null;
      _sleepTimer?.cancel();
      _sleepTimer = null;
    });

    return const AudioPlayerState();
  }

  Future<void> _hydrateResumeMemory() async {
    final saved = await ref.read(localStoreProvider).loadResumePositions();
    if (!ref.mounted) return;
    for (final entry in saved.entries) {
      _resumeMemory.putIfAbsent(entry.key, () => Duration(seconds: entry.value));
    }
  }

  /// Streams a YouTube video live as audio-only without downloading.
  /// Race-safe: rapid taps cancel any prior in-flight stream resolution.
  Future<void> playLiveAudio(
    MediaItem item, {
    List<MediaItem>? queue,
    int? queueIndex,
    Duration? startAt,
  }) async {
    final seq = ++_playSeq;
    _saveCurrentResumePosition(forcePersist: true);
    _simTimer?.cancel();

    final savedPos = startAt ??
        _resumeMemory[item.id] ??
        Duration(seconds: item.resumePositionSeconds);
    final totalDur = Duration(
      seconds: item.durationSeconds > 0 ? item.durationSeconds : 1800,
    );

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
      position: _clampDuration(savedPos, totalDur),
      buffered: _clampDuration(savedPos, totalDur),
      duration: totalDur,
      isOfflineSource: false,
      queue: effectiveQueue,
      queueIndex: effectiveIndex,
      clearAbLoop: true,
      clearError: true,
    );

    final repo = ref.read(mediaRepositoryProvider);
    final bridge = ref.read(nativeBridgeProvider);

    try {
      final streams = await repo.resolveStreams(item);
      if (seq != _playSeq || !ref.mounted) return;

      if (streams.isNativeResolved && streams.bestAudioUrl.isNotEmpty) {
        final started = await bridge.playAudio(
          trackId: item.id,
          streamUrl: streams.bestAudioUrl,
          title: item.title,
          artist: item.channel,
          artworkUrl: item.thumbnailUrl,
          isLocal: false,
          startPositionMs: savedPos.inMilliseconds,
        );
        if (seq != _playSeq || !ref.mounted) return;
        if (started) {
          state = state.copyWith(
            isNativeEngine: true,
            status: PlaybackStatus.buffering,
          );
          return;
        }
      }

      state = state.copyWith(
        isNativeEngine: false,
        status: PlaybackStatus.playing,
        buffered: _clampDuration(
          savedPos + const Duration(seconds: 90),
          totalDur,
        ),
      );
      _startSimulatedClock();
    } catch (_) {
      if (seq != _playSeq || !ref.mounted) return;
      state = state.copyWith(
        status: PlaybackStatus.error,
        errorMessage: 'Unable to open audio stream. Try again.',
      );
    }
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

  void addToQueueEnd(MediaItem item) {
    if (!state.hasTrack) {
      playLiveAudio(item);
      return;
    }
    if (state.queue.any((q) => q.id == item.id)) return;
    state = state.copyWith(queue: [...state.queue, item]);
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
    _saveCurrentResumePosition(forcePersist: true);
    _simTimer?.cancel();

    final localPath = switch (task.status) {
      DownloadCompleted(:final localPath) => localPath,
      _ => '',
    };
    final totalDur = Duration(
      seconds: task.item.durationSeconds > 0 ? task.item.durationSeconds : 1800,
    );

    state = state.copyWith(
      currentItem: task.item,
      status: PlaybackStatus.buffering,
      position: Duration.zero,
      buffered: totalDur,
      duration: totalDur,
      isOfflineSource: true,
      queue: [task.item],
      queueIndex: 0,
      clearAbLoop: true,
      clearError: true,
    );

    final bridge = ref.read(nativeBridgeProvider);
    if (localPath.isNotEmpty) {
      final started = await bridge.playAudio(
        trackId: task.item.id,
        streamUrl: localPath,
        title: task.item.title,
        artist: task.item.channel,
        artworkUrl: task.item.thumbnailUrl,
        isLocal: true,
      );
      if (seq != _playSeq || !ref.mounted) return;
      if (started) {
        state = state.copyWith(
          isNativeEngine: true,
          status: PlaybackStatus.playing,
        );
        return;
      }
    }

    state = state.copyWith(
      isNativeEngine: false,
      status: PlaybackStatus.playing,
    );
    _startSimulatedClock();
  }

  Future<void> togglePlayPause() async {
    if (!state.hasTrack) return;
    final bridge = ref.read(nativeBridgeProvider);

    if (state.isPlaying) {
      _simTimer?.cancel();
      _saveCurrentResumePosition(forcePersist: true);
      if (state.isNativeEngine) {
        await bridge.pauseAudio();
      }
      if (!ref.mounted) return;
      state = state.copyWith(status: PlaybackStatus.paused);
    } else {
      if (state.isNativeEngine) {
        await bridge.resumeAudio();
      } else {
        _startSimulatedClock();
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
    if (state.isNativeEngine) {
      await ref.read(nativeBridgeProvider).setAudioSpeed(clamped);
    }
  }

  Future<void> setEqPreset(EqPreset preset) async {
    state = state.copyWith(eqPreset: preset);
    await ref.read(nativeBridgeProvider).setEqPreset(preset);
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
    }
  }

  void _onNativeEvent(Map<Object?, Object?> event) {
    if (!ref.mounted) return;
    final eventTrackId = event['trackId'] as String?;
    final activeTrackId = state.currentItem?.id;

    // Ignore stale late events from a previously playing track.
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
    if (state.hasNext) {
      skipNext();
    }
  }

  void _startSimulatedClock() {
    _simTimer?.cancel();
    _simTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!ref.mounted || !state.isPlaying) {
        timer.cancel();
        return;
      }
      final stepMs = (500 * state.speed).round();
      var nextPos = state.position + Duration(milliseconds: stepMs);

      if (state.isAbLoopActive && nextPos >= state.abLoopEnd!) {
        nextPos = state.abLoopStart!;
      }

      if (nextPos >= state.duration && state.duration > Duration.zero) {
        timer.cancel();
        state = state.copyWith(
          position: state.duration,
          status: PlaybackStatus.completed,
        );
        _handleTrackCompleted();
      } else {
        final nextBuf = _clampDuration(
          state.buffered + const Duration(seconds: 2),
          state.duration,
        );
        state = state.copyWith(position: nextPos, buffered: nextBuf);
        _saveCurrentResumePosition();
      }
    });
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
// Downloads Vault (Persisted + Unicode-Safe Filenames + Range Resume)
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

class DownloadsNotifier extends Notifier<List<DownloadTask>> {
  StreamSubscription<Map<Object?, Object?>>? _nativeSub;
  final Map<String, Timer> _simTimers = {};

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
      _nativeSub?.cancel();
      _nativeSub = null;
      for (final timer in _simTimers.values) {
        timer.cancel();
      }
      _simTimers.clear();
    });

    return CuratedCatalog.initialVaultDownloads();
  }

  Future<void> _hydrate() async {
    final saved = await ref.read(localStoreProvider).loadCompletedDownloads();
    if (!ref.mounted || saved == null) return;
    final activeIds = state.map((t) => t.id).toSet();
    state = [
      ...state,
      ...saved.where((t) => !activeIds.contains(t.id)),
    ];
  }

  void _persistCompleted() {
    ref.read(localStoreProvider).saveCompletedDownloads(state);
  }

  Future<void> enqueueDownload({
    required MediaItem item,
    required StreamOption option,
    required ContentType contentType,
  }) async {
    final safeId = item.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final qualityTag =
        option.resolution.isNotEmpty ? option.resolution : '${option.bitrateKbps}k';
    final id = 'dl_${safeId}_${option.format.name}_$qualityTag';

    // Always include videoId & quality so Arabic / non-Latin titles NEVER collide!
    final fileName = 'onda_${safeId}_${option.format.name}_$qualityTag.${option.extension}';

    final totalBytes = option.estimatedBytes > 0
        ? option.estimatedBytes
        : (option.format == DownloadFormat.audio
            ? 24 * 1024 * 1024
            : 110 * 1024 * 1024);

    final newTask = DownloadTask(
      id: id,
      item: item,
      format: option.format,
      contentType: contentType,
      qualityLabel: option.qualityLabel,
      streamUrl: option.url,
      fileName: fileName,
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

    final bridge = ref.read(nativeBridgeProvider);
    if (option.url.startsWith('http')) {
      final localPath = await bridge.startDownload(
        downloadId: id,
        streamUrl: option.url,
        fileName: fileName,
        category: contentType,
      );
      if (!ref.mounted) return;
      if (localPath != null) return;
    }

    _startSimulatedTransfer(
      id: id,
      totalBytes: totalBytes,
      fileName: fileName,
      category: contentType,
    );
  }

  Future<void> pause(String downloadId) async {
    _simTimers.remove(downloadId)?.cancel();
    await ref.read(nativeBridgeProvider).pauseDownload(downloadId);
    if (!ref.mounted) return;

    state = state.map((task) {
      if (task.id != downloadId) return task;
      return switch (task.status) {
        DownloadActive(:final downloadedBytes, :final totalBytes) =>
          task.copyWith(
            status: DownloadPaused(
              downloadedBytes: downloadedBytes,
              totalBytes: totalBytes,
            ),
          ),
        _ => task,
      };
    }).toList(growable: false);
  }

  Future<void> resume(String downloadId) async {
    final task = state.where((t) => t.id == downloadId).firstOrNull;
    if (task == null) return;

    final (downloaded, total) = switch (task.status) {
      DownloadPaused(:final downloadedBytes, :final totalBytes) => (
          downloadedBytes,
          totalBytes
        ),
      DownloadFailed(:final totalBytes) => (0, totalBytes),
      _ => (0, 28 * 1024 * 1024),
    };

    state = state.map((t) {
      if (t.id != downloadId) return t;
      return t.copyWith(
        status: DownloadActive(
          downloadedBytes: downloaded,
          totalBytes: total,
          speedBytesPerSec: 0,
        ),
      );
    }).toList(growable: false);

    if (task.streamUrl.startsWith('http')) {
      final localPath = await ref.read(nativeBridgeProvider).startDownload(
            downloadId: task.id,
            streamUrl: task.streamUrl,
            fileName: task.fileName,
            category: task.contentType,
          );
      if (!ref.mounted) return;
      if (localPath != null) return;
    }

    _startSimulatedTransfer(
      id: task.id,
      totalBytes: total > 0 ? total : 28 * 1024 * 1024,
      fileName: task.fileName,
      category: task.contentType,
      initialDownloaded: downloaded,
    );
  }

  Future<void> delete(String downloadId) async {
    _simTimers.remove(downloadId)?.cancel();
    final task = state.where((t) => t.id == downloadId).firstOrNull;
    final localPath = switch (task?.status) {
      DownloadCompleted(:final localPath) => localPath,
      _ => null,
    };

    await ref.read(nativeBridgeProvider).deleteDownload(downloadId, localPath);
    if (!ref.mounted) return;
    state = state.where((t) => t.id != downloadId).toList(growable: false);
    _persistCompleted();
  }

  void _startSimulatedTransfer({
    required String id,
    required int totalBytes,
    required String fileName,
    required ContentType category,
    int initialDownloaded = 0,
  }) {
    _simTimers[id]?.cancel();
    var current = initialDownloaded;
    final chunkPerTick =
        (totalBytes / 18).round().clamp(512 * 1024, 18 * 1024 * 1024);

    _simTimers[id] = Timer.periodic(const Duration(milliseconds: 280), (timer) {
      if (!ref.mounted) {
        timer.cancel();
        return;
      }
      current += chunkPerTick;
      if (current >= totalBytes) {
        timer.cancel();
        _simTimers.remove(id);
        state = state.map((t) {
          if (t.id != id) return t;
          return t.copyWith(
            status: DownloadCompleted(
              localPath: '/Onda/${category.name}/$fileName',
              totalBytes: totalBytes,
              completedAt: DateTime.now(),
            ),
          );
        }).toList(growable: false);
        _persistCompleted();
      } else {
        final speed = (chunkPerTick * 1000) ~/ 280;
        state = state.map((t) {
          if (t.id != id) return t;
          return t.copyWith(
            status: DownloadActive(
              downloadedBytes: current,
              totalBytes: totalBytes,
              speedBytesPerSec: speed,
            ),
          );
        }).toList(growable: false);
      }
    });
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

    var finishedAny = false;
    state = state.map((task) {
      if (task.id != id) return task;
      final prevTotal = switch (task.status) {
        DownloadActive(:final totalBytes) => totalBytes,
        DownloadPaused(:final totalBytes) => totalBytes,
        DownloadFailed(:final totalBytes) => totalBytes,
        DownloadCompleted(:final totalBytes) => totalBytes,
        _ => 0,
      };
      final resolvedTotal = incomingTotal > 0 ? incomingTotal : prevTotal;

      final nextStatus = switch (status) {
        'downloading' => DownloadActive(
            downloadedBytes: downloaded,
            totalBytes: resolvedTotal,
            speedBytesPerSec: speed,
          ),
        'paused' => DownloadPaused(
            downloadedBytes: downloaded,
            totalBytes: resolvedTotal,
          ),
        'completed' => () {
            finishedAny = true;
            return DownloadCompleted(
              localPath: localPath,
              totalBytes: resolvedTotal > 0 ? resolvedTotal : downloaded,
              completedAt: DateTime.now(),
            );
          }(),
        'failed' => DownloadFailed(
            error ?? 'Download interrupted',
            totalBytes: resolvedTotal,
          ),
        _ => task.status,
      };
      return task.copyWith(status: nextStatus);
    }).toList(growable: false);

    if (finishedAny) {
      _persistCompleted();
    }
  }
}

final downloadsProvider = NotifierProvider<DownloadsNotifier, List<DownloadTask>>(
  DownloadsNotifier.new,
);
