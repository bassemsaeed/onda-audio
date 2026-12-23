import 'package:material_ui/material_ui.dart';

/// Calibrated 90/10 dark-first color system for Onda.
/// 90% warm obsidian neutrals with subtle tonal elevation;
/// 10% purposeful acoustic vermilion and semantic telemetry accents.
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
    required this.live,
    required this.warning,
    required this.destructive,
    required this.lectureTint,
    required this.podcastTint,
    required this.videoTint,
    required this.funTint,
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
  final Color live;
  final Color warning;
  final Color destructive;
  final Color lectureTint;
  final Color podcastTint;
  final Color videoTint;
  final Color funTint;

  static const dark = OndaColors(
    canvas: Color(0xFF0D0E11),
    surface: Color(0xFF15171C),
    surfaceSubtle: Color(0xFF1D2027),
    surfaceHighlight: Color(0xFF262A34),
    border: Color(0xFF282C36),
    inkPrimary: Color(0xFFF2F0EC),
    inkSecondary: Color(0xFF9B9EA8),
    inkMuted: Color(0xFF666A76),
    accent: Color(0xFFE87A48),
    live: Color(0xFF34C78A),
    warning: Color(0xFFE5B55C),
    destructive: Color(0xFFE05D5D),
    lectureTint: Color(0xFF6B9BF2),
    podcastTint: Color(0xFFE87A48),
    videoTint: Color(0xFF34C78A),
    funTint: Color(0xFFD182E8),
  );

  Color get accentSoft => accent.withValues(alpha: 0.14);
  Color get liveSoft => live.withValues(alpha: 0.14);
  Color get warningSoft => warning.withValues(alpha: 0.14);
  Color get destructiveSoft => destructive.withValues(alpha: 0.14);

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
    Color? live,
    Color? warning,
    Color? destructive,
    Color? lectureTint,
    Color? podcastTint,
    Color? videoTint,
    Color? funTint,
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
      live: live ?? this.live,
      warning: warning ?? this.warning,
      destructive: destructive ?? this.destructive,
      lectureTint: lectureTint ?? this.lectureTint,
      podcastTint: podcastTint ?? this.podcastTint,
      videoTint: videoTint ?? this.videoTint,
      funTint: funTint ?? this.funTint,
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
      live: Color.lerp(live, other.live, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      lectureTint: Color.lerp(lectureTint, other.lectureTint, t)!,
      podcastTint: Color.lerp(podcastTint, other.podcastTint, t)!,
      videoTint: Color.lerp(videoTint, other.videoTint, t)!,
      funTint: Color.lerp(funTint, other.funTint, t)!,
    );
  }
}

extension OndaColorsContext on BuildContext {
  OndaColors get onda => Theme.of(this).extension<OndaColors>() ?? OndaColors.dark;
}
