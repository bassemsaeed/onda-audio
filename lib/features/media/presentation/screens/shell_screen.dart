import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/media_models.dart';
import '../providers/media_providers.dart';
import '../widgets/mini_player_bar.dart';
import 'library_screen.dart';
import 'listen_screen.dart';
import 'search_screen.dart';
import 'vault_screen.dart';

/// Root Material 3 Expressive shell with a crisp, solid docked bottom chrome
/// and Share Sheet ("Open with Onda") YouTube URL handler.
class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key});

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  StreamSubscription<String>? _intentSub;
  bool _checkedAutoBackup = false;

  @override
  void initState() {
    super.initState();
    final bridge = ref.read(nativeBridgeProvider);
    _intentSub = bridge.incomingSharedUrls().listen(
          _handleIncomingUrl,
          onError: (Object _, StackTrace _) {},
        );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await bridge.getPendingSharedUrl();
      if (initial != null && initial.isNotEmpty) {
        await _handleIncomingUrl(initial);
      }
      await _checkFreshInstallAutoBackup();
    });
  }

  Future<void> _checkFreshInstallAutoBackup() async {
    if (_checkedAutoBackup) return;
    _checkedAutoBackup = true;
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    final settingsNotifier = ref.read(settingsProvider.notifier);
    if (!settingsNotifier.isFreshInstallEmpty()) return;
    final hasBackup = await settingsNotifier.hasAutoBackupOnDisk();
    if (!mounted || !hasBackup || !settingsNotifier.isFreshInstallEmpty()) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 9),
        content: const Text('Backup found in Downloads/Onda/backups'),
        action: SnackBarAction(
          label: 'Restore',
          onPressed: () async {
            try {
              final count = await settingsNotifier.restoreLatestAutoBackup();
              if (!mounted || count == null) return;
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text('Restored backup ($count lists)')),
              );
            } catch (_) {}
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _intentSub?.cancel();
    super.dispose();
  }

  Future<void> _handleIncomingUrl(String url) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final repo = ref.read(mediaRepositoryProvider);

    if (isYoutubePlaylistUrl(url)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Importing shared playlist…')),
      );
      try {
        final imported = await repo.importPlaylist(url);
        if (!mounted) return;
        final created = ref.read(mediaListsProvider.notifier).createList(
              name: imported.name,
              accentType: imported.items.isNotEmpty
                  ? imported.items.first.contentType
                  : ContentType.podcast,
            );
        ref.read(mediaListsProvider.notifier).replaceAll([
          created.copyWith(items: imported.items),
          ...ref
              .read(mediaListsProvider)
              .where((l) => l.id != created.id),
        ]);
        ref.read(activeTabProvider.notifier).setTab(2);
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              'Imported "${imported.name}" (${imported.items.length} tracks)',
            ),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        messenger?.showSnackBar(
          SnackBar(content: Text('Playlist import failed: $e')),
        );
      }
      return;
    }

    if (isYoutubeVideoUrl(url)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Opening shared audio…')),
      );
      try {
        final item = await repo.fetchVideoItem(url);
        if (!mounted) return;
        await ref.read(audioPlayerProvider.notifier).playLiveAudio(item);
      } catch (e) {
        if (!mounted) return;
        messenger?.showSnackBar(
          SnackBar(content: Text('Could not open link: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
