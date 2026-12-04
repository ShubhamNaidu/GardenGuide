import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/splash.dart';

Future<void> main() async {
  // Flutter has to be set up before we can load a picture ahead of runApp().
  WidgetsFlutterBinding.ensureInitialized();
  // Get the splash ready (white status bar icons, the leaf picture loaded),
  // so its first frame looks exactly like the phone's launch screen.
  await prepareSplash();
  // ProviderScope holds all Riverpod state (login state, API client, ...).
  runApp(const ProviderScope(child: GardenGuideApp()));
}
