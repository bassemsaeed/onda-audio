import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/content_type_pill.dart';
import '../../../../core/widgets/expressive_widgets.dart';
import '../../../../core/widgets/media_artwork.dart';
import '../../../settings/domain/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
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
  late DownloadFormat _format =
      ref.read(settingsProvider).defaultDownloadFormat;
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

  StreamOption? _pickPreferred(
    List<StreamOption> options,
    DownloadFormat format,
  ) {
    if (options.isEmpty) return null;
    final settings = ref.read(settingsProvider);
    if (format == DownloadFormat.audio) {
      return switch (settings.defaultAudioQuality) {
        AudioQualityPref.highest => options.first,
        AudioQualityPref.balanced => options.reduce(
            (a, b) => (a.bitrateKbps - 128).abs() <= (b.bitrateKbps - 128).abs()
                ? a
                : b,
          ),
        AudioQualityPref.voiceSaver => options.reduce(
            (a, b) => a.bitrateKbps <= b.bitrateKbps ? a : b,
          ),
      };
    }
    final targetH = settings.defaultVideoQuality.targetHeight;
    int parseH(StreamOption o) =>
        int.tryParse(o.resolution.replaceAll(RegExp(r'[^0-9]'), '')) ?? 360;
    return options.reduce(
      (a, b) => (parseH(a) - targetH).abs() <= (parseH(b) - targetH).abs()
          ? a
          : b,
    );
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
        _selectedOption = _pickPreferred(options, _format);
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
      _selectedOption = _pickPreferred(options, next);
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
          'Saving ${option.qualityLabel} → ${_selectedType.label}',
        ),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 94),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final options = _format == DownloadFormat.audio
        ? (_streams?.audioOptions ?? const <StreamOption>[])
        : (_streams?.videoOptions ?? const <StreamOption>[]);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MediaArtwork(
                  url: widget.item.thumbnailUrl,
                  contentType: _selectedType,
                  seed: widget.item.accentSeed,
                  width: 56,
                  height: 56,
                  borderRadius: 16,
                ),
                const SizedBox(width: 14),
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

            // True M3 Expressive SegmentedButton
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<DownloadFormat>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: DownloadFormat.audio,
                    icon: Icon(LucideIcons.headphones, size: 17),
                    label: Text('Audio Only'),
                  ),
                  ButtonSegment(
                    value: DownloadFormat.video,
                    icon: Icon(LucideIcons.film, size: 17),
                    label: Text('Full Video'),
                  ),
                ],
                selected: {_format},
                onSelectionChanged: (set) => _switchFormat(set.first),
              ),
            ),
            const SizedBox(height: 18),

            Text('CATEGORY', style: text.labelSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ContentType.values.map((type) {
                final selected = type == _selectedType;
                final tint = ContentTypePill.tintFor(type, c);
                final container = ContentTypePill.containerFor(type, c);
                return ChoiceChip(
                  label: Text(type.label),
                  selected: selected,
                  selectedColor: container,
                  labelStyle: text.labelMedium?.copyWith(
                    color: selected ? tint : c.inkSecondary,
                  ),
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedType = type);
                  },
                );
              }).toList(growable: false),
            ),
            const SizedBox(height: 18),

            Text('QUALITY', style: text.labelSmall),
            const SizedBox(height: 8),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: LoadingIndicator.contained(),
                ),
              )
            else if (_error != null)
              Row(
                children: [
                  Expanded(child: Text(_error!, style: text.bodyMedium)),
                  TextButton(
                    onPressed: _resolve,
                    child: const Text('Retry'),
                  ),
                ],
              )
            else if (options.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _format == DownloadFormat.video
                      ? 'No compatible MP4 video streams available for this item.'
                      : 'No audio streams available for this item.',
                  style: text.bodyMedium?.copyWith(color: c.inkSecondary),
                ),
              )
            else
              Column(
                children: List.generate(options.length, (index) {
                  final opt = options[index];
                  final selected = opt == _selectedOption;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index < options.length - 1 ? 3 : 0,
                    ),
                    child: Material(
                      color: selected
                          ? scheme.primaryContainer
                          : scheme.surfaceContainer,
                      borderRadius:
                          expressiveGroupRadius(index, options.length),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedOption = opt);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                selected
                                    ? LucideIcons.circleCheck
                                    : LucideIcons.circle,
                                size: 19,
                                color: selected
                                    ? scheme.onPrimaryContainer
                                    : c.inkMuted,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  opt.qualityLabel,
                                  style: text.titleSmall?.copyWith(
                                    color: selected
                                        ? scheme.onPrimaryContainer
                                        : c.inkPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                OndaFormatters.bytes(opt.estimatedBytes),
                                style: text.labelMedium?.copyWith(
                                  color: selected
                                      ? scheme.onPrimaryContainer
                                      : c.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),

            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                onPressed: _loading || _selectedOption == null
                    ? null
                    : _startDownload,
                icon: const Icon(LucideIcons.download, size: 19),
                label: Text(
                  _format == DownloadFormat.audio
                      ? 'Download Audio'
                      : 'Download Video',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
