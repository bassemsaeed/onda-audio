import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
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
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  bool _autoFollow = true;
  bool _showSearch = false;
  bool _polishing = false;
  int _lastScrolledCue = -1;
  String _searchQuery = '';

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _maybeAutoScroll(int activeIndex) {
    if (!_autoFollow || activeIndex < 0 || activeIndex == _lastScrolledCue) {
      return;
    }
    _lastScrolledCue = activeIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final estimatedOffset = (activeIndex * 76.0) - 120.0;
      final target = estimatedOffset.clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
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
    final playerState = ref.watch(audioPlayerProvider);
    final item = playerState.currentItem;
    final settings = ref.watch(settingsProvider);
    final transcriptAsync = ref.watch(activeTranscriptProvider);
    final hasAiKey = ref.watch(hasAiKeyProvider).value ?? false;

    final targetLangObj = kSupportedSubtitleLangs.firstWhere(
      (l) => l.code == settings.subtitleTargetLang,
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
                    selected: {settings.subtitleDisplayMode},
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
                    tooltip: 'Export .srt',
                    onPressed: () =>
                        _exportSrt(p, item?.title ?? 'onda_transcript'),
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
                onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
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

          // Body
          Expanded(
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
                        Icon(LucideIcons.captionsOff, size: 32, color: c.inkMuted),
                        const SizedBox(height: 12),
                        Text(
                          '$error',
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(color: c.inkSecondary),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              ref.read(activeTranscriptProvider.notifier).refresh(),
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
                        Icon(LucideIcons.captionsOff, size: 34, color: c.inkMuted),
                        const SizedBox(height: 12),
                        Text(
                          value.message ??
                              (settings.autoFetchSubtitles
                                  ? 'No captions found for this video.'
                                  : 'Auto-load captions is turned off in Settings.'),
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(color: c.inkSecondary),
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
              AsyncData(:final value) => _buildCueList(
                  context,
                  value,
                  playerState.position.inMilliseconds,
                  settings.subtitleDisplayMode,
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCueList(
    BuildContext context,
    TranscriptPayload payload,
    int positionMs,
    SubtitleDisplayMode mode,
  ) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final activeIdx = payload.findActiveCueIndex(positionMs);

    final filtered = _searchQuery.isEmpty
        ? List.generate(payload.cues.length, (i) => i, growable: false)
        : [
            for (var i = 0; i < payload.cues.length; i++)
              if (payload.cues[i].text.toLowerCase().contains(_searchQuery) ||
                  (payload.cues[i].translatedText
                          ?.toLowerCase()
                          .contains(_searchQuery) ??
                      false))
                i,
          ];

    if (_searchQuery.isEmpty) {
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
                    '${payload.sourceLang.toUpperCase()} → ${payload.targetLang.toUpperCase()} · ${filtered.length} lines',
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
                onNotification: (_) {
                  if (_autoFollow) {
                    setState(() => _autoFollow = false);
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 84),
                  physics: const BouncingScrollPhysics(),
                  itemCount: filtered.length,
                  itemBuilder: (ctx, listIdx) {
                    final cueIdx = filtered[listIdx];
                    final cue = payload.cues[cueIdx];
                    final isActive = cueIdx == activeIdx;
                    final showPrimaryTranslated =
                        mode != SubtitleDisplayMode.originalOnly &&
                            cue.hasTranslation;
                    final primaryLine =
                        showPrimaryTranslated ? cue.translatedText! : cue.text;
                    final showSecondary =
                        mode == SubtitleDisplayMode.bilingual &&
                            cue.hasTranslation;

                    return _CueTile(
                      cue: cue,
                      primaryLine: primaryLine,
                      secondaryLine: showSecondary ? cue.text : null,
                      isActive: isActive,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        ref
                            .read(audioPlayerProvider.notifier)
                            .seekTo(Duration(milliseconds: cue.startMs));
                        setState(() => _autoFollow = true);
                      },
                      onBookmark: () {
                        final track = ref.read(audioPlayerProvider).currentItem;
                        if (track == null) return;
                        HapticFeedback.mediumImpact();
                        ref.read(bookmarksProvider.notifier).addBookmark(
                              track: track,
                              position: Duration(milliseconds: cue.startMs),
                              label: primaryLine,
                            );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Moment pinned to Library'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        if (!_autoFollow && _searchQuery.isEmpty)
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
    required this.cue,
    required this.primaryLine,
    required this.secondaryLine,
    required this.isActive,
    required this.onTap,
    required this.onBookmark,
  });

  final SubtitleCue cue;
  final String primaryLine;
  final String? secondaryLine;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onBookmark;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final primaryRtl = isRtlText(primaryLine);
    final secondaryRtl = secondaryLine != null && isRtlText(secondaryLine!);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: isActive ? scheme.primaryContainer.withValues(alpha: 0.45) : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    OndaFormatters.duration(Duration(milliseconds: cue.startMs)),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
                          textAlign:
                              primaryRtl ? TextAlign.right : TextAlign.left,
                          style: TextStyle(
                            fontSize: isActive ? 17.5 : 15.5,
                            height: primaryRtl ? 1.62 : 1.42,
                            letterSpacing: primaryRtl ? 0 : -0.1,
                            fontWeight:
                                isActive ? FontWeight.w700 : FontWeight.w500,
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
                        const SizedBox(height: 4),
                        Directionality(
                          textDirection: secondaryRtl
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          child: Text(
                            secondaryLine!,
                            textAlign:
                                secondaryRtl ? TextAlign.right : TextAlign.left,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: secondaryRtl ? 1.55 : 1.35,
                              letterSpacing: secondaryRtl ? 0 : 0,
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
                if (isActive)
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
          ),
        ),
      ),
    );
  }
}
