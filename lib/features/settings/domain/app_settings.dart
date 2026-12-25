import 'package:material_ui/material_ui.dart';

import '../../media/domain/media_models.dart';
import '../../media/domain/subtitle_models.dart';

enum OndaAccent {
  coral,
  emerald,
  iris,
  amber,
  rose;

  String get label => switch (this) {
        OndaAccent.coral => 'Coral',
        OndaAccent.emerald => 'Emerald',
        OndaAccent.iris => 'Iris',
        OndaAccent.amber => 'Amber',
        OndaAccent.rose => 'Rose',
      };

  Color get swatch => switch (this) {
        OndaAccent.coral => const Color(0xFFFF8C61),
        OndaAccent.emerald => const Color(0xFF39C992),
        OndaAccent.iris => const Color(0xFF9C8CFF),
        OndaAccent.amber => const Color(0xFFF0B84B),
        OndaAccent.rose => const Color(0xFFFF7AA2),
      };

  static OndaAccent fromKey(String? raw) =>
      OndaAccent.values.firstWhere((v) => v.name == raw, orElse: () => coral);
}

enum AudioQualityPref {
  highest,
  balanced,
  voiceSaver;

  String get label => switch (this) {
        AudioQualityPref.highest => 'Highest',
        AudioQualityPref.balanced => '128 kbps',
        AudioQualityPref.voiceSaver => '64 kbps',
      };

  static AudioQualityPref fromKey(String? raw) =>
      AudioQualityPref.values.firstWhere(
        (v) => v.name == raw,
        orElse: () => highest,
      );
}

enum VideoQualityPref {
  p1080,
  p720,
  p360;

  String get label => switch (this) {
        VideoQualityPref.p1080 => '1080p',
        VideoQualityPref.p720 => '720p',
        VideoQualityPref.p360 => '360p',
      };

  int get targetHeight => switch (this) {
        VideoQualityPref.p1080 => 1080,
        VideoQualityPref.p720 => 720,
        VideoQualityPref.p360 => 360,
      };

  static VideoQualityPref fromKey(String? raw) =>
      VideoQualityPref.values.firstWhere(
        (v) => v.name == raw,
        orElse: () => p720,
      );
}

const List<String> kSponsorBlockCategories = [
  'sponsor',
  'intro',
  'outro',
  'selfpromo',
  'interaction',
];

const Map<String, String> kDefaultSponsorBlockModes = {
  'sponsor': 'autoSkip',
  'intro': 'prompt',
  'outro': 'prompt',
  'selfpromo': 'prompt',
  'interaction': 'off',
};

