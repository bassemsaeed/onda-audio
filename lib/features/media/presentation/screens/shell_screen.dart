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

/// Root Material 3 Expressive shell with floating rounded NavigationBar
/// and swipe-to-skip docked live audio MiniPlayerBar.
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Material(
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.96),
                      elevation: 8,
                      shadowColor: Colors.black.withValues(alpha: 0.5),
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: NavigationBar(
                        backgroundColor: Colors.transparent,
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
                    ),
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
