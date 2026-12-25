import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/subtitle_models.dart';
import '../providers/inline_video_provider.dart';
import '../providers/subtitle_provider.dart';

enum _InlineSubMode { translated, bilingual, original, off }

/// Modern YouTube-caliber inline Media3 video player embedded right inside
/// `NowPlayingSheet`'s thumbnail slot — zero WebView, zero ads.
class InlineVideoPlayer extends ConsumerStatefulWidget {
  const InlineVideoPlayer({
    super.key,
    this.enablePlatformView = true,
  });

  /// Defaults to `true` on Android; can be overridden in widget tests.
  final bool enablePlatformView;

  @override
  ConsumerState<InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends ConsumerState<InlineVideoPlayer> {
  bool _hudVisible = true;
  Timer? _hideTimer;
  Timer? _seekPillTimer;
  String? _seekPillText;
  Alignment _seekPillAlign = Alignment.center;
  _InlineSubMode _subMode = _InlineSubMode.translated;

  @override
  void initState() {
    super.initState();
    _scheduleAutoHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _seekPillTimer?.cancel();
    super.dispose();
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 3400), () {
      if (!mounted) return;
      final isPlaying = ref.read(inlineVideoProvider).isPlaying;
      if (isPlaying && _hudVisible) {
        setState(() => _hudVisible = false);
      }
    });
  }

  void _toggleHud() {
    setState(() => _hudVisible = !_hudVisible);
    if (_hudVisible) {
      _scheduleAutoHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _triggerDoubleTapSkip(bool forward, int skipSec) {
    HapticFeedback.selectionClick();
    ref
        .read(inlineVideoProvider.notifier)
        .seekByMs((forward ? skipSec : -skipSec) * 1000);
    _seekPillTimer?.cancel();
    setState(() {
      _seekPillText = forward ? '+${skipSec}s' : '-${skipSec}s';
      _seekPillAlign = forward ? Alignment.centerRight : Alignment.centerLeft;
    });
    _seekPillTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      setState(() => _seekPillText = null);
    });
  }

  void _cycleSubMode() {
    HapticFeedback.selectionClick();
    setState(() {
      _subMode = switch (_subMode) {
        _InlineSubMode.translated => _InlineSubMode.bilingual,
        _InlineSubMode.bilingual => _InlineSubMode.original,
        _InlineSubMode.original => _InlineSubMode.off,
        _InlineSubMode.off => _InlineSubMode.translated,
      };
    });
    _scheduleAutoHide();
  }

  String _subLabel(_InlineSubMode mode) => switch (mode) {
        _InlineSubMode.translated => 'CC',
        _InlineSubMode.bilingual => 'CC×2',
        _InlineSubMode.original => 'ORIG',
        _InlineSubMode.off => 'OFF',
      };

  SubtitleCue? _activeCue(TranscriptPayload payload, int posMs) {
    if (payload.cues.isEmpty) return null;
    for (final cue in payload.cues) {
      if (posMs >= cue.startMs && posMs <= cue.endMs + 250) {
        return cue;
      }
      if (cue.startMs > posMs) break;
    }
    return null;
  }

  bool _isArabic(String text) {
    for (var i = 0; i < text.length; i++) {
      final code = text.codeUnitAt(i);
      if (code >= 0x0600 && code <= 0x06FF) return true;
    }
    return false;
  }

  Future<void> _showQualitySheet(InlineVideoState vState) async {
    if (vState.isLocal) return;
    _hideTimer?.cancel();
    final c = context.onda;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: ShapeDecoration(
                      color: c.inkMuted.withValues(alpha: 0.45),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Video Quality',
                  style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 10),
                _QualityOptionTile(
                  label: 'Auto',
                  subtitle: 'Smart Wi-Fi / Data cap',
                  selected: vState.qualityLabel.startsWith('Auto'),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    ref
                        .read(inlineVideoProvider.notifier)
                        .selectQuality(height: 0);
                  },
                ),
                ...vState.qualities.map((opt) {
                  final selected =
                      vState.qualityLabel.startsWith('${opt.height}p');
                  return _QualityOptionTile(
                    label: '${opt.height}p${opt.fps > 30 ? ' · ${opt.fps}fps' : ''}',
                    subtitle: opt.codec.toUpperCase(),
                    selected: selected,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      ref.read(inlineVideoProvider.notifier).selectQuality(
                            height: opt.height,
                            codec: opt.codec,
                          );
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
    if (mounted) _scheduleAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    final vState = ref.watch(inlineVideoProvider);
    final skipSec = ref.watch(settingsProvider.select((s) => s.videoSkipSeconds));
    final subBgOpacity =
        ref.watch(settingsProvider.select((s) => s.subtitleBgOpacity));
    final transcript = ref.watch(activeTranscriptProvider).value ??
        TranscriptPayload.empty;

    final useAndroidView = widget.enablePlatformView &&
        defaultTargetPlatform == TargetPlatform.android;

    final posFrac = vState.durationMs > 0
        ? (vState.positionMs / vState.durationMs).clamp(0.0, 1.0)
        : 0.0;
    final bufFrac = vState.durationMs > 0
        ? (vState.bufferedMs / vState.durationMs).clamp(0.0, 1.0)
        : 0.0;

    final cue = _subMode == _InlineSubMode.off
        ? null
        : _activeCue(transcript, vState.positionMs);
    final subtitleText = cue == null
        ? null
        : switch (_subMode) {
            _InlineSubMode.translated =>
              (cue.translatedText?.isNotEmpty == true)
                  ? cue.translatedText!
                  : cue.text,
            _InlineSubMode.original => cue.text,
            _InlineSubMode.bilingual => (cue.translatedText?.isNotEmpty == true &&
                    cue.translatedText != cue.text)
                ? '${cue.translatedText!}\n${cue.text}'
                : cue.text,
            _InlineSubMode.off => null,
          };

    final sponsor = vState.sponsorEvent;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Native Media3 TextureView surface
            if (useAndroidView)
              const AndroidView(
                viewType: 'com.onda.app/inline_video',
                creationParamsCodec: StandardMessageCodec(),
              )
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.monitorPlay,
                      size: 36,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Inline Video Preview',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

            // 2. Tap & double-tap gesture detector surface
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleHud,
                    onDoubleTap: () => _triggerDoubleTapSkip(false, skipSec),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleHud,
                    onDoubleTap: () => _triggerDoubleTapSkip(true, skipSec),
                  ),
                ),
              ],
            ),

            // 3. Double-tap skip visual feedback pill
            if (_seekPillText != null)
              Align(
                alignment: _seekPillAlign,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: ShapeDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      _seekPillText!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),

            // 4. Live Arabic RTL / Bilingual Subtitle Overlay
            if (subtitleText != null && subtitleText.isNotEmpty)
              Positioned(
                left: 12,
                right: 12,
                bottom: _hudVisible ? 20 : 12,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black
                            .withValues(alpha: subBgOpacity.clamp(0.25, 0.9)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Directionality(
                        textDirection: _isArabic(subtitleText)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        child: Text(
                          subtitleText,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // 5. Buffering spinner overlay when HUD is hidden
            if (vState.isBuffering && !_hudVisible && vState.errorMessage == null)
              const Center(
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.8,
                    color: Colors.white,
                  ),
                ),
              ),

            // 6. Modern YouTube-grade HUD scrim & controls
            IgnorePointer(
              ignoring: !_hudVisible,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: _hudVisible ? 1.0 : 0.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.62),
                        Colors.black.withValues(alpha: 0.20),
                        Colors.black.withValues(alpha: 0.68),
                      ],
                    ),
                  ),
                  child: Stack(
                    children: [
                      // Top row: Quality chip + CC mode + Fullscreen expand
                      Positioned(
                        top: 8,
                        left: 10,
                        right: 10,
                        child: Row(
                          children: [
                            _GlassChip(
                              label: vState.qualityLabel,
                              icon: vState.isLocal
                                  ? LucideIcons.hardDrive
                                  : LucideIcons.slidersHorizontal,
                              onTap: vState.isLocal
                                  ? null
                                  : () => _showQualitySheet(vState),
                            ),
                            const Spacer(),
                            _GlassChip(
                              label: _subLabel(_subMode),
                              icon: LucideIcons.captions,
                              highlighted: _subMode != _InlineSubMode.off,
                              onTap: _cycleSubMode,
                            ),
                            const SizedBox(width: 6),
                            _GlassCircleBtn(
                              tooltip: 'Fullscreen',
                              icon: LucideIcons.maximize2,
                              size: 32,
                              iconSize: 15,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                _hideTimer?.cancel();
                                ref
                                    .read(inlineVideoProvider.notifier)
                                    .expandFullscreen();
                              },
                            ),
                          ],
                        ),
                      ),

                      // Center transport row
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _GlassCircleBtn(
                              tooltip: 'Back ${skipSec}s',
                              icon: LucideIcons.rotateCcw,
                              size: 40,
                              iconSize: 18,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(inlineVideoProvider.notifier)
                                    .seekByMs(-skipSec * 1000);
                                _scheduleAutoHide();
                              },
                            ),
                            const SizedBox(width: 22),
                            _GlassCircleBtn(
                              tooltip: vState.isPlaying ? 'Pause' : 'Play',
                              icon: vState.isCompleted
                                  ? LucideIcons.rotateCcw
                                  : (vState.isPlaying
                                      ? LucideIcons.pause
                                      : LucideIcons.play),
                              size: 54,
                              iconSize: 24,
                              fillAlpha: 0.72,
                              loading: vState.isBuffering,
                              onTap: () {
                                HapticFeedback.lightImpact();
                                ref
                                    .read(inlineVideoProvider.notifier)
                                    .togglePlayPause();
                                _scheduleAutoHide();
                              },
                            ),
                            const SizedBox(width: 22),
                            _GlassCircleBtn(
                              tooltip: 'Forward ${skipSec}s',
                              icon: LucideIcons.rotateCw,
                              size: 40,
                              iconSize: 18,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(inlineVideoProvider.notifier)
                                    .seekByMs(skipSec * 1000);
                                _scheduleAutoHide();
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 7. SponsorBlock Skip / Undo Pill
            if (sponsor != null)
              Positioned(
                right: 10,
                bottom: _hudVisible ? 16 : 12,
                child: Material(
                  color: Color(sponsor.colorArgb).withValues(alpha: 0.92),
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      final notifier = ref.read(inlineVideoProvider.notifier);
                      if (sponsor.action == 'skipped') {
                        notifier.undoSponsorSkip();
                      } else {
                        notifier.skipSponsor();
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            sponsor.action == 'skipped'
                                ? LucideIcons.undo2
                                : LucideIcons.fastForward,
                            size: 13,
                            color: Colors.black,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            sponsor.action == 'skipped'
                                ? 'Skipped ${sponsor.label} · Undo'
                                : 'Skip ${sponsor.label}',
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

            // 8. Error overlay with Retry
            if (vState.errorMessage != null)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.80),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.triangleAlert,
                          size: 28,
                          color: c.warning,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          vState.errorMessage!,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: () {
                            final notifier =
                                ref.read(inlineVideoProvider.notifier);
                            notifier.stopSilently(syncPosition: false).then((_) {
                              if (mounted) notifier.switchToVideo();
                            });
                          },
                          icon: const Icon(LucideIcons.refreshCw, size: 14),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // 9. Sleek YouTube-style bottom progress hairline
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SizedBox(
                height: _hudVisible ? 3.5 : 2.5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: Colors.white.withValues(alpha: 0.22)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: bufFrac,
                      child: ColoredBox(
                        color: Colors.white.withValues(alpha: 0.42),
                      ),
                    ),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: posFrac,
                      child: ColoredBox(color: c.accent),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({
    required this.label,
    required this.icon,
    this.highlighted = false,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Material(
      color: highlighted
          ? c.accent.withValues(alpha: 0.9)
          : Colors.black.withValues(alpha: 0.56),
      shape: StadiumBorder(
        side: BorderSide(
          color: Colors.white.withValues(alpha: highlighted ? 0.0 : 0.16),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 12,
                color: highlighted ? const Color(0xFF0B1014) : Colors.white,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: highlighted ? const Color(0xFF0B1014) : Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassCircleBtn extends StatelessWidget {
  const _GlassCircleBtn({
    required this.tooltip,
    required this.icon,
    required this.size,
    required this.iconSize,
    required this.onTap,
    this.fillAlpha = 0.56,
    this.loading = false,
  });

  final String tooltip;
  final IconData icon;
  final double size;
  final double iconSize;
  final double fillAlpha;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: fillAlpha),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Icon(icon, size: iconSize, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _QualityOptionTile extends StatelessWidget {
  const _QualityOptionTile({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: selected
            ? c.accent.withValues(alpha: 0.14)
            : c.surfaceSubtle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected
                ? c.accent.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: selected ? c.accent : c.inkPrimary,
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: c.inkSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: ShapeDecoration(
                      color: c.accent,
                      shape: const StadiumBorder(),
                    ),
                    child: const Text(
                      'Active',
                      style: TextStyle(
                        color: Color(0xFF0B1014),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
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
