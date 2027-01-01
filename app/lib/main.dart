import 'screens/manga_screen.dart';
import 'screens/libre_screen.dart';
import 'screens/feuilletons_screen.dart';
import 'core/device_id.dart';
import 'features/subscription/subscription_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'core/theme.dart';
import 'features/subscription/paywall_screen.dart';
import 'features/subscription/subscription_models.dart';
import 'core/audio_hub.dart';
import 'screens/account_screen.dart';
import 'screens/admin_screen.dart';
import 'screens/admin_engine_screen.dart';
import 'screens/admin_sources_screen.dart';
import 'screens/detail_screen.dart';
import 'screens/explore_screen.dart';
import 'screens/free_screen.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/player_screen.dart';
import 'screens/search_screen.dart';
import 'screens/admin_search_site.dart';
import 'screens/settings_screen.dart';
import 'screens/youtube_screen.dart';
import 'screens/audio_player_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/radio_screen.dart';
import 'screens/tv_screen.dart';
import 'screens/podcasts_screen.dart';
import 'screens/comic_reader_screen.dart';
import 'screens/reader_screen.dart';
import 'screens/youtube_feed_screen.dart';
import 'screens/social_web_screen.dart';
import 'screens/dailymotion_feed_screen.dart';
import 'screens/music_screen.dart';
import 'screens/peertube_feed_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('app');
  await initDeviceId();
  runApp(const ProviderScope(child: MoviebayApp()));
}

final _router = GoRouter(routes: [
  GoRoute(path: '/', builder: (_, __) => const Shell()),
  GoRoute(
      path: '/title/:id',
      builder: (_, state) => DetailScreen(state.pathParameters['id']!)),
  GoRoute(path: '/search', builder: (_, __) => const SearchScreen()),
  GoRoute(path: '/account', builder: (_, __) => const AccountScreen()),
  GoRoute(path: '/admin', builder: (_, __) => const AdminScreen()),
  GoRoute(path: '/admin/sources', builder: (_, __) => const AdminSourcesScreen()),
  GoRoute(path: '/admin/search-site', builder: (_, __) => const AdminSearchSiteScreen()),
  GoRoute(path: '/admin/engine', builder: (_, __) => const AdminEngineScreen()),
  GoRoute(
      path: '/yt/:id',
      builder: (_, state) => YoutubeScreen(state.pathParameters['id']!)),
  GoRoute(path: '/radio', builder: (_, __) => const RadioScreen()),
  GoRoute(path: '/youtube', builder: (_, __) => const YoutubeFeedScreen()),
  GoRoute(path: '/dm', builder: (_, __) => const DailymotionFeedScreen()),
  GoRoute(path: '/music', builder: (_, __) => const MusicScreen()),
  GoRoute(path: '/pt', builder: (_, __) => const PeertubeFeedScreen()),
  GoRoute(
      path: '/social',
      builder: (_, state) => SocialWebScreen(
          name: state.uri.queryParameters['n'] ?? '',
          url: state.uri.queryParameters['u'] ?? '')),
  GoRoute(path: '/tv', builder: (_, __) => const TvScreen()),
  GoRoute(path: '/libre', builder: (_, __) => const LibreScreen()),
  GoRoute(path: '/series', builder: (_, __) => const FeuilletonsScreen()),
  GoRoute(path: '/podcasts', builder: (_, __) => const PodcastsScreen()),
  GoRoute(path: '/comics', builder: (_, __) => const MangaGate()),
  GoRoute(
    path: '/paywall',
    builder: (_, state) => PaywallScreen(lockedContent: state.extra is ContentType ? state.extra as ContentType : null),
  ),
  GoRoute(
    path: '/player',
    builder: (_, state) {
      final m = state.extra as Map<String, dynamic>;
      return PlayerScreen(
        title: m['title'] as String,
        source: m['source'] as String,
        local: m['local'] as bool,
        poster: m['poster'] as String?,
      );
    },
  ),
  GoRoute(path: '/browser', builder: (_, __) => const BrowserScreen()),
  GoRoute(
    path: '/audio',
    builder: (_, state) {
      final m = state.extra as Map<String, dynamic>;
      return AudioPlayerScreen(
        title: m['title'] as String,
        url: m['url'] as String,
        image: m['image'] as String?,
        isLive: m['isLive'] as bool? ?? false,
        subtitle: m['subtitle'] as String? ?? '',
      );
    },
  ),
  GoRoute(
    path: '/reader',
    builder: (_, state) {
      final m = state.extra as Map<String, dynamic>;
      final path = m['path'] as String?;
      if (path != null) {
        // Webtoon téléchargé page par page (dossier d'images) ou fichier local
        return ReaderScreen(title: m['title'] as String, localPath: path);
      }
      return ComicReaderScreen(
        title: m['title'] as String,
        pages: List<String>.from((m['pages'] as List?) ?? const []),
        vertical: m['vertical'] as bool? ?? true,
        source: m['source'] as String?,
        local: m['local'] as bool? ?? false,
      );
    },
  ),
]);

class MoviebayApp extends ConsumerWidget {
  const MoviebayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Abonnement du compte relu sur le serveur à l'ouverture et à chaque connexion
    ref.watch(subscriptionSyncProvider);
    return MaterialApp.router(
        title: 'Flixbay',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        themeMode: ThemeMode.dark,
        routerConfig: _router,
        builder: (_, child) => Column(children: [
          Expanded(child: child!),
          const MiniPlayer(),
        ]),
    );
  }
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
    ExploreScreen(),
    FreeScreen(),
    LibraryScreen(),
    SettingsScreen(),
    PaywallScreen(),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _i, children: _pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _i,
          onDestinationSelected: (v) => setState(() => _i = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Accueil'),
            NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Explorer'),
            NavigationDestination(icon: Icon(Icons.cloud_download_outlined), label: 'Gratuits'),
            NavigationDestination(icon: Icon(Icons.video_library_outlined), label: 'Ma liste'),
            NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profil'),
            NavigationDestination(icon: Icon(Icons.workspace_premium_outlined), label: 'Premium'),
          ],
        ),
      );
}
