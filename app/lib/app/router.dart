import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/application/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/camera/camera_screen.dart';
import '../features/catalog/catalog_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/home/home_screen.dart';
import '../features/plants/plants_screen.dart';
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
      final onAuthPage = location == Routes.login || location == Routes.register;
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
          child: const CameraScreen(),
        ),
      ),
      GoRoute(
        path: Routes.profile,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const ProfileScreen(),
      ),
      // The four tabs. Each branch keeps its own navigation stack, so switching
      // tabs doesn't lose your place.
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.plants, builder: (_, _) => const PlantsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.catalog,
              builder: (_, _) => const CatalogScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.chat, builder: (_, _) => const ChatScreen()),
          ]),
        ],
      ),
    ],
  );
});
