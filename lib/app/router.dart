import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/presentation/login_page.dart';
import '../features/download/presentation/downloads_page.dart';
import '../features/favorites/presentation/favorites_page.dart';
import '../features/history/presentation/history_page.dart';
import '../features/home/presentation/home_page.dart';
import '../features/playlist/presentation/playlists_page.dart';
import '../features/search/presentation/search_page.dart';
import '../features/search/presentation/video_detail_page.dart';
import '../features/settings/presentation/settings_page.dart';
import '../features/space/presentation/space_page.dart';
import 'layout/app_shell.dart';
import 'navigation/app_destination.dart';

/// 全局路由配置。
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppDestination.home.route,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          for (final destination in AppDestination.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: destination.route,
                  builder: (context, state) => _pageFor(destination),
                ),
              ],
            ),
        ],
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/video/:routeId',
        builder: (context, state) => VideoDetailPage(
          routeId: state.pathParameters['routeId']!,
          page: int.tryParse(state.uri.queryParameters['p'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/space/:mid',
        builder: (context, state) => SpacePage(
          mid: int.tryParse(state.pathParameters['mid'] ?? '') ?? 0,
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

Widget _pageFor(AppDestination destination) => switch (destination) {
  AppDestination.home => const HomePage(),
  AppDestination.search => const SearchPage(),
  AppDestination.favorites => const FavoritesPage(),
  AppDestination.history => const HistoryPage(),
  AppDestination.playlists => const PlaylistsPage(),
  AppDestination.downloads => const DownloadsPage(),
  AppDestination.settings => const SettingsPage(),
};
