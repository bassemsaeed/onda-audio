import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/media_models.dart';
import '../../domain/subtitle_models.dart';
import '../providers/media_providers.dart';
import '../providers/subtitle_provider.dart';

Future<void> showTranscriptSheet(BuildContext context) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (_) => const TranscriptSheet(),
  );
}

class TranscriptSheet extends ConsumerStatefulWidget {
  const TranscriptSheet({super.key});

  @override
  ConsumerState<TranscriptSheet> createState() => _TranscriptSheetState();
}

class _TranscriptSheetState extends ConsumerState<TranscriptSheet> {
  final TextEditingController _searchController = TextEditingController();
  bool _showSearch = false;
  bool _polishing = false;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _saveSubtitleFile(
    TranscriptPayload payload,
    String title, {
    required String extension,
    required bool useTranslated,
  }) async {
    HapticFeedback.mediumImpact();
    final currentId = ref.read(audioPlayerProvider).currentItem?.id;
    final matchingDownload = currentId == null
        ? null
        : ref
            .read(downloadsProvider)
            .where((t) =>
                t.item.id == currentId &&
                switch (t.status) {
                  DownloadCompleted(:final localPath) => localPath.isNotEmpty,
                  _ => false,
                })
            .firstOrNull;
    final siblingPath = switch (matchingDownload?.status) {
      DownloadCompleted(:final localPath) => localPath,
      _ => null,
    };

    final baseStem = matchingDownload != null
        ? matchingDownload.fileName.replaceAll(RegExp(r'\.[^.]+$'), '')
        : title
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]+'), '_')
            .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName =
        '${baseStem.isEmpty ? 'onda_transcript' : baseStem}_${payload.targetLang}.$extension';
    final content = extension == 'txt'
        ? _formatCuesAsTxt(payload.cues, useTranslated: useTranslated)
        : formatCuesAsSrt(payload.cues, useTranslated: useTranslated);

