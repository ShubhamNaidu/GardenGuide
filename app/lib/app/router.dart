import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/analysis/presentation/analysis_screen.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/camera/camera_screen.dart';
import '../features/catalog/presentation/catalog_detail_screen.dart';
import '../features/catalog/presentation/catalog_screen.dart';
import '../features/catalog/presentation/recommend_screen.dart';
import '../features/chat/presentation/chat_screen.dart';
import '../features/home/home_screen.dart';
import '../features/plants/presentation/plant_detail_screen.dart';
import '../features/plants/presentation/plant_form_screen.dart';
import '../features/plants/presentation/plants_screen.dart';
import '../features/profile/profile_screen.dart';
import 'routes.dart';
import 'shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run `redirect` whenever the login state changes.
  final authChanged = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, _) => authChanged.value++);
  ref.onDispose(authChanged.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: Routes.home,
    refreshListenable: authChanged,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final location = state.matchedLocation;

      // Still checking the saved session (or it failed): stay on the splash.
      if (auth.isLoading || auth.hasError) {
        return location == Routes.splash ? null : Routes.splash;
      }

      final loggedIn = auth.value != null;
      final onAuthPage =
          location == Routes.login || location == Routes.register;
      if (!loggedIn) return onAuthPage ? null : Routes.login;
      if (onAuthPage || location == Routes.splash) return Routes.home;
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: Routes.camera,
        parentNavigatorKey: _rootNavigatorKey,
        // Slides up over the tabs, like a native camera sheet.
        pageBuilder: (_, state) => MaterialPage(
          key: state.pageKey,
          fullscreenDialog: true,
          // /camera?plantId=12 when opened from a plant's page
          child: CameraScreen(
            plantId: int.tryParse(state.uri.queryParameters['plantId'] ?? ''),
          ),
        ),
      ),
      GoRoute(
        // /analysis/5: the result of a photo check
        path: '/analysis/:analysisId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) =>
            AnalysisScreen(analysisId: _idParam(state, 'analysisId')),
      ),
      GoRoute(
        path: Routes.recommend,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const RecommendScreen(),
      ),
      GoRoute(
        path: Routes.profile,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const ProfileScreen(),
      ),
      GoRoute(
        // /add-plant, or /add-plant?catalogId=12 from a catalog page
        path: Routes.addPlant,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (_, state) => MaterialPage(
          key: state.pageKey,
          fullscreenDialog: true,
          child: PlantFormScreen.add(
            catalogId: int.tryParse(
              state.uri.queryParameters['catalogId'] ?? '',
            ),
          ),
        ),
      ),
      // The four tabs. Each branch keeps its own navigation stack, so switching
      // tabs doesn't lose your place.
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.plants,
                builder: (_, _) => const PlantsScreen(),
                routes: [
                  // /plants/12
                  GoRoute(
                    path: ':plantId',
                    builder: (_, state) =>
                        PlantDetailScreen(plantId: _idParam(state, 'plantId')),
                    routes: [
                      // /plants/12/edit, full screen over the tabs
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: _rootNavigatorKey,
                        pageBuilder: (_, state) => MaterialPage(
                          key: state.pageKey,
                          fullscreenDialog: true,
                          child: PlantFormScreen.edit(
                            plantId: _idParam(state, 'plantId'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.catalog,
                builder: (_, _) => const CatalogScreen(),
                routes: [
                  // /catalog/5
                  GoRoute(
                    path: ':catalogId',
                    builder: (_, state) => CatalogDetailScreen(
                      catalogId: _idParam(state, 'catalogId'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: Routes.chat, builder: (_, _) => const ChatScreen()),
            ],
          ),
        ],
      ),
    ],
  );
});

/// Reads a numeric id from the URL. A bad id ("/plants/abc") becomes -1, which
/// simply shows "not found" instead of crashing.
int _idParam(GoRouterState state, String name) =>
    int.tryParse(state.pathParameters[name] ?? '') ?? -1;
