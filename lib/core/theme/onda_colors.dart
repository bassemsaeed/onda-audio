import 'package:material_ui/material_ui.dart';

import '../../features/settings/domain/app_settings.dart';

/// Material 3 Expressive tonal palette supporting Dark, AMOLED, Light,
/// and 5 live customizable accent color seeds.
@immutable
class OndaColors extends ThemeExtension<OndaColors> {
  const OndaColors({
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.surfaceHighlight,
    required this.border,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.accent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.live,
    required this.liveContainer,
    required this.warning,
    required this.destructive,
    required this.lectureTint,
    required this.lectureContainer,
    required this.podcastTint,
    required this.podcastContainer,
    required this.videoTint,
    required this.videoContainer,
    required this.funTint,
    required this.funContainer,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceSubtle;
  final Color surfaceHighlight;
  final Color border;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color accent;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color live;
  final Color liveContainer;
  final Color warning;
  final Color destructive;
  final Color lectureTint;
  final Color lectureContainer;
  final Color podcastTint;
  final Color podcastContainer;
  final Color videoTint;
  final Color videoContainer;
  final Color funTint;
  final Color funContainer;

  static const dark = OndaColors(
    canvas: Color(0xFF100E13),
    surface: Color(0xFF19161E),
    surfaceSubtle: Color(0xFF231F2A),
    surfaceHighlight: Color(0xFF2E2937),
    border: Color(0xFF393343),
    inkPrimary: Color(0xFFF6F1F5),
    inkSecondary: Color(0xFFC8BFCF),
    inkMuted: Color(0xFF938A9B),
    accent: Color(0xFFFFB599),
    accentContainer: Color(0xFF6B2A10),
    onAccentContainer: Color(0xFFFFDBCE),
    live: Color(0xFF7CE0B6),
    liveContainer: Color(0xFF104A36),
    warning: Color(0xFFF2C96B),
    destructive: Color(0xFFFF8989),
    lectureTint: Color(0xFFA9C7FF),
    lectureContainer: Color(0xFF1C3566),
    podcastTint: Color(0xFFFFB599),
    podcastContainer: Color(0xFF5A2510),
    videoTint: Color(0xFF7CE0B6),
    videoContainer: Color(0xFF124634),
    funTint: Color(0xFFE3B8FF),
    funContainer: Color(0xFF472162),
  );

  static OndaColors forConfig({
    required Brightness brightness,
    required OndaAccent accentSeed,
    required bool amoledBlack,
  }) {
    final seed = ColorScheme.fromSeed(
      seedColor: accentSeed.swatch,
      brightness: brightness,
    );

    if (brightness == Brightness.dark) {
      final canvas = amoledBlack ? const Color(0xFF000000) : const Color(0xFF100E13);
      final surface = amoledBlack ? const Color(0xFF0C0B0F) : const Color(0xFF19161E);
      final subtle = amoledBlack ? const Color(0xFF16141B) : const Color(0xFF231F2A);
      final highlight = amoledBlack ? const Color(0xFF211E28) : const Color(0xFF2E2937);
      return dark.copyWith(
        canvas: canvas,
        surface: surface,
        surfaceSubtle: subtle,
        surfaceHighlight: highlight,
        accent: seed.primary,
        accentContainer: seed.primaryContainer,
        onAccentContainer: seed.onPrimaryContainer,
        podcastTint: seed.primary,
        podcastContainer: seed.primaryContainer,
      );
    }

    return OndaColors(
      canvas: const Color(0xFFFBF7F9),
      surface: const Color(0xFFF3EEF2),
      surfaceSubtle: const Color(0xFFEAE3EA),
      surfaceHighlight: const Color(0xFFE0D8E2),
      border: const Color(0xFFD0C6D3),
      inkPrimary: const Color(0xFF1D1A20),
      inkSecondary: const Color(0xFF4D4652),
      inkMuted: const Color(0xFF746B7A),
      accent: seed.primary,
      accentContainer: seed.primaryContainer,
      onAccentContainer: seed.onPrimaryContainer,
      live: const Color(0xFF0F7A53),
      liveContainer: const Color(0xFFC5F2DD),
      warning: const Color(0xFF8C6200),
      destructive: const Color(0xFFB83232),
      lectureTint: const Color(0xFF22509E),
      lectureContainer: const Color(0xFFD6E3FF),
      podcastTint: seed.primary,
      podcastContainer: seed.primaryContainer,
      videoTint: const Color(0xFF0F6B4A),
      videoContainer: const Color(0xFFC4F0DC),
      funTint: const Color(0xFF6B3296),
      funContainer: const Color(0xFFF0DBFF),
    );
  }

  Color get accentSoft => accent.withValues(alpha: 0.16);
  Color get liveSoft => live.withValues(alpha: 0.16);
  Color get warningSoft => warning.withValues(alpha: 0.16);
  Color get destructiveSoft => destructive.withValues(alpha: 0.16);

  @override
  OndaColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceSubtle,
    Color? surfaceHighlight,
    Color? border,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkMuted,
    Color? accent,
    Color? accentContainer,
    Color? onAccentContainer,
    Color? live,
    Color? liveContainer,
    Color? warning,
    Color? destructive,
    Color? lectureTint,
    Color? lectureContainer,
    Color? podcastTint,
    Color? podcastContainer,
    Color? videoTint,
    Color? videoContainer,
    Color? funTint,
    Color? funContainer,
  }) {
    return OndaColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfaceHighlight: surfaceHighlight ?? this.surfaceHighlight,
      border: border ?? this.border,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      accent: accent ?? this.accent,
      accentContainer: accentContainer ?? this.accentContainer,
      onAccentContainer: onAccentContainer ?? this.onAccentContainer,
      live: live ?? this.live,
      liveContainer: liveContainer ?? this.liveContainer,
      warning: warning ?? this.warning,
      destructive: destructive ?? this.destructive,
      lectureTint: lectureTint ?? this.lectureTint,
      lectureContainer: lectureContainer ?? this.lectureContainer,
      podcastTint: podcastTint ?? this.podcastTint,
      podcastContainer: podcastContainer ?? this.podcastContainer,
      videoTint: videoTint ?? this.videoTint,
      videoContainer: videoContainer ?? this.videoContainer,
      funTint: funTint ?? this.funTint,
      funContainer: funContainer ?? this.funContainer,
    );
  }

  @override
  OndaColors lerp(ThemeExtension<OndaColors>? other, double t) {
    if (other is! OndaColors) return this;
    return OndaColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfaceHighlight: Color.lerp(surfaceHighlight, other.surfaceHighlight, t)!,
      border: Color.lerp(border, other.border, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentContainer: Color.lerp(accentContainer, other.accentContainer, t)!,
      onAccentContainer:
          Color.lerp(onAccentContainer, other.onAccentContainer, t)!,
      live: Color.lerp(live, other.live, t)!,
      liveContainer: Color.lerp(liveContainer, other.liveContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      lectureTint: Color.lerp(lectureTint, other.lectureTint, t)!,
      lectureContainer: Color.lerp(lectureContainer, other.lectureContainer, t)!,
      podcastTint: Color.lerp(podcastTint, other.podcastTint, t)!,
      podcastContainer: Color.lerp(podcastContainer, other.podcastContainer, t)!,
      videoTint: Color.lerp(videoTint, other.videoTint, t)!,
      videoContainer: Color.lerp(videoContainer, other.videoContainer, t)!,
      funTint: Color.lerp(funTint, other.funTint, t)!,
      funContainer: Color.lerp(funContainer, other.funContainer, t)!,
    );
  }
}

extension OndaColorsContext on BuildContext {
  OndaColors get onda =>
      Theme.of(this).extension<OndaColors>() ?? OndaColors.dark;
}
