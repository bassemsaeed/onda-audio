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
    final trackId = ref.watch(audioPlayerProvider.select((s) => s.currentItem?.id));
    final targetLang = ref.watch(settingsProvider.select((s) => s.subtitleTargetLang));
    final autoFetch = ref.watch(settingsProvider.select((s) => s.autoFetchSubtitles));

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

/// Whether an optional BYOK Gemini API key is saved in Android Keystore.
final hasAiKeyProvider = FutureProvider<bool>((ref) {
  return ref.watch(nativeBridgeProvider).hasAiKey();
});