    final savedPath = await ref.read(nativeBridgeProvider).saveSubtitleFile(
          baseFileName: fileName,
          content: content,
          extension: extension,
          category: 'subtitles',
          folderName: matchingDownload?.folderName,
          siblingMediaPath: siblingPath,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          savedPath != null
              ? (siblingPath != null
                  ? 'Saved $fileName next to download'
                  : 'Saved $fileName in Onda/subtitles')
              : 'Could not save subtitle file',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatCuesAsTxt(
    List<SubtitleCue> cues, {
    required bool useTranslated,
  }) {
    final buf = StringBuffer();
    for (final cue in cues) {
      final ts = OndaFormatters.duration(Duration(milliseconds: cue.startMs));
      final body =
          (useTranslated && cue.hasTranslation) ? cue.translatedText! : cue.text;
      buf.writeln('[$ts] $body');
    }
    return buf.toString();
  }

  void _showExportOptions(TranscriptPayload payload, String title) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                'Save subtitles',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ),
            ListTile(
              leading: const Icon(LucideIcons.fileCode),
              title: const Text('Save .srt next to download'),
              subtitle: const Text('Translated captions with timestamps'),
              onTap: () {
                Navigator.of(ctx).pop();
                _saveSubtitleFile(
                  payload,
                  title,
                  extension: 'srt',
                  useTranslated: true,
                );
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.fileText),
              title: const Text('Save .txt notes next to download'),
              subtitle: const Text('Clean readable transcript with timestamps'),
              onTap: () {
                Navigator.of(ctx).pop();
                _saveSubtitleFile(
                  payload,
                  title,
                  extension: 'txt',
                  useTranslated: true,
                );
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.folderOutput),
              title: const Text('Export .srt to custom folder'),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportSrt(payload, title);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportSrt(TranscriptPayload payload, String title) async {
    HapticFeedback.mediumImpact();
    final safeName = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName =
        '${safeName.isEmpty ? 'onda_transcript' : safeName}_${payload.targetLang}.srt';
    final content = formatCuesAsSrt(payload.cues, useTranslated: true);
    try {
      final uri = await ref
          .read(nativeBridgeProvider)
          .exportBackupJson(fileName: fileName, content: content);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(uri != null ? 'Saved $fileName' : 'Export cancelled'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e')),
      );
    }
  }

  Future<void> _runAiPolish() async {
    if (_polishing) return;
    HapticFeedback.mediumImpact();
    setState(() => _polishing = true);
    try {
      await ref.read(activeTranscriptProvider.notifier).polishWithAi();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Transcript polished with AI')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _polishing = false);
    }
  }

  void _pickTargetLang() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        final selected = ref.read(settingsProvider).subtitleTargetLang;
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Text(
                'Translate to',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ),
            ...kSupportedSubtitleLangs.map(
              (lang) => ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                title: Text(lang.nativeLabel),
                subtitle: Text(lang.label),
                trailing: lang.code == selected
                    ? Icon(
                        LucideIcons.check,
                        color: Theme.of(ctx).colorScheme.primary,
                      )
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref
                      .read(settingsProvider.notifier)
                      .setSubtitleTargetLang(lang.code);
                  Navigator.of(ctx).pop();
                },
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    // Scoped selects prevent the entire sheet & header from rebuilding 3×/sec on playback ticks.
    final itemTitle = ref.watch(
      audioPlayerProvider.select((s) => s.currentItem?.title),
    );
    final subtitleTargetLang = ref.watch(
      settingsProvider.select((s) => s.subtitleTargetLang),
    );
    final displayMode = ref.watch(
      settingsProvider.select((s) => s.subtitleDisplayMode),
    );
    final autoFetchSubtitles = ref.watch(
      settingsProvider.select((s) => s.autoFetchSubtitles),
    );
    final transcriptAsync = ref.watch(activeTranscriptProvider);
    final hasAiKey = ref.watch(hasAiKeyProvider).value ?? false;

    final targetLangObj = kSupportedSubtitleLangs.firstWhere(
      (l) => l.code == subtitleTargetLang,
      orElse: () => kSupportedSubtitleLangs.first,
    );

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.86,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: ShapeDecoration(
              color: c.inkMuted.withValues(alpha: 0.45),
              shape: const StadiumBorder(),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 6),
            child: Row(
              children: [
                Icon(LucideIcons.captions, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Text('Transcript', style: text.titleLarge),
                const Spacer(),
                ActionChip(
                  avatar: const Icon(LucideIcons.languages, size: 15),
                  label: Text(targetLangObj.nativeLabel),
                  onPressed: _pickTargetLang,
                ),
                IconButton(
                  tooltip: 'Search transcript',
                  onPressed: () {
                    setState(() {
                      _showSearch = !_showSearch;
                      if (!_showSearch) {
                        _searchController.clear();
                        _searchQuery = '';
                      }
                    });
                  },
                  icon: Icon(
                    _showSearch ? LucideIcons.x : LucideIcons.search,
                    size: 19,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.chevronDown, size: 22),
                ),
              ],
            ),
          ),

          // Display Mode & Action Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<SubtitleDisplayMode>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: SubtitleDisplayMode.values
                        .map(
                          (m) => ButtonSegment(
                            value: m,
                            label: Text(m.label),
                          ),
                        )
                        .toList(growable: false),
                    selected: {displayMode},
                    onSelectionChanged: (set) {
                      HapticFeedback.selectionClick();
                      ref
                          .read(settingsProvider.notifier)
                          .setSubtitleDisplayMode(set.first);
                    },
                  ),
                ),
                if (hasAiKey) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Polish with AI',
                    onPressed: _polishing ? null : _runAiPolish,
                    icon: _polishing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.sparkles, size: 18),
                  ),
                ],
                if (transcriptAsync.value case final p? when p.cues.isNotEmpty)
                  IconButton.filledTonal(
                    tooltip: 'Save subtitles',
                    onPressed: () =>
                        _showExportOptions(p, itemTitle ?? 'onda_transcript'),
                    icon: const Icon(LucideIcons.download, size: 17),
                  ),
              ],
            ),
          ),

          if (_showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (v) =>
                    setState(() => _searchQuery = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Search inside captions…',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: scheme.surfaceContainerHigh,
                ),
              ),
            ),

          // Body (isolated RepaintBoundary so list updates never repaint header)
          Expanded(
            child: RepaintBoundary(
              child: switch (transcriptAsync) {
                AsyncLoading() => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const LoadingIndicator.contained(),
                        const SizedBox(height: 14),
                        Text(
                          'Preparing captions…',
                          style: text.labelLarge?.copyWith(color: c.inkSecondary),
                        ),
                      ],
                    ),
                  ),
                AsyncError(:final error) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.captionsOff,
                            size: 32,
                            color: c.inkMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '$error',
                            textAlign: TextAlign.center,
                            style:
                                text.bodyMedium?.copyWith(color: c.inkSecondary),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.tonalIcon(
                            onPressed: () => ref
                                .read(activeTranscriptProvider.notifier)
                                .refresh(),
                            icon: const Icon(LucideIcons.refreshCw, size: 16),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                AsyncData(:final value) when value.cues.isEmpty => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.captionsOff,
                            size: 34,
                            color: c.inkMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            value.message ??
                                (autoFetchSubtitles
                                    ? 'No captions found for this video.'
                                    : 'Auto-load captions is turned off in Settings.'),
                            textAlign: TextAlign.center,
                            style:
                                text.bodyMedium?.copyWith(color: c.inkSecondary),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.tonalIcon(
                            onPressed: () => ref
                                .read(activeTranscriptProvider.notifier)
                                .refresh(forceRefresh: true),
                            icon: const Icon(LucideIcons.refreshCw, size: 16),
                            label: const Text('Load Captions'),
                          ),
                        ],
                      ),
                    ),
                  ),
                AsyncData(:final value) => _SyncedCueList(
                    payload: value,
                    mode: displayMode,
                    searchQuery: _searchQuery,
                  ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Isolated leaf list widget:
/// - Only rebuilds when the ACTIVE cue index actually changes (not 3×/sec!)
/// - Caches filtered search indices & RTL flags (zero repeated allocations/regex)
/// - Uses instant jumpTo on initial open so the sheet slide animation stays 120fps
/// - Removes per-row anti-aliased Material clipping on inactive rows
class _SyncedCueList extends ConsumerStatefulWidget {
  const _SyncedCueList({
    required this.payload,
    required this.mode,
    required this.searchQuery,
  });

  final TranscriptPayload payload;
  final SubtitleDisplayMode mode;
  final String searchQuery;

  @override
  ConsumerState<_SyncedCueList> createState() => _SyncedCueListState();
}

class _SyncedCueListState extends ConsumerState<_SyncedCueList> {
  final ScrollController _scrollController = ScrollController();
  bool _autoFollow = true;
  bool _didInitialJump = false;
  int _lastScrolledCue = -1;

  List<int>? _cachedFiltered;
  String _cachedQuery = '';
  TranscriptPayload? _cachedPayload;
  List<bool> _origRtl = const [];
  List<bool> _transRtl = const [];
  List<String> _formattedTimes = const [];

  @override
  void initState() {
    super.initState();
    _precomputeMeta(widget.payload);
  }

  @override
  void didUpdateWidget(covariant _SyncedCueList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.payload, widget.payload)) {
      _precomputeMeta(widget.payload);
      _cachedFiltered = null;
      _didInitialJump = false;
      _lastScrolledCue = -1;
    } else if (oldWidget.searchQuery != widget.searchQuery) {
      _cachedFiltered = null;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _precomputeMeta(TranscriptPayload payload) {
    final cues = payload.cues;
    _origRtl = List<bool>.generate(
      cues.length,
      (i) => isRtlText(cues[i].text),
      growable: false,
    );
    _transRtl = List<bool>.generate(
      cues.length,
      (i) => cues[i].translatedText != null && isRtlText(cues[i].translatedText!),
      growable: false,
    );
    _formattedTimes = List<String>.generate(
      cues.length,
      (i) => OndaFormatters.duration(Duration(milliseconds: cues[i].startMs)),
      growable: false,
    );
  }

  List<int>? _getFilteredIndices() {
    final q = widget.searchQuery;
    if (q.isEmpty) return null;
    if (_cachedFiltered != null &&
        _cachedQuery == q &&
        identical(_cachedPayload, widget.payload)) {
      return _cachedFiltered;
    }
    final cues = widget.payload.cues;
    final out = <int>[];
    for (var i = 0; i < cues.length; i++) {
      if (cues[i].text.toLowerCase().contains(q) ||
          (cues[i].translatedText?.toLowerCase().contains(q) ?? false)) {
        out.add(i);
      }
    }
    _cachedQuery = q;
    _cachedPayload = widget.payload;
    _cachedFiltered = out;
    return out;
  }

  void _maybeAutoScroll(int activeIndex) {
    if (!_autoFollow || activeIndex < 0 || activeIndex == _lastScrolledCue) {
      return;
    }
    _lastScrolledCue = activeIndex;
    final instant = !_didInitialJump;
    _didInitialJump = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final estimatedOffset = (activeIndex * 74.0) - 110.0;
      final target = estimatedOffset.clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      if (instant) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final payload = widget.payload;
    final mode = widget.mode;

    // Only rebuild when the active cue INDEX changes (instead of every 350ms tick!)
    final activeIdx = ref.watch(
      audioPlayerProvider.select(
        (s) => payload.findActiveCueIndex(s.position.inMilliseconds),
      ),
    );

    final filtered = _getFilteredIndices();
    final itemCount = filtered?.length ?? payload.cues.length;

    if (filtered == null) {
      _maybeAutoScroll(activeIdx);
    }

    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: ShapeDecoration(
                      color: scheme.primaryContainer,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      payload.engineBadgeLabel,
                      style: text.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${payload.sourceLang.toUpperCase()} → ${payload.targetLang.toUpperCase()} · $itemCount lines',
                    style: text.labelSmall?.copyWith(color: c.inkMuted),
                  ),
                ],
              ),
            ),
            if (payload.message != null && payload.message!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.info,
                        size: 15,
                        color: scheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          payload.message!,
                          style: text.labelSmall?.copyWith(
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: NotificationListener<UserScrollNotification>(
                onNotification: (n) {
                  if (_autoFollow && n.direction != ScrollDirection.idle) {
                    setState(() => _autoFollow = false);
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _scrollController,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(260),
                  addAutomaticKeepAlives: false,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                  physics: const BouncingScrollPhysics(),
                  itemCount: itemCount,
                  itemBuilder: (ctx, listIdx) {
                    final cueIdx = filtered != null ? filtered[listIdx] : listIdx;
                    final cue = payload.cues[cueIdx];
                    final isActive = cueIdx == activeIdx;
                    final useTranslated =
                        mode != SubtitleDisplayMode.originalOnly &&
                            cue.hasTranslation;
                    final primaryLine =
                        useTranslated ? cue.translatedText! : cue.text;
                    final primaryRtl =
                        useTranslated ? _transRtl[cueIdx] : _origRtl[cueIdx];
                    final showSecondary =
                        mode == SubtitleDisplayMode.bilingual &&
                            cue.hasTranslation;

                    return _CueTile(
                      timeLabel: _formattedTimes[cueIdx],
                      primaryLine: primaryLine,
                      primaryRtl: primaryRtl,
                      secondaryLine: showSecondary ? cue.text : null,
                      secondaryRtl: showSecondary ? _origRtl[cueIdx] : false,
                      isActive: isActive,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(audioPlayerProvider.notifier)
                            .seekTo(Duration(milliseconds: cue.startMs));
                        if (!_autoFollow) {
                          setState(() => _autoFollow = true);
                        }
                      },
                      onBookmark: isActive
                          ? () {
                              final track =
                                  ref.read(audioPlayerProvider).currentItem;
                              if (track == null) return;
                              HapticFeedback.mediumImpact();
                              ref.read(bookmarksProvider.notifier).addBookmark(
                                    track: track,
                                    position:
                                        Duration(milliseconds: cue.startMs),
                                    label: primaryLine,
                                  );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Moment pinned to Library'),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            }
                          : null,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        if (!_autoFollow && filtered == null)
          Positioned(
            right: 20,
            bottom: 20,
            child: FilledButton.icon(
              onPressed: () {
                setState(() {
                  _autoFollow = true;
                  _lastScrolledCue = -1;
                });
                _maybeAutoScroll(activeIdx);
              },
              icon: const Icon(LucideIcons.locateFixed, size: 16),
              label: const Text('Sync'),
            ),
          ),
      ],
    );
  }
}

class _CueTile extends StatelessWidget {
  const _CueTile({
    required this.timeLabel,
    required this.primaryLine,
    required this.primaryRtl,
    required this.secondaryLine,
    required this.secondaryRtl,
    required this.isActive,
    required this.onTap,
    this.onBookmark,
  });

  final String timeLabel;
  final String primaryLine;
  final bool primaryRtl;
  final String? secondaryLine;
  final bool secondaryRtl;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onBookmark;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final labelSmall = Theme.of(context).textTheme.labelSmall;

    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              timeLabel,
              style: labelSmall?.copyWith(
                color: isActive ? scheme.primary : c.inkMuted,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Directionality(
                  textDirection:
                      primaryRtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Text(
                    primaryLine,
                    textAlign: primaryRtl ? TextAlign.right : TextAlign.left,
                    style: TextStyle(
                      fontSize: isActive ? 17.0 : 15.0,
                      height: primaryRtl ? 1.6 : 1.4,
                      letterSpacing: primaryRtl ? 0 : -0.1,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      fontFamilyFallback: const [
                        'Noto Sans Arabic',
                        'Roboto',
                        'sans-serif',
                      ],
                      color: isActive ? c.inkPrimary : c.inkSecondary,
                    ),
                  ),
                ),
                if (secondaryLine != null) ...[
                  const SizedBox(height: 3),
                  Directionality(
                    textDirection:
                        secondaryRtl ? TextDirection.rtl : TextDirection.ltr,
                    child: Text(
                      secondaryLine!,
                      textAlign:
                          secondaryRtl ? TextAlign.right : TextAlign.left,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: secondaryRtl ? 1.5 : 1.32,
                        color: c.inkMuted,
                        fontFamilyFallback: const [
                          'Noto Sans Arabic',
                          'Roboto',
                          'sans-serif',
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onBookmark != null)
            IconButton(
              tooltip: 'Pin moment',
              visualDensity: VisualDensity.compact,
              onPressed: onBookmark,
              icon: Icon(
                LucideIcons.bookmarkPlus,
                size: 17,
                color: scheme.primary,
              ),
            ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: isActive
          ? Material(
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: onTap,
                child: rowContent,
              ),
            )
          : InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: rowContent,
            ),
    );
  }
}
