import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../../../core/widgets/shimmer_skeleton.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';

Future<void> showDownloadConfigSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DownloadConfigSheet(item: item),
  );
}

class DownloadConfigSheet extends ConsumerStatefulWidget {
  const DownloadConfigSheet({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<DownloadConfigSheet> createState() =>
      _DownloadConfigSheetState();
}

class _DownloadConfigSheetState extends ConsumerState<DownloadConfigSheet> {
  DownloadFormat _format = DownloadFormat.audio;
  late ContentType _selectedType = widget.item.contentType;
  ResolvedMediaStreams? _streams;
  StreamOption? _selectedOption;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resolved = await ref
          .read(mediaRepositoryProvider)
          .resolveStreams(widget.item);
      if (!mounted) return;
      final options = _format == DownloadFormat.audio
          ? resolved.audioOptions
          : resolved.videoOptions;
      setState(() {
        _streams = resolved;
        _selectedOption = options.firstOrNull;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load stream formats.';
      });
    }
  }

  void _switchFormat(DownloadFormat next) {
    if (_format == next) return;
    HapticFeedback.selectionClick();
    final options = next == DownloadFormat.audio
        ? (_streams?.audioOptions ?? const <StreamOption>[])
        : (_streams?.videoOptions ?? const <StreamOption>[]);
    setState(() {
      _format = next;
      _selectedOption = options.firstOrNull;
    });
  }

  Future<void> _startDownload() async {
    final option = _selectedOption;
    if (option == null) return;
    HapticFeedback.mediumImpact();

    await ref.read(downloadsProvider.notifier).enqueueDownload(
          item: widget.item,
          option: option,
          contentType: _selectedType,
        );
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Saving ${option.qualityLabel} to ${_selectedType.label} vault',
        ),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 88),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final text = Theme.of(context).textTheme;
    final options = _format == DownloadFormat.audio
        ? (_streams?.audioOptions ?? const <StreamOption>[])
        : (_streams?.videoOptions ?? const <StreamOption>[]);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              MediaArtwork(
                url: widget.item.thumbnailUrl,
                contentType: _selectedType,
                seed: widget.item.accentSeed,
                width: 52,
                height: 52,
                borderRadius: 10,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.item.channel} · ${OndaFormatters.durationSeconds(widget.item.durationSeconds)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.labelMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Format Segmented Toggle (Audio / Video)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surfaceSubtle,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                _FormatSegment(
                  label: 'Audio Only',
                  icon: LucideIcons.headphones,
                  selected: _format == DownloadFormat.audio,
                  onTap: () => _switchFormat(DownloadFormat.audio),
                ),
                _FormatSegment(
                  label: 'Full Video',
                  icon: LucideIcons.film,
                  selected: _format == DownloadFormat.video,
                  onTap: () => _switchFormat(DownloadFormat.video),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Category Tag Selector (Lecture / Podcast / Video / Fun)
          Text('CATEGORY', style: text.labelSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ContentType.values.map((type) {
              final isSelected = type == _selectedType;
              final tint = ContentTypePill.tintFor(type, c);
              return GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedType = type);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? tint.withValues(alpha: 0.16)
                        : c.surfaceSubtle,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isSelected ? tint : c.border,
                      width: isSelected ? 1.2 : 1,
                    ),
                  ),
                  child: Text(
                    type.label,
                    style: text.labelLarge?.copyWith(
                      color: isSelected ? tint : c.inkSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: 18),

          // Stream Quality Options
          Text('QUALITY', style: text.labelSmall),
          const SizedBox(height: 8),
          if (_loading)
            const Column(
              children: [
                ShimmerBox(width: double.infinity, height: 48, borderRadius: 12),
                SizedBox(height: 8),
                ShimmerBox(width: double.infinity, height: 48, borderRadius: 12),
              ],
            )
          else if (_error != null)
            Row(
              children: [
                Expanded(
                  child: Text(_error!, style: text.bodyMedium),
                ),
                TextButton(
                  onPressed: _resolve,
                  child: const Text('Retry'),
                ),
              ],
            )
          else
            Column(
              children: options.map((opt) {
                final selected = opt == _selectedOption;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedOption = opt);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? c.accentSoft : c.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? c.accent : c.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? LucideIcons.circleCheck
                                : LucideIcons.circle,
                            size: 18,
                            color: selected ? c.accent : c.inkMuted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              opt.qualityLabel,
                              style: text.titleSmall?.copyWith(
                                color: selected ? c.inkPrimary : c.inkSecondary,
                              ),
                            ),
                          ),
                          Text(
                            OndaFormatters.bytes(opt.estimatedBytes),
                            style: text.labelMedium?.copyWith(
                              color: selected ? c.accent : c.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(growable: false),
            ),

          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: _loading || _selectedOption == null
                  ? null
                  : _startDownload,
              style: FilledButton.styleFrom(
                backgroundColor: c.accent,
                foregroundColor: c.canvas,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(LucideIcons.download, size: 18),
              label: Text(
                _format == DownloadFormat.audio
                    ? 'Download Audio'
                    : 'Download Video',
                style: text.labelLarge?.copyWith(
                  color: c.canvas,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormatSegment extends StatelessWidget {
  const _FormatSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? c.surfaceHighlight : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? c.inkPrimary : c.inkMuted,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: selected ? c.inkPrimary : c.inkMuted,
                      fontSize: 13,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
