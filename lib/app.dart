import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/onda_theme.dart';
import 'features/media/presentation/screens/shell_screen.dart';
import 'features/settings/presentation/providers/settings_provider.dart';

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const ShellScreen(),
    ),
  ],
);

class OndaApp extends ConsumerWidget {
  const OndaApp({super.key, this.useGoogleFonts = true});

  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    final accent = ref.watch(settingsProvider.select((s) => s.accent));
    final amoled = ref.watch(settingsProvider.select((s) => s.amoledBlack));

    return MaterialApp.router(
      title: 'Onda',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: OndaTheme.light(accent: accent, useGoogleFonts: useGoogleFonts),
      darkTheme: OndaTheme.dark(
        accent: accent,
        amoledBlack: amoled,
        useGoogleFonts: useGoogleFonts,
      ),
      routerConfig: _router,
    );
  }
}
