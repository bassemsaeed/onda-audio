import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../media/domain/media_models.dart';
import '../../../media/presentation/providers/media_providers.dart';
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
          // LISTS & BACKUP ON DISK
          // -----------------------------------------------------------------
          const _SectionHeader(label: 'Lists & Disk Backup'),
          _GroupedTile(
            index: 0,
            count: 3,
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
                      Text('Save Lists to Disk', style: text.titleSmall),
                      Text(
                        '$listsCount lists · $bookmarksCount moments (JSON)',
                        style: text.labelSmall,
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    try {
                      final content = notifier.buildBackupJson();
                      final now = DateTime.now();
                      final stamp =
                          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
                      final savedUri = await ref
                          .read(nativeBridgeProvider)
                          .exportBackupJson(
                            fileName: 'onda_lists_$stamp.json',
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
            index: 1,
            count: 3,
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
                      Text('Import Lists from Disk', style: text.titleSmall),
                      Text(
                        'Restore JSON backup without losing existing items',
                        style: text.labelSmall,
                      ),
                    ],
                  ),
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
                  child: const Text('Import'),
                ),
              ],
            ),
          ),
          _GroupedTile(
            index: 2,
            count: 3,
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
                    Text('v1.3.0', style: text.labelMedium),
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
