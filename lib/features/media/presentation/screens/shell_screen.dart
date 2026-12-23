import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/mini_player_bar.dart';
import 'library_screen.dart';
import 'listen_screen.dart';
import 'search_screen.dart';
import 'vault_screen.dart';

/// Root Material 3 Expressive shell with a crisp, solid docked bottom chrome:
/// zero translucent bleed, zero bloated double-SafeArea padding.
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(activeTabProvider);
    final activeDownloads = ref.watch(
      downloadsProvider.select(
        (list) => list
            .where(
              (t) => t.status is DownloadActive || t.status is DownloadQueued,
            )
            .length,
      ),
    );
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBody: false,
      body: IndexedStack(
        index: activeTab,
        children: const [
          ListenScreen(),
          SearchScreen(),
          LibraryScreen(),
          VaultScreen(),
        ],
      ),
      bottomNavigationBar: ColoredBox(
        color: scheme.surfaceContainerLow,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Divider(height: 1, color: scheme.outlineVariant),
            const MiniPlayerBar(),
            NavigationBar(
              selectedIndex: activeTab,
              onDestinationSelected: (idx) {
                HapticFeedback.selectionClick();
                ref.read(activeTabProvider.notifier).setTab(idx);
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(LucideIcons.headphones),
                  label: 'Listen',
                ),
                const NavigationDestination(
                  icon: Icon(LucideIcons.search),
                  label: 'Search',
                ),
                const NavigationDestination(
                  icon: Icon(LucideIcons.library),
                  label: 'Library',
                ),
                NavigationDestination(
                  icon: activeDownloads > 0
                      ? Badge(
                          label: Text('$activeDownloads'),
                          child: const Icon(LucideIcons.folderDown),
                        )
                      : const Icon(LucideIcons.folderDown),
                  label: 'Vault',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
