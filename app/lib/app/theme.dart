import 'package:material_ui/material_ui.dart';

const _leafGreen = Color(0xFF2E7D32);

/// One Material 3 design for both platforms. On iPhone, Flutter already uses the
/// iOS slide/swipe-back page transition, iOS scrolling physics and iOS text
/// selection. `.adaptive` widgets (dialogs, spinners, switches) look native.
ThemeData buildTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(seedColor: _leafGreen, brightness: brightness);
  return ThemeData(
    colorScheme: colors,
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
