import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../media/domain/media_models.dart';
import '../../../media/domain/subtitle_models.dart';
import '../../../media/presentation/providers/media_providers.dart';
import '../../../media/presentation/providers/subtitle_provider.dart';
import '../../domain/app_settings.dart';
import '../providers/settings_provider.dart';

/// Material 3 Expressive Settings page covering:
/// 1. Theme mode (System / Light / Dark), live Accent color seed & AMOLED black
/// 2. Download storage folder (Public Downloads / Music / App / Custom SAF picker)
/// 3. Default format, audio/video quality & subfolder organization
/// 4. Playback defaults (speed, native EQ preset, auto-resume, auto-play next)
/// 5. Save & Import Lists/Bookmarks/Settings JSON backup on disk + Reset
/// 6. Cache clearing & native Kotlin engine telemetry
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final storageAsync = ref.watch(storageTelemetryProvider);
    final engineAsync = ref.watch(nativeEngineInfoProvider);
    final listsCount = ref.watch(mediaListsProvider.select((l) => l.length));
    final bookmarksCount =
        ref.watch(bookmarksProvider.select((b) => b.length));

    void showSnack(String msg) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Settings', style: text.headlineSmall),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        physics: const BouncingScrollPhysics(),
        children: [
          // -----------------------------------------------------------------
          // APPEARANCE
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Appearance'),
          _GroupedTile(
            index: 0,
            count: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme', style: text.titleSmall),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(LucideIcons.smartphone, size: 15),
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(LucideIcons.sun, size: 15),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(LucideIcons.moon, size: 15),
                        label: Text('Dark'),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (set) {
                      HapticFeedback.selectionClick();
                      notifier.setThemeMode(set.first);
                    },
                  ),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Accent Color', style: text.titleSmall),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: OndaAccent.values.map((accent) {
                    final selected = settings.accent == accent;
                    return Tooltip(
                      message: accent.label,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          notifier.setAccent(accent);
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 44,
                            height: 44,
                            decoration: ShapeDecoration(
                              color: accent.swatch,
                              shape: selected
                                  ? MaterialShapeBorder(
                                      shape: MaterialShapes.cookie9Sided,
                                    )
                                  : MaterialShapeBorder(
                                      shape: MaterialShapes.circle,
                                    ),
                            ),
                            child: selected
                                ? Icon(
                                    LucideIcons.check,
                                    size: 18,
                                    color: c.canvas,
                                  )
                                : null,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            accent.label,
                            style: text.labelSmall?.copyWith(
                              color: selected ? c.inkPrimary : c.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 3,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('AMOLED Pure Black', style: text.titleSmall),
              subtitle: Text('Pitch-black canvas in dark mode', style: text.bodySmall),
              value: settings.amoledBlack,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setAmoledBlack(v);
              },
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // DOWNLOADS & STORAGE
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Downloads & Storage'),
          _GroupedTile(
            index: 0,
            count: 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showFolderPickerSheet(context, ref),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: ShapeDecoration(
                      color: scheme.primaryContainer,
                      shape: MaterialShapeBorder(
                        shape: MaterialShapes.cookie7Sided,
                      ),
                    ),
                    child: Icon(
                      LucideIcons.folderOpen,
                      size: 18,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Download Location', style: text.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          settings.customDownloadPath ??
                              switch (storageAsync) {
                                AsyncData(:final value) => value.downloadPath,
                                _ => 'Downloads/Onda',
                              },
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 18,
                    color: c.inkMuted,
                  ),
                ],
              ),
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Default Format', style: text.titleSmall),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<DownloadFormat>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: DownloadFormat.audio,
                        icon: Icon(LucideIcons.headphones, size: 15),
                        label: Text('Audio'),
                      ),
                      ButtonSegment(
                        value: DownloadFormat.video,
                        icon: Icon(LucideIcons.film, size: 15),
                        label: Text('Video'),
                      ),
                    ],
                    selected: {settings.defaultDownloadFormat},
                    onSelectionChanged: (set) {
                      HapticFeedback.selectionClick();
                      notifier.setDefaultDownloadFormat(set.first);
                    },
                  ),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Default Quality', style: text.titleSmall),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...AudioQualityPref.values.map(
                      (q) => ChoiceChip(
                        label: Text('Audio · ${q.label}'),
                        selected: settings.defaultAudioQuality == q,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          notifier.setDefaultAudioQuality(q);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...VideoQualityPref.values.map(
                      (q) => ChoiceChip(
                        label: Text('Video · ${q.label}'),
                        selected: settings.defaultVideoQuality == q,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          notifier.setDefaultVideoQuality(q);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 3,
            count: 5,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-Categorize Folders', style: text.titleSmall),
              subtitle: Text('Sort into lecture, podcast, video & fun folders', style: text.bodySmall),
              value: settings.autoSubfolders,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setAutoSubfolders(v);
              },
            ),
          ),
          _GroupedTile(
            index: 4,
            count: 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                HapticFeedback.mediumImpact();
                final freed =
                    await ref.read(nativeBridgeProvider).clearTempCache();
                ref.invalidate(storageTelemetryProvider);
                if (!context.mounted) return;
                showSnack('Cleared ${OndaFormatters.bytes(freed)} cache');
              },
              child: Row(
                children: [
                  Icon(LucideIcons.broom, size: 19, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Clear Cache', style: text.titleSmall),
                        Text(
                          switch (storageAsync) {
                            AsyncData(:final value) =>
                              '${OndaFormatters.bytes(value.cacheBytes)} temp · ${OndaFormatters.bytes(value.freeBytes)} free',
                            _ => 'Checking storage...',
                          },
                          style: text.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () async {
                      HapticFeedback.mediumImpact();
                      final freed =
                          await ref.read(nativeBridgeProvider).clearTempCache();
                      ref.invalidate(storageTelemetryProvider);
                      if (!context.mounted) return;
                      showSnack('Cleared ${OndaFormatters.bytes(freed)} cache');
                    },
                    child: const Text('Clean'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // PLAYBACK
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Playback'),
          _GroupedTile(
            index: 0,
            count: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Default Speed', style: text.titleSmall),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: const [0.75, 1.0, 1.25, 1.5, 2.0].map((spd) {
                    final label =
                        '${spd == spd.roundToDouble() ? spd.toStringAsFixed(0) : spd}×';
                    return ChoiceChip(
                      label: Text(label),
                      selected: (settings.defaultSpeed - spd).abs() < 0.05,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setDefaultSpeed(spd);
                      },
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Default EQ Preset', style: text.titleSmall),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: EqPreset.values.map((preset) {
                    return ChoiceChip(
                      label: Text(preset.label),
                      selected: settings.defaultEqPreset == preset,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setDefaultEqPreset(preset);
                      },
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 14),
                Text('Volume Boost (Preamp)', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: const [0, 3, 6, 9].map((db) {
                    return ChoiceChip(
                      label: Text(db == 0 ? 'Off' : '+$db dB'),
                      selected: settings.preampDb == db,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setPreampDb(db);
                      },
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 4,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-Resume', style: text.titleSmall),
              subtitle: Text('Remember playback position per track', style: text.bodySmall),
              value: settings.autoResume,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setAutoResume(v);
              },
            ),
          ),
          _GroupedTile(
            index: 3,
            count: 4,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-Play Next', style: text.titleSmall),
              subtitle: Text('Advance automatically through queue & lists', style: text.bodySmall),
              value: settings.autoPlayNext,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setAutoPlayNext(v);
              },
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // DATA SAVER
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Data Saver'),
          _GroupedTile(
            index: 0,
            count: 2,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Smart Data Saver', style: text.titleSmall),
              subtitle: Text(
                'Opus-first audio (~50% less data), compact thumbnails & adaptive cellular buffer',
                style: text.bodySmall,
              ),
              value: settings.dataSaverEnabled,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setDataSaverEnabled(v);
              },
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Stream Cache Limit', style: text.titleSmall),
                    const Spacer(),
                    Text(
                      switch (storageAsync) {
                        AsyncData(:final value) =>
                          '${OndaFormatters.bytes(value.streamCacheBytes)} used',
                        _ => 'LRU cache',
                      },
                      style: text.labelSmall,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: const [100, 250, 500, 1024].map((mb) {
                          final label = mb >= 1024 ? '1 GB' : '$mb MB';
                          return ChoiceChip(
                            label: Text(label),
                            selected: settings.streamCacheMb == mb,
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              notifier.setStreamCacheMb(mb);
                            },
                          );
                        }).toList(growable: false),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Clear stream cache',
                      onPressed: () async {
                        HapticFeedback.mediumImpact();
                        final freed = await ref
                            .read(nativeBridgeProvider)
                            .clearStreamCache();
                        ref.invalidate(storageTelemetryProvider);
                        if (!context.mounted) return;
                        showSnack(
                          'Cleared ${OndaFormatters.bytes(freed)} stream cache',
                        );
                      },
                      icon: const Icon(LucideIcons.trash2, size: 17),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // SUBTITLES & TRANSLATION
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Subtitles & Translation'),
          _GroupedTile(
            index: 0,
            count: 5,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-Load Captions', style: text.titleSmall),
              subtitle: Text(
                'Fetch tiny caption text (~30 KB/hr) for live transcript',
                style: text.bodySmall,
              ),
              value: settings.autoFetchSubtitles,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setAutoFetchSubtitles(v);
              },
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showLanguagePickerSheet(context, ref),
              child: Row(
                children: [
                  Icon(LucideIcons.languages, size: 19, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Default Language', style: text.titleSmall),
                        Text(
                          kSupportedSubtitleLangs
                              .firstWhere(
                                (l) => l.code == settings.subtitleTargetLang,
                                orElse: () => kSupportedSubtitleLangs.first,
                              )
                              .nativeLabel,
                          style: text.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.chevronRight, size: 18, color: c.inkMuted),
                ],
              ),
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Transcript Layout', style: text.titleSmall),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<SubtitleDisplayMode>(
                    showSelectedIcon: false,
                    segments: SubtitleDisplayMode.values
                        .map(
                          (m) => ButtonSegment(
                            value: m,
                            label: Text(m.label),
                          ),
                        )
                        .toList(growable: false),
                    selected: {settings.subtitleDisplayMode},
                    onSelectionChanged: (set) {
                      HapticFeedback.selectionClick();
                      notifier.setSubtitleDisplayMode(set.first);
                    },
                  ),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 3,
            count: 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showMlKitModelsSheet(context, ref),
              child: Row(
                children: [
                  Icon(LucideIcons.downloadCloud, size: 19, color: scheme.secondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Offline Language Packs', style: text.titleSmall),
                        Consumer(
                          builder: (_, r, _) {
                            final packs = r.watch(mlKitModelsProvider).value ?? const [];
                            return Text(
                              packs.isEmpty
                                  ? 'ML Kit · Free, zero server (~30 MB/lang)'
                                  : 'Installed: ${packs.map((p) => p.toUpperCase()).join(', ')}',
                              style: text.labelSmall,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.chevronRight, size: 18, color: c.inkMuted),
                ],
              ),
            ),
          ),
          _GroupedTile(
            index: 4,
            count: 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _showAiKeyDialog(context, ref),
              child: Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 19, color: scheme.tertiary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('AI Polish Key (Optional)', style: text.titleSmall),
                        Consumer(
                          builder: (_, r, _) {
                            final saved = r.watch(hasAiKeyProvider).value ?? false;
                            return Text(
                              saved
                                  ? 'Gemini key saved securely in Keystore'
                                  : 'Optional BYOK Gemini key for natural phrasing',
                              style: text.labelSmall,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  Icon(LucideIcons.chevronRight, size: 18, color: c.inkMuted),
                ],
              ),
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // VIDEO PLAYER & SPONSORBLOCK
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Video & SponsorBlock'),
          _GroupedTile(
            index: 0,
            count: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Auto Quality (Wi-Fi)', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: VideoQualityPref.values.map((q) {
                    return ChoiceChip(
                      label: Text(q.label),
                      selected: settings.videoWifiQuality == q,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setVideoWifiQuality(q);
                      },
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 12),
                Text('Auto Quality (Mobile Data)', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: VideoQualityPref.values.map((q) {
                    return ChoiceChip(
                      label: Text(q.label),
                      selected: settings.videoCellularQuality == q,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setVideoCellularQuality(q);
                      },
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 12),
                Text('Preferred Codec', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: const [
                    ('auto', 'Auto'),
                    ('h264', 'H.264'),
                    ('vp9', 'VP9 / AV1'),
                  ].map((entry) {
                    return ChoiceChip(
                      label: Text(entry.$2),
                      selected: settings.videoPreferCodec == entry.$1,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setVideoPreferCodec(entry.$1);
                      },
                    );
                  }).toList(growable: false),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Double-Tap Skip', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: const [5, 10, 15, 30].map((sec) {
                    return ChoiceChip(
                      label: Text('${sec}s'),
                      selected: settings.videoSkipSeconds == sec,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        notifier.setVideoSkipSeconds(sec);
                      },
                    );
                  }).toList(growable: false),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text('Subtitle Size', style: text.titleSmall),
                    const Spacer(),
                    Text(
                      '${settings.subtitleFontSize.round()} sp',
                      style: text.labelSmall,
                    ),
                  ],
                ),
                Slider(
                  value: settings.subtitleFontSize,
                  min: 12,
                  max: 28,
                  divisions: 8,
                  onChanged: (v) => notifier.setSubtitleFontSize(v),
                ),
                Row(
                  children: [
                    Text('Subtitle Background', style: text.titleSmall),
                    const Spacer(),
                    Text(
                      '${(settings.subtitleBgOpacity * 100).round()}%',
                      style: text.labelSmall,
                    ),
                  ],
                ),
                Slider(
                  value: settings.subtitleBgOpacity,
                  min: 0.0,
                  max: 1.0,
                  divisions: 10,
                  onChanged: (v) => notifier.setSubtitleBgOpacity(v),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SponsorBlock', style: text.titleSmall),
                const SizedBox(height: 10),
                ...const [
                  ('sponsor', 'Sponsor'),
                  ('intro', 'Intro'),
                  ('outro', 'Outro'),
                  ('selfpromo', 'Self-Promo'),
                  ('interaction', 'Reminders'),
                ].map((cat) {
                  final mode =
                      settings.sponsorBlockCategories[cat.$1] ?? 'off';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(cat.$2, style: text.labelMedium),
                        const SizedBox(height: 5),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<String>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(value: 'off', label: Text('Off')),
                              ButtonSegment(
                                value: 'prompt',
                                label: Text('Prompt'),
                              ),
                              ButtonSegment(
                                value: 'autoSkip',
                                label: Text('Auto'),
                              ),
                            ],
                            selected: {mode},
                            onSelectionChanged: (set) {
                              HapticFeedback.selectionClick();
                              notifier.setSponsorBlockMode(cat.$1, set.first);
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // LISTS & BACKUP ON DISK
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Backup & Auto-Save'),
          _GroupedTile(
            index: 0,
            count: 5,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-Retry on Wi-Fi', style: text.titleSmall),
              subtitle: Text(
                'Resume paused & failed downloads when connected to Wi-Fi',
                style: text.bodySmall,
              ),
              value: settings.wifiOnlyAutoRetry,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setWifiOnlyAutoRetry(v);
              },
            ),
          ),
          _GroupedTile(
            index: 1,
            count: 5,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Auto-Backup to Disk', style: text.titleSmall),
              subtitle: Text(
                'Mirror JSON v2 to Downloads/Onda/backups/ across updates',
                style: text.bodySmall,
              ),
              value: settings.autoBackupEnabled,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                notifier.setAutoBackupEnabled(v);
              },
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 5,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: ShapeDecoration(
                    color: scheme.secondaryContainer,
                    shape: MaterialShapeBorder(shape: MaterialShapes.clover4Leaf),
                  ),
                  child: Icon(
                    LucideIcons.hardDriveDownload,
                    size: 18,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Export Backup (JSON v2)', style: text.titleSmall),
                      Text(
                        '$listsCount lists · $bookmarksCount moments · settings & queue',
                        style: text.labelSmall,
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    try {
                      final content = await notifier.buildBackupJsonAsync();
                      final now = DateTime.now();
                      final stamp =
                          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
                      final savedUri = await ref
                          .read(nativeBridgeProvider)
                          .exportBackupJson(
                            fileName: 'onda_backup_$stamp.json',
                            content: content,
                          );
                      if (!context.mounted) return;
                      showSnack(
                        savedUri != null
                            ? 'Backup saved to disk'
                            : 'Export cancelled',
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      showSnack('Export failed: $e');
                    }
                  },
                  child: const Text('Export'),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 3,
            count: 5,
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: ShapeDecoration(
                    color: scheme.tertiaryContainer,
                    shape: MaterialShapeBorder(shape: MaterialShapes.gem),
                  ),
                  child: Icon(
                    LucideIcons.hardDriveUpload,
                    size: 18,
                    color: scheme.onTertiaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Restore Backup', style: text.titleSmall),
                      Text(
                        'Import JSON v1/v2 or latest auto-backup',
                        style: text.labelSmall,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    try {
                      final count = await notifier.restoreLatestAutoBackup();
                      if (!context.mounted) return;
                      showSnack(
                        count != null
                            ? 'Restored auto-backup ($count lists)'
                            : 'No auto-backup found on disk',
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      showSnack('Restore failed: $e');
                    }
                  },
                  child: const Text('Auto'),
                ),
                FilledButton.tonal(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    try {
                      final raw = await ref
                          .read(nativeBridgeProvider)
                          .importBackupJson();
                      if (raw == null || raw.isEmpty) return;
                      final count = await notifier.restoreFromBackupJson(raw);
                      if (!context.mounted) return;
                      showSnack('Imported $count lists');
                    } catch (e) {
                      if (!context.mounted) return;
                      showSnack('Import failed: $e');
                    }
                  },
                  child: const Text('File'),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 4,
            count: 5,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _confirmReset(context, ref),
              child: Row(
                children: [
                  Icon(LucideIcons.trash2, size: 19, color: c.destructive),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Reset All App Data',
                      style: text.titleSmall?.copyWith(color: c.destructive),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 22),

          // -----------------------------------------------------------------
          // ABOUT & NATIVE STACK
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'About'),
          _GroupedTile(
            index: 0,
            count: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Onda', style: text.titleMedium),
                    const Spacer(),
                    Text('v1.8.0', style: text.labelMedium),
                  ],
                ),
                const SizedBox(height: 8),
                switch (engineAsync) {
                  AsyncData(:final value) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Extractor: ${value.extractor}', style: text.labelSmall),
                        const SizedBox(height: 2),
                        Text('Audio: ${value.player}', style: text.labelSmall),
                        const SizedBox(height: 2),
                        Text('Downloader: ${value.downloader}', style: text.labelSmall),
                      ],
                    ),
                  _ => Text('Loading engine info...', style: text.labelSmall),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showFolderPickerSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final text = Theme.of(ctx).textTheme;
          final notifier = sheetRef.read(settingsProvider.notifier);
          final presets =
              sheetRef.watch(presetPathsProvider).value ?? const <String, String>{};
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Download Folder', style: text.titleLarge),
                const SizedBox(height: 12),
                if (presets['downloads'] != null)
                  ListTile(
                    leading: const Icon(LucideIcons.download),
                    title: const Text('Downloads / Onda'),
                    subtitle: Text(
                      presets['downloads']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () async {
                      await notifier.setDownloadPath(presets['downloads']);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                if (presets['music'] != null)
                  ListTile(
                    leading: const Icon(LucideIcons.music),
                    title: const Text('Music / Onda'),
                    subtitle: Text(
                      presets['music']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () async {
                      await notifier.setDownloadPath(presets['music']);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                if (presets['app'] != null)
                  ListTile(
                    leading: const Icon(LucideIcons.smartphone),
                    title: const Text('App Private Storage'),
                    subtitle: Text(
                      presets['app']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () async {
                      await notifier.setDownloadPath(presets['app']);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                  ),
                ListTile(
                  leading: Icon(
                    LucideIcons.folderPlus,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                  title: const Text('Pick Custom Folder…'),
                  onTap: () async {
                    final picked = await sheetRef
                        .read(nativeBridgeProvider)
                        .pickDownloadFolder();
                    if (picked != null && picked.isNotEmpty) {
                      await notifier.setDownloadPath(picked);
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showLanguagePickerSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final selected = sheetRef.watch(settingsProvider).subtitleTargetLang;
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Text(
                  'Default Subtitle Language',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
              ),
              ...kSupportedSubtitleLangs.map(
                (lang) => ListTile(
                  leading: Icon(
                    LucideIcons.languages,
                    size: 18,
                    color: lang.code == selected
                        ? Theme.of(ctx).colorScheme.primary
                        : null,
                  ),
                  title: Text(lang.nativeLabel),
                  subtitle: Text(lang.label),
                  trailing: lang.code == selected
                      ? Icon(
                          LucideIcons.check,
                          color: Theme.of(ctx).colorScheme.primary,
                        )
                      : null,
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    await sheetRef
                        .read(settingsProvider.notifier)
                        .setSubtitleTargetLang(lang.code);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showMlKitModelsSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const MlKitModelsSheet(),
    );
  }

  void _showAiKeyDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Optional AI Polish Key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Onda translates subtitles for free on-device with ML Kit. Optionally add your own Gemini API key (encrypted in Android Keystore) for natural AI polish.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Gemini API Key',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(nativeBridgeProvider).clearAiKey();
              ref.invalidate(hasAiKeyProvider);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Remove'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await ref.read(nativeBridgeProvider).saveAiKey(controller.text);
              ref.invalidate(hasAiKeyProvider);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  void _confirmReset(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All App Data?'),
        content: const Text(
          'Clears all custom lists, bookmarks, recent searches, and settings. Downloaded media files stay on disk.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              await ref.read(settingsProvider.notifier).resetAllAppData();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _GroupedTile extends StatelessWidget {
  const _GroupedTile({
    required this.index,
    required this.count,
    required this.child,
  });

  final int index;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: index < count - 1 ? 3 : 0),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: expressiveGroupRadius(index, count),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: child,
        ),
      ),
    );
  }
}

class MlKitModelsSheet extends ConsumerStatefulWidget {
  const MlKitModelsSheet({super.key});

  @override
  ConsumerState<MlKitModelsSheet> createState() => _MlKitModelsSheetState();
}

class _MlKitModelsSheetState extends ConsumerState<MlKitModelsSheet> {
  final Set<String> _deleting = {};

  Future<void> _delete(String code) async {
    setState(() => _deleting.add(code));
    try {
      await ref.read(nativeBridgeProvider).deleteMlKitModel(code);
      ref.read(mlKitDownloadsProvider.notifier).dismissStatus(code);
      ref.invalidate(mlKitModelsProvider);
    } finally {
      if (mounted) setState(() => _deleting.remove(code));
    }
  }

  Future<void> _disableWifiOnlyAndRetry(String code) async {
    await ref.read(settingsProvider.notifier).setMlKitWifiOnly(false);
    if (!mounted) return;
    await ref.read(mlKitDownloadsProvider.notifier).startDownload(code);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final wifiOnly = ref.watch(settingsProvider.select((s) => s.mlKitWifiOnly));
    final installed =
        (ref.watch(mlKitModelsProvider).value ?? const <String>[]).toSet();
    final downloads = ref.watch(mlKitDownloadsProvider);
    final activeCount = downloads.values.where((d) => d.isActive).length;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      builder: (ctx, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Offline Language Packs', style: text.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        activeCount > 0
                            ? '$activeCount downloading · ~30 MB each'
                            : '${installed.length} installed · ~30 MB each',
                        style: text.labelSmall?.copyWith(color: c.inkSecondary),
                      ),
                    ],
                  ),
                ),
                if (installed.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: ShapeDecoration(
                      color: c.liveContainer,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'Offline Ready',
                      style: TextStyle(
                        color: c.live,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Helpful online-translation tip so users don't download unnecessarily
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 15, color: c.accent),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Tip: YouTube auto-translated captions already work online without downloading packs.',
                      style: text.bodySmall?.copyWith(
                        color: c.inkSecondary,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          SwitchListTile(
            title: const Text('Wi-Fi Only Downloads'),
            subtitle: const Text('Avoid mobile data when fetching packs'),
            value: wifiOnly,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setMlKitWifiOnly(v),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: kSupportedSubtitleLangs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 9),
              itemBuilder: (_, idx) {
                final lang = kSupportedSubtitleLangs[idx];
                final isInstalled = installed.contains(lang.code);
                final isDeleting = _deleting.contains(lang.code);
                final progress = downloads[lang.code];
                final isActive = progress != null && progress.isActive;
                final isFailed = progress != null && progress.isFailed;

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  decoration: BoxDecoration(
                    color: isActive
                        ? scheme.primaryContainer.withValues(alpha: 0.24)
                        : (isFailed
                            ? c.destructive.withValues(alpha: 0.08)
                            : scheme.surfaceContainerLow),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isActive
                          ? scheme.primary.withValues(alpha: 0.45)
                          : (isFailed
                              ? c.destructive.withValues(alpha: 0.4)
                              : c.border.withValues(alpha: 0.3)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        lang.nativeLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: text.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (isInstalled && !isActive) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: ShapeDecoration(
                                          color: c.liveContainer,
                                          shape: const StadiumBorder(),
                                        ),
                                        child: Text(
                                          'Installed',
                                          style: TextStyle(
                                            color: c.live,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  lang.label,
                                  style: text.bodySmall?.copyWith(
                                    color: c.inkSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isDeleting)
                            const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else if (isActive)
                            TextButton.icon(
                              onPressed: () => ref
                                  .read(mlKitDownloadsProvider.notifier)
                                  .cancelDownload(lang.code),
                              icon: const Icon(LucideIcons.x, size: 15),
                              label: const Text('Cancel'),
                              style: TextButton.styleFrom(
                                foregroundColor: c.inkSecondary,
                                visualDensity: VisualDensity.compact,
                              ),
                            )
                          else if (isInstalled)
                            IconButton(
                              tooltip: 'Remove pack',
                              onPressed: () => _delete(lang.code),
                              icon: Icon(
                                LucideIcons.trash2,
                                size: 18,
                                color: c.destructive,
                              ),
                            )
                          else
                            FilledButton.tonalIcon(
                              onPressed: () => ref
                                  .read(mlKitDownloadsProvider.notifier)
                                  .startDownload(lang.code),
                              icon: const Icon(LucideIcons.download, size: 14),
                              label: const Text('Get'),
                            ),
                        ],
                      ),

                      // Live stage + elapsed timer + progress bar!
                      if (isActive) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                progress.message ?? progress.stageLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${progress.elapsedSec}s',
                              style: text.labelSmall?.copyWith(
                                color: c.inkSecondary,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: TweenAnimationBuilder<double>(
                            duration: const Duration(milliseconds: 550),
                            curve: Curves.easeOutCubic,
                            tween: Tween<double>(
                              begin: 0.04,
                              end: progress.estimatedFraction,
                            ),
                            builder: (_, val, _) => LinearProgressIndicator(
                              value: val,
                              minHeight: 5,
                              backgroundColor:
                                  scheme.onSurface.withValues(alpha: 0.12),
                              color: scheme.primary,
                            ),
                          ),
                        ),
                      ],

                      // Inline actionable failure banner
                      if (isFailed) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              LucideIcons.triangleAlert,
                              size: 14,
                              color: c.destructive,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                progress.error ?? 'Download failed.',
                                style: text.bodySmall?.copyWith(
                                  color: c.destructive,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (progress.isWifiOnlyError)
                              FilledButton.tonal(
                                onPressed: () =>
                                    _disableWifiOnlyAndRetry(lang.code),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Use Mobile Data & Retry'),
                              )
                            else
                              FilledButton.tonal(
                                onPressed: () => ref
                                    .read(mlKitDownloadsProvider.notifier)
                                    .startDownload(lang.code),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: const Text('Retry'),
                              ),
                            TextButton(
                              onPressed: () => ref
                                  .read(mlKitDownloadsProvider.notifier)
                                  .dismissStatus(lang.code),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('Dismiss'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
