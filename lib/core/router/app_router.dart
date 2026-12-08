import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/main_scaffold.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/mushaf/presentation/mushaf_screen.dart';
import '../../features/practice/presentation/practice_studio_screen.dart';
import '../../features/tajweed/presentation/tajweed_catalog_screen.dart';
import '../../features/progress/presentation/progress_screen.dart';
import '../../features/jannah/presentation/jannah_screen.dart';
import '../../features/audio/presentation/offline_downloads_screen.dart';
import '../../features/mushaf/presentation/bookmarks_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MainScaffold(navigationShell: navigationShell);
      },
      branches: [
        // Tab 0: Home
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              pageBuilder: (context, state) => const MaterialPage(
                child: HomeScreen(),
              ),
            ),
          ],
        ),

        // Tab 1: Mushaf
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/mushaf',
              pageBuilder: (context, state) {
                final pageStr = state.uri.queryParameters['page'];
                final surahStr = state.uri.queryParameters['surah'];
                final ayahStr = state.uri.queryParameters['ayah'];
                final searchStr = state.uri.queryParameters['search'];
                final page = pageStr != null ? int.tryParse(pageStr) : null;
                final surah = surahStr != null ? int.tryParse(surahStr) : null;
                final ayah = ayahStr != null ? int.tryParse(ayahStr) : null;

                return MaterialPage(
                  child: MushafScreen(
                    initialPage: page ?? 1,
                    hasExplicitPage: page != null,
                    initialSurah: surah,
                    initialAyah: ayah,
                    initialSearch: searchStr == 'true',
                    routeKey: state.uri.toString(),
                  ),
                );
              },
            ),
          ],
        ),

        // Tab 2: Practice / Tasmee'
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/practice',
              pageBuilder: (context, state) {
                final surahStr = state.uri.queryParameters['surah'];
                final ayahStr = state.uri.queryParameters['ayah'];
                final surah = surahStr != null ? int.tryParse(surahStr) : null;
                final ayah = ayahStr != null ? int.tryParse(ayahStr) : null;

                return MaterialPage(
                  child: PracticeStudioScreen(
                    initialSurah: surah,
                    initialAyah: ayah,
                    routeKey: state.uri.toString(),
                  ),
                );
              },
            ),
          ],
        ),

        // Tab 3: Tajweed
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/tajweed',
              pageBuilder: (context, state) => const MaterialPage(
                child: TajweedCatalogScreen(),
              ),
            ),
          ],
        ),

        // Tab 4: Progress
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/progress',
              pageBuilder: (context, state) => const MaterialPage(
                child: ProgressScreen(),
              ),
            ),
          ],
        ),
      ],
    ),

    // Sub-screens
    GoRoute(
      path: '/downloads',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => const MaterialPage(
        child: OfflineDownloadsScreen(),
      ),
    ),
    GoRoute(
      path: '/bookmarks',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => const MaterialPage(
        child: BookmarksScreen(),
      ),
    ),
    GoRoute(
      path: '/settings',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => const MaterialPage(
        child: SettingsScreen(),
      ),
    ),
    GoRoute(
      path: '/jannah',
      parentNavigatorKey: rootNavigatorKey,
      pageBuilder: (context, state) => const MaterialPage(
        child: JannahScreen(),
      ),
    ),
  ],
);
