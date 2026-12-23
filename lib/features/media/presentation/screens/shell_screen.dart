import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/onda_colors.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/mini_player_bar.dart';
import 'library_screen.dart';
import 'listen_screen.dart';
import 'search_screen.dart';
import 'vault_screen.dart';

/// Root entertainment navigation shell with 4-tab floating pill bar and docked
/// background-capable live audio mini-player.
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(activeTabProvider);
    final activeDownloads = ref.watch(
      downloadsProvider.select(
        (list) => list
            .where((t) =>
                t.status is DownloadActive || t.status is DownloadQueued)
            .length,
      ),
    );

    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          IndexedStack(
            index: activeTab,
            children: const [
              ListenScreen(),
              SearchScreen(),
              LibraryScreen(),
              VaultScreen(),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const MiniPlayerBar(),
                  _FloatingNavPill(
                    activeIndex: activeTab,
                    activeDownloads: activeDownloads,
                    onSelect: (idx) {
                      HapticFeedback.selectionClick();
                      ref.read(activeTabProvider.notifier).setTab(idx);
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingNavPill extends StatelessWidget {
  const _FloatingNavPill({
    required this.activeIndex,
    required this.activeDownloads,
    required this.onSelect,
  });

  final int activeIndex;
  final int activeDownloads;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: Container(
        height: 60,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: c.surface.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: [
            _NavPillItem(
              icon: LucideIcons.headphones,
              label: 'Listen',
              selected: activeIndex == 0,
              onTap: () => onSelect(0),
            ),
            _NavPillItem(
              icon: LucideIcons.search,
              label: 'Search',
              selected: activeIndex == 1,
              onTap: () => onSelect(1),
            ),
            _NavPillItem(
              icon: LucideIcons.library,
              label: 'Library',
              selected: activeIndex == 2,
              onTap: () => onSelect(2),
            ),
            _NavPillItem(
              icon: LucideIcons.folderDown,
              label: 'Vault',
              badgeCount: activeDownloads,
              selected: activeIndex == 3,
              onTap: () => onSelect(3),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavPillItem extends StatelessWidget {
  const _NavPillItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final c = context.onda;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          decoration: BoxDecoration(
            color: selected ? c.surfaceHighlight : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected ? c.accent : c.inkSecondary,
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: -5,
                      top: -4,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: c.live,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: c.inkPrimary,
                          fontSize: 12,
                        ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
