import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'router.dart';
import 'splash.dart';
import 'theme.dart';

class GardenGuideApp extends ConsumerWidget {
  const GardenGuideApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Garden Guide',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
      // Plays the splash intro on top of the app as it starts (see splash.dart).
      builder: (context, child) => SplashOverlay(child: child!),
    );
  }
}
