import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/onda_theme.dart';
import 'features/media/presentation/screens/shell_screen.dart';

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const ShellScreen(),
    ),
  ],
);

class OndaApp extends StatelessWidget {
  const OndaApp({super.key, this.useGoogleFonts = true});

  final bool useGoogleFonts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Onda',
      debugShowCheckedModeBanner: false,
      theme: OndaTheme.dark(useGoogleFonts: useGoogleFonts),
      routerConfig: _router,
    );
  }
}
