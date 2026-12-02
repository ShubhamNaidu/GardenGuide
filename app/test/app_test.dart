import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/app/app.dart';
import 'package:garden_guide/features/auth/application/auth_controller.dart';
import 'package:garden_guide/features/auth/domain/user.dart';
import 'package:material_ui/material_ui.dart';

/// Replaces the real auth controller, so tests never touch the network or
/// secure storage.
class _FakeAuthController extends AuthController {
  _FakeAuthController(this._user);

  final User? _user;

  @override
  Future<User?> build() async => _user;

  @override
  Future<void> logout() async => state = const AsyncData(null);
}

const _ana = User(id: 1, email: 'ana@example.com', name: 'Ana Silva');

Widget _app({User? user}) => ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => _FakeAuthController(user)),
      ],
      child: const GardenGuideApp(),
    );

void main() {
  testWidgets('logged-out users land on the login screen', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(find.byTooltip('Take a plant photo'), findsNothing);
  });

  testWidgets('login form validates before calling the server', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pump();
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'not-an-email');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pump();
    expect(find.text('That email doesn\'t look right'), findsOneWidget);
  });

  testWidgets('register screen checks the passwords match', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Ana');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'ana@example.com');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password (8+ characters)'),
      'secret123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      'secret999',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pump();
    expect(find.text('Passwords don\'t match'), findsOneWidget);
  });

  testWidgets('logged-in users get the tabs and the camera button', (tester) async {
    await tester.pumpWidget(_app(user: _ana));
    await tester.pumpAndSettle();

    expect(find.text('Hi, Ana'), findsOneWidget);
    for (final tab in ['Home', 'My Plants', 'Catalog', 'Chat']) {
      expect(find.text(tab), findsOneWidget);
    }

    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    expect(find.text('Plant catalog'), findsOneWidget);

    await tester.tap(find.byTooltip('Take a plant photo'));
    await tester.pumpAndSettle();
    expect(find.text('Camera coming soon'), findsOneWidget);
  });

  testWidgets('logging out from the profile returns to login', (tester) async {
    await tester.pumpWidget(_app(user: _ana));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('ana@example.com'), findsOneWidget);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });
}
