import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/subtitle_models.dart';
import 'media_providers.dart';

/// Fetches & caches the active track's synced transcript + translation in the
/// user's chosen target language (default Arabic) using the zero-server native pipeline.
class TranscriptNotifier extends AsyncNotifier<TranscriptPayload> {
  int _seq = 0;

  @override
  Future<TranscriptPayload> build() async {
    final trackId =
        ref.watch(audioPlayerProvider.select((s) => s.currentItem?.id));
    final targetLang =
        ref.watch(settingsProvider.select((s) => s.subtitleTargetLang));
    final autoFetch =
        ref.watch(settingsProvider.select((s) => s.autoFetchSubtitles));

    if (trackId == null || trackId.isEmpty || !autoFetch) {
      return TranscriptPayload.empty;
    }

    final seq = ++_seq;
    final bridge = ref.watch(nativeBridgeProvider);
    final result = await bridge.fetchTranscript(
      videoId: trackId,
      targetLang: targetLang,
    );
    if (seq != _seq || !ref.mounted) return TranscriptPayload.empty;
    return result;
  }

  Future<void> refresh({String? sourceLang, bool forceRefresh = true}) async {
    final trackId = ref.read(audioPlayerProvider).currentItem?.id;
    final targetLang = ref.read(settingsProvider).subtitleTargetLang;
    if (trackId == null || trackId.isEmpty) return;

    final seq = ++_seq;
    state = const AsyncLoading();
    final next = await AsyncValue.guard(
      () => ref.read(nativeBridgeProvider).fetchTranscript(
            videoId: trackId,
            targetLang: targetLang,
            sourceLang: sourceLang,
            forceRefresh: forceRefresh,
          ),
    );
    if (seq != _seq || !ref.mounted) return;
    state = next;
  }