@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.dark,
    this.accent = OndaAccent.coral,
    this.amoledBlack = false,
    this.customDownloadPath,
    this.autoSubfolders = true,
    this.defaultDownloadFormat = DownloadFormat.audio,
    this.defaultAudioQuality = AudioQualityPref.highest,
    this.defaultVideoQuality = VideoQualityPref.p720,
    this.defaultSpeed = 1.0,
    this.defaultEqPreset = EqPreset.flat,
    this.preampDb = 0,
    this.autoResume = true,
    this.autoPlayNext = true,
    this.dataSaverEnabled = true,
    this.streamCacheMb = 250,
    this.subtitleTargetLang = 'ar',
    this.subtitleDisplayMode = SubtitleDisplayMode.bilingual,
    this.autoFetchSubtitles = true,
    this.mlKitWifiOnly = true,
    this.videoWifiQuality = VideoQualityPref.p720,
    this.videoCellularQuality = VideoQualityPref.p360,
    this.videoPreferCodec = 'auto',
    this.videoSkipSeconds = 10,
    this.subtitleFontSize = 16.0,
    this.subtitleBgOpacity = 0.72,
    this.wifiOnlyAutoRetry = false,
    this.autoBackupEnabled = true,
    this.sponsorBlockCategories = kDefaultSponsorBlockModes,
  });

  final ThemeMode themeMode;
  final OndaAccent accent;
  final bool amoledBlack;
  final String? customDownloadPath;
  final bool autoSubfolders;
  final DownloadFormat defaultDownloadFormat;
  final AudioQualityPref defaultAudioQuality;
  final VideoQualityPref defaultVideoQuality;
  final double defaultSpeed;
  final EqPreset defaultEqPreset;
  final int preampDb;
  final bool autoResume;
  final bool autoPlayNext;
  final bool dataSaverEnabled;
  final int streamCacheMb;
  final String subtitleTargetLang;
  final SubtitleDisplayMode subtitleDisplayMode;
  final bool autoFetchSubtitles;
  final bool mlKitWifiOnly;
  final VideoQualityPref videoWifiQuality;
  final VideoQualityPref videoCellularQuality;
  final String videoPreferCodec; // 'auto' | 'h264' | 'vp9'
  final int videoSkipSeconds;
  final double subtitleFontSize;
  final double subtitleBgOpacity;
  final bool wifiOnlyAutoRetry;
  final bool autoBackupEnabled;
  final Map<String, String> sponsorBlockCategories;

  AppSettings copyWith({
    ThemeMode? themeMode,
    OndaAccent? accent,
    bool? amoledBlack,
    String? customDownloadPath,
    bool clearCustomDownloadPath = false,
    bool? autoSubfolders,
    DownloadFormat? defaultDownloadFormat,
    AudioQualityPref? defaultAudioQuality,
    VideoQualityPref? defaultVideoQuality,
    double? defaultSpeed,
    EqPreset? defaultEqPreset,
    int? preampDb,
    bool? autoResume,
    bool? autoPlayNext,
    bool? dataSaverEnabled,
    int? streamCacheMb,
    String? subtitleTargetLang,
    SubtitleDisplayMode? subtitleDisplayMode,
    bool? autoFetchSubtitles,
    bool? mlKitWifiOnly,
    VideoQualityPref? videoWifiQuality,
    VideoQualityPref? videoCellularQuality,
    String? videoPreferCodec,
    int? videoSkipSeconds,
    double? subtitleFontSize,
    double? subtitleBgOpacity,
    bool? wifiOnlyAutoRetry,
    bool? autoBackupEnabled,
    Map<String, String>? sponsorBlockCategories,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      accent: accent ?? this.accent,
      amoledBlack: amoledBlack ?? this.amoledBlack,
      customDownloadPath: clearCustomDownloadPath
          ? null
          : (customDownloadPath ?? this.customDownloadPath),
      autoSubfolders: autoSubfolders ?? this.autoSubfolders,
      defaultDownloadFormat:
          defaultDownloadFormat ?? this.defaultDownloadFormat,
      defaultAudioQuality: defaultAudioQuality ?? this.defaultAudioQuality,
      defaultVideoQuality: defaultVideoQuality ?? this.defaultVideoQuality,
      defaultSpeed: defaultSpeed ?? this.defaultSpeed,
      defaultEqPreset: defaultEqPreset ?? this.defaultEqPreset,
      preampDb: preampDb ?? this.preampDb,
      autoResume: autoResume ?? this.autoResume,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      dataSaverEnabled: dataSaverEnabled ?? this.dataSaverEnabled,
      streamCacheMb: streamCacheMb ?? this.streamCacheMb,
      subtitleTargetLang: subtitleTargetLang ?? this.subtitleTargetLang,
      subtitleDisplayMode: subtitleDisplayMode ?? this.subtitleDisplayMode,
      autoFetchSubtitles: autoFetchSubtitles ?? this.autoFetchSubtitles,
      mlKitWifiOnly: mlKitWifiOnly ?? this.mlKitWifiOnly,
      videoWifiQuality: videoWifiQuality ?? this.videoWifiQuality,
      videoCellularQuality: videoCellularQuality ?? this.videoCellularQuality,
      videoPreferCodec: videoPreferCodec ?? this.videoPreferCodec,
      videoSkipSeconds: videoSkipSeconds ?? this.videoSkipSeconds,
      subtitleFontSize: subtitleFontSize ?? this.subtitleFontSize,
      subtitleBgOpacity: subtitleBgOpacity ?? this.subtitleBgOpacity,
      wifiOnlyAutoRetry: wifiOnlyAutoRetry ?? this.wifiOnlyAutoRetry,
      autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
      sponsorBlockCategories:
          sponsorBlockCategories ?? this.sponsorBlockCategories,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'accent': accent.name,
        'amoledBlack': amoledBlack,
        'customDownloadPath': customDownloadPath,
        'autoSubfolders': autoSubfolders,
        'defaultDownloadFormat': defaultDownloadFormat.name,
        'defaultAudioQuality': defaultAudioQuality.name,
        'defaultVideoQuality': defaultVideoQuality.name,
        'defaultSpeed': defaultSpeed,
        'defaultEqPreset': defaultEqPreset.name,
        'preampDb': preampDb,
        'autoResume': autoResume,
        'autoPlayNext': autoPlayNext,
        'dataSaverEnabled': dataSaverEnabled,
        'streamCacheMb': streamCacheMb,
        'subtitleTargetLang': subtitleTargetLang,
        'subtitleDisplayMode': subtitleDisplayMode.name,
        'autoFetchSubtitles': autoFetchSubtitles,
        'mlKitWifiOnly': mlKitWifiOnly,
        'videoWifiQuality': videoWifiQuality.name,
        'videoCellularQuality': videoCellularQuality.name,
        'videoPreferCodec': videoPreferCodec,
        'videoSkipSeconds': videoSkipSeconds,
        'subtitleFontSize': subtitleFontSize,
        'subtitleBgOpacity': subtitleBgOpacity,
        'wifiOnlyAutoRetry': wifiOnlyAutoRetry,
        'autoBackupEnabled': autoBackupEnabled,
        'sponsorBlockCategories': sponsorBlockCategories,
      };

  static Map<String, String> _parseSponsorBlock(dynamic raw) {
    final result = Map<String, String>.from(kDefaultSponsorBlockModes);
    if (raw is Map) {
      for (final cat in kSponsorBlockCategories) {
        final v = raw[cat]?.toString();
        if (v == 'off' || v == 'prompt' || v == 'autoSkip') {
          result[cat] = v!;
        }
      }
    }
    return Map<String, String>.unmodifiable(result);
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final modeName = json['themeMode'] as String?;
    final mode = switch (modeName) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    final eqName = json['defaultEqPreset'] as String?;
    final eq = EqPreset.values.firstWhere(
      (e) => e.name == eqName,
      orElse: () => EqPreset.flat,
    );
    final rawCodec = (json['videoPreferCodec'] as String?) ?? 'auto';
    final codec = (rawCodec == 'h264' || rawCodec == 'vp9') ? rawCodec : 'auto';
    return AppSettings(
      themeMode: mode,
      accent: OndaAccent.fromKey(json['accent'] as String?),
      amoledBlack: (json['amoledBlack'] as bool?) ?? false,
      customDownloadPath: json['customDownloadPath'] as String?,
      autoSubfolders: (json['autoSubfolders'] as bool?) ?? true,
      defaultDownloadFormat:
          DownloadFormat.fromKey(json['defaultDownloadFormat'] as String?),
      defaultAudioQuality:
          AudioQualityPref.fromKey(json['defaultAudioQuality'] as String?),
      defaultVideoQuality:
          VideoQualityPref.fromKey(json['defaultVideoQuality'] as String?),
      defaultSpeed: ((json['defaultSpeed'] as num?)?.toDouble() ?? 1.0)
          .clamp(0.75, 2.0),
      defaultEqPreset: eq,
      preampDb: ((json['preampDb'] as num?)?.toInt() ?? 0).clamp(0, 9),
      autoResume: (json['autoResume'] as bool?) ?? true,
      autoPlayNext: (json['autoPlayNext'] as bool?) ?? true,
      dataSaverEnabled: (json['dataSaverEnabled'] as bool?) ?? true,
      streamCacheMb: ((json['streamCacheMb'] as num?)?.toInt() ?? 250)
          .clamp(50, 2048),
      subtitleTargetLang: (json['subtitleTargetLang'] as String?) ?? 'ar',
      subtitleDisplayMode: SubtitleDisplayMode.fromKey(
        json['subtitleDisplayMode'] as String?,
      ),
      autoFetchSubtitles: (json['autoFetchSubtitles'] as bool?) ?? true,
      mlKitWifiOnly: (json['mlKitWifiOnly'] as bool?) ?? true,
      videoWifiQuality:
          VideoQualityPref.fromKey(json['videoWifiQuality'] as String?),
      videoCellularQuality: json['videoCellularQuality'] != null
          ? VideoQualityPref.fromKey(json['videoCellularQuality'] as String?)
          : VideoQualityPref.p360,
      videoPreferCodec: codec,
      videoSkipSeconds:
          ((json['videoSkipSeconds'] as num?)?.toInt() ?? 10).clamp(5, 60),
      subtitleFontSize:
          ((json['subtitleFontSize'] as num?)?.toDouble() ?? 16.0)
              .clamp(12.0, 28.0),
      subtitleBgOpacity:
          ((json['subtitleBgOpacity'] as num?)?.toDouble() ?? 0.72)
              .clamp(0.0, 1.0),
      wifiOnlyAutoRetry: (json['wifiOnlyAutoRetry'] as bool?) ?? false,
      autoBackupEnabled: (json['autoBackupEnabled'] as bool?) ?? true,
      sponsorBlockCategories: _parseSponsorBlock(json['sponsorBlockCategories']),
    );
  }
}

@immutable
class StorageTelemetry {
  const StorageTelemetry({
    required this.downloadPath,
    required this.cacheBytes,
    this.streamCacheBytes = 0,
    required this.downloadsBytes,
    required this.freeBytes,
  });

  final String downloadPath;
  final int cacheBytes;
  final int streamCacheBytes;
  final int downloadsBytes;
  final int freeBytes;

  static const empty = StorageTelemetry(
    downloadPath: 'Downloads/Onda',
    cacheBytes: 0,
    streamCacheBytes: 0,
    downloadsBytes: 0,
    freeBytes: 0,
  );
}
