import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'core/theme.dart';
import 'screens/account_screen.dart';
import 'screens/admin_screen.dart';
import 'screens/admin_sources_screen.dart';
import 'screens/detail_screen.dart';
import 'screens/free_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/player_screen.dart';
import 'screens/reader_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/youtube_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('app');
  runApp(const ProviderScope(child: MoviebayApp()));
}

final _router = GoRouter(routes: [
  GoRoute(path: '/', builder: (_, __) => const Shell()),
  GoRoute(
      path: '/title/:id',
      builder: (_, state) => DetailScreen(state.pathParameters['id']!)),
  GoRoute(path: '/account', builder: (_, __) => const AccountScreen()),
  GoRoute(path: '/admin', builder: (_, __) => const AdminScreen()),
  GoRoute(path: '/admin/sources', builder: (_, __) => const AdminSourcesScreen()),
  GoRoute(
      path: '/yt/:id',
      builder: (_, state) => YoutubeScreen(state.pathParameters['id']!)),
  GoRoute(
    path: '/reader',
    builder: (_, state) {
      final m = state.extra as Map<String, dynamic>;
      return ReaderScreen(
        title: m['title'] as String,
        pages: (m['pages'] as List?)?.cast<String>() ?? const [],
        localPath: m['path'] as String?,
      );
    },
  ),
  GoRoute(
    path: '/player',
    builder: (_, state) {
      final m = state.extra as Map<String, dynamic>;
      return PlayerScreen(
        title: m['title'] as String,
        source: m['source'] as String,
        local: m['local'] as bool,
      );
    },
  ),
]);

class MoviebayApp extends StatelessWidget {
  const MoviebayApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'Flixbay',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        themeMode: ThemeMode.dark,
        routerConfig: _router,
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;
  static const _pages = [
    HomeScreen(),
    SearchScreen(),
    FreeScreen(),
    LibraryScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _i, children: _pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (v) => setState(() => _i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
            NavigationDestination(icon: Icon(Icons.search), label: 'Recherche'),
            NavigationDestination(icon: Icon(Icons.cloud_download_outlined), label: 'Gratuits'),
            NavigationDestination(icon: Icon(Icons.video_library_outlined), label: 'Ma liste'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'Réglages'),
          ],
        ),
      );
}
