# Onda

Studio-grade Flutter + Native Kotlin YouTube audio streaming, custom library lists, and offline media vault.

## Highlights
- **Live Audio-Only Streaming:** Native Kotlin `NewPipeExtractor` + AndroidX `Media3` (`ExoPlayer`).
- **True Background Playback:** Foreground `MediaSessionService` (`OndaPlaybackService`) with lock-screen & notification controls.
- **Personal Library & Custom Lists:** Organize videos/streams into pinned lists, play entire lists in sequence, and pin timestamped moments.
- **Audio & Video Downloader:** OkHttp + Kotlin Coroutines with HTTP `Range` pause/resume and category folders (`Lecture`, `Podcast`, `Video`, `Fun`).
- **Player Suite:** Drag-to-reorder Up Next queue, interactive `CustomPainter` waveform scrubber, `0.75×–2.0×` speed, native Android EQ (`LoudnessEnhancer`), A–B loop repeat, and sleep timer.
- **Performance:** Race-safe monotonic request tokens, 120Hz display mode, Impeller GPU rendering, R8 minification, and split-per-ABI APKs.

## Build & Run
```bash
flutter pub get
flutter run

# Optimized release split-per-ABI APKs
flutter build apk --release --split-per-abi
```