  Future<void> polishWithAi() async {
    final trackId = ref.read(audioPlayerProvider).currentItem?.id;
    final targetLang = ref.read(settingsProvider).subtitleTargetLang;
    if (trackId == null || trackId.isEmpty) return;

    final seq = ++_seq;
    final previous = state.value;
    state = const AsyncLoading();
    try {
      final polished = await ref.read(nativeBridgeProvider).polishTranscript(
            videoId: trackId,
            targetLang: targetLang,
          );
      if (seq != _seq || !ref.mounted) return;
      state = AsyncData(polished);
    } catch (e, st) {
      if (seq != _seq || !ref.mounted) return;
      if (previous != null) {
        state = AsyncData(previous);
      } else {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }
}

final activeTranscriptProvider =
    AsyncNotifierProvider<TranscriptNotifier, TranscriptPayload>(
  TranscriptNotifier.new,
);

/// Downloaded ML Kit on-device translation language packs (e.g. ['ar', 'en']).
final mlKitModelsProvider = FutureProvider<List<String>>((ref) {
  return ref.watch(nativeBridgeProvider).listMlKitModels();
});

/// Live progress snapshot emitted by Kotlin `SubtitleEngine.modelProgressHandler`
/// for each offline ML Kit translation pack download.
class MlKitDownloadProgress {
  const MlKitDownloadProgress({
    required this.langCode,
    required this.stage,
    this.elapsedSec = 0,
    this.message,
    this.error,
  });

  final String langCode;

  /// One of: `waiting_play_services`, `connecting`, `downloading`,
  /// `completed`, `failed`, `cancelled`.
  final String stage;
  final int elapsedSec;
  final String? message;
  final String? error;

  bool get isActive =>
      stage == 'waiting_play_services' ||
      stage == 'connecting' ||
      stage == 'downloading';
  bool get isCompleted => stage == 'completed';
  bool get isFailed => stage == 'failed';
  bool get isCancelled => stage == 'cancelled';

  bool get isWifiOnlyError =>
      (error ?? '').toLowerCase().contains('wi-fi only');

  /// Smooth estimated bar value for Play Services downloads without byte callbacks.
  double get estimatedFraction {
    switch (stage) {
      case 'waiting_play_services':
        return (0.06 + (elapsedSec.clamp(0, 4) * 0.03)).clamp(0.06, 0.18);
      case 'connecting':
        return (0.20 + ((elapsedSec - 4).clamp(0, 8) * 0.025))
            .clamp(0.20, 0.40);
      case 'downloading':
        // Asymptotically approaches 0.92 over ~90s without pretending to be 100%.
        final t = ((elapsedSec - 12).clamp(0, 120)) / 120.0;
        return (0.40 + (0.52 * (1.0 - (1.0 - t) * (1.0 - t)))).clamp(0.40, 0.92);
      case 'completed':
        return 1.0;
      default:
        return 0.0;
    }
  }

  String get stageLabel => switch (stage) {
        'waiting_play_services' => 'Preparing Google ML Kit…',
        'connecting' => 'Connecting to model server…',
        'downloading' => 'Downloading offline pack (~30 MB)…',
        'completed' => 'Ready offline',
        'cancelled' => 'Download cancelled',
        'failed' => 'Download failed',
        _ => 'Working…',
      };

  factory MlKitDownloadProgress.fromNativeMap(Map<Object?, Object?> map) {
    return MlKitDownloadProgress(
      langCode: (map['langCode'] as String?) ?? '',
      stage: (map['stage'] as String?) ?? 'waiting_play_services',
      elapsedSec: (map['elapsedSec'] as num?)?.toInt() ?? 0,
      message: map['message'] as String?,
      error: map['error'] as String?,
    );
  }
}

/// Manages concurrent offline ML Kit pack downloads with live stage/elapsed
/// progress, cancellation, and friendly Wi-Fi Only error recovery.
class MlKitDownloadsNotifier
    extends Notifier<Map<String, MlKitDownloadProgress>> {
  StreamSubscription<Map<Object?, Object?>>? _sub;

  @override
  Map<String, MlKitDownloadProgress> build() {
    final bridge = ref.watch(nativeBridgeProvider);
    _sub?.cancel();
    _sub = bridge.mlKitModelProgressEvents().listen(
      (event) {
        if (!ref.mounted) return;
        final progress = MlKitDownloadProgress.fromNativeMap(event);
        if (progress.langCode.isEmpty) return;
        final prev = state[progress.langCode];
        // Ignore late ticks after explicit cancel or terminal state.
        if (prev != null &&
            prev.isCancelled &&
            progress.isActive) {
          return;
        }
        state = {
          ...state,
          progress.langCode: progress,
        };
        if (progress.isCompleted) {
          ref.invalidate(mlKitModelsProvider);
        }
      },
      onError: (Object _, StackTrace _) {},
    );
    ref.onDispose(() {
      _sub?.cancel();
      _sub = null;
    });
    return const {};
  }

  Future<bool> startDownload(String langCode) async {
    final norm = langCode.trim().toLowerCase();
    if (norm.isEmpty) return false;
    final bridge = ref.read(nativeBridgeProvider);

    state = {
      ...state,
      norm: MlKitDownloadProgress(
        langCode: norm,
        stage: 'waiting_play_services',
        message: 'Preparing Google ML Kit…',
      ),
    };

    try {
      final ok = await bridge.downloadMlKitModel(norm);
      if (!ref.mounted) return ok;
      if (ok) {
        state = {
          ...state,
          norm: MlKitDownloadProgress(
            langCode: norm,
            stage: 'completed',
            elapsedSec: state[norm]?.elapsedSec ?? 0,
            message: 'Ready offline',
          ),
        };
        ref.invalidate(mlKitModelsProvider);
      } else {
        final cur = state[norm];
        if (cur != null && cur.isActive) {
          state = {
            ...state,
            norm: MlKitDownloadProgress(
              langCode: norm,
              stage: 'cancelled',
              message: 'Cancelled',
            ),
          };
        }
      }
      return ok;
    } catch (e) {
      if (!ref.mounted) return false;
      final clean = e.toString().replaceFirst('Exception: ', '');
      state = {
        ...state,
        norm: MlKitDownloadProgress(
          langCode: norm,
          stage: 'failed',
          elapsedSec: state[norm]?.elapsedSec ?? 0,
          error: clean,
        ),
      };
      return false;
    }
  }

  Future<void> cancelDownload(String langCode) async {
    final norm = langCode.trim().toLowerCase();
    if (norm.isEmpty) return;
    state = {
      ...state,
      norm: MlKitDownloadProgress(
        langCode: norm,
        stage: 'cancelled',
        message: 'Cancelled',
      ),
    };
    await ref.read(nativeBridgeProvider).cancelMlKitModel(norm);
  }

  void dismissStatus(String langCode) {
    final norm = langCode.trim().toLowerCase();
    if (!state.containsKey(norm)) return;
    final next = Map<String, MlKitDownloadProgress>.from(state);
    next.remove(norm);
    state = next;
  }
}

final mlKitDownloadsProvider =
    NotifierProvider<MlKitDownloadsNotifier, Map<String, MlKitDownloadProgress>>(
  MlKitDownloadsNotifier.new,
);

/// Whether an optional BYOK Gemini API key is saved in Android Keystore.
final hasAiKeyProvider = FutureProvider<bool>((ref) {
  return ref.watch(nativeBridgeProvider).hasAiKey();
});
