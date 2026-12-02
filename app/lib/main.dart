import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';

void main() {
  // ProviderScope holds all Riverpod state (login state, API client, ...).
  runApp(const ProviderScope(child: GardenGuideApp()));
}
