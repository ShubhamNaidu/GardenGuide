import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/app/splash.dart';
import 'package:garden_guide/core/network/api_exception.dart';
import 'package:garden_guide/features/auth/application/auth_controller.dart';
import 'package:garden_guide/features/auth/domain/user.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// The splash playing its intro on top of the app. (The splash page, shown
/// while signing in, is a SplashLayout too, but it stays still.)
final playingSplash = find.byWidgetPredicate(
  (widget) =>
      widget is SplashLayout && widget.intro != kAlwaysCompleteAnimation,
);

void main() {
  testWidgets('the splash plays over the app, then fades away', (tester) async {
    await tester.pumpWidget(testApp());
    await _run(tester, const Duration(milliseconds: 600));

    // Sign-in has opened underneath, but the splash covers it,
    // for screen readers too.
    expect(playingSplash, findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.bySemanticsLabel('Log in'), findsNothing);

    await tester.pumpAndSettle();

    expect(playingSplash, findsNothing);
    expect(find.bySemanticsLabel('Log in'), findsOneWidget);
  });

  testWidgets('without Reduce Motion, the name rises into place', (
    tester,
  ) async {
    await tester.pumpWidget(testApp());
    await _run(tester, const Duration(milliseconds: 300)); // mid-intro

    expect(_nameOffset(tester).dy, greaterThan(0));

    await tester.pumpAndSettle();
  });

  testWidgets('with Reduce Motion on, the splash fades but nothing moves', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(testApp());
    await _run(tester, const Duration(milliseconds: 300)); // mid-intro

    expect(_nameOffset(tester), Offset.zero);
    expect(_leafTurn(tester), Matrix4.identity());

    await tester.pumpAndSettle();
    expect(playingSplash, findsNothing);
  });

  testWidgets('if the server is down at start-up, the splash page offers '
      'Try again', (tester) async {
    final checks = _Counter();
    await tester.pumpWidget(testApp(auth: () => _ServerDownAtFirst(checks)));
    await tester.pumpAndSettle();

    // The intro has faded away. The splash page shows the error.
    expect(playingSplash, findsNothing);
    expect(find.byType(SplashLayout), findsOneWidget);
    expect(find.text("Can't reach the server."), findsOneWidget);

    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(checks.count, 2);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });
}

/// Lets the app run for [time], one frame every 50 milliseconds.
/// (Opening a screen takes a few frames, so jumping ahead in one go isn't enough.)
Future<void> _run(WidgetTester tester, Duration time) async {
  const frame = Duration(milliseconds: 50);
  for (var passed = Duration.zero; passed < time; passed += frame) {
    await tester.pump(frame);
  }
}

/// How far the playing splash's "Garden Guide" is from its final place.
Offset _nameOffset(WidgetTester tester) {
  final name = find.descendant(
    of: playingSplash,
    matching: find.text('Garden Guide'),
  );
  final rise = tester.widget<Transform>(
    find.ancestor(of: name, matching: find.byType(Transform)).first,
  );
  final move = rise.transform.getTranslation();
  return Offset(move.x, move.y);
}

/// How the playing splash's leaf is turned right now.
Matrix4 _leafTurn(WidgetTester tester) {
  final leaf = find.descendant(of: playingSplash, matching: find.byType(Image));
  final sway = tester.widget<Transform>(
    find.ancestor(of: leaf, matching: find.byType(Transform)).first,
  );
  return sway.transform;
}

/// Counts how many times the app checked the saved sign-in.
class _Counter {
  int count = 0;
}

/// A sign-in check that can't reach the server the first time. The second
/// time, it works and finds no saved sign-in.
class _ServerDownAtFirst extends AuthController {
  _ServerDownAtFirst(this.checks);

  final _Counter checks;

  @override
  Future<User?> build() async {
    checks.count++;
    if (checks.count == 1) throw ApiException("Can't reach the server.");
    return null;
  }
}
