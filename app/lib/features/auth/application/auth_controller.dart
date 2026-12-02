import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/token_storage.dart';
import '../data/auth_repository.dart';
import '../domain/user.dart';

/// The single source of truth for "who is logged in":
/// - loading  → checking the saved session at startup (splash screen)
/// - error    → couldn't reach the server at startup (splash shows "Try again")
/// - null     → logged out (login screen)
/// - User     → logged in (main app)
/// The router listens to this and redirects automatically.
class AuthController extends AsyncNotifier<User?> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  Future<User?> build() async {
    final subscription = ref
        .read(sessionEventsProvider)
        .onExpired
        .listen((_) => state = const AsyncData(null));
    ref.onDispose(subscription.cancel);

    await ref.read(tokenStorageProvider).clearIfFreshInstall();
    return _repository.restoreSession();
  }

  // These throw ApiException on failure; the screens show the message.
  Future<void> login(String email, String password) async {
    final user = await _repository.login(email: email, password: password);
    state = AsyncData(user);
  }

  Future<void> register(String name, String email, String password) async {
    final user = await _repository.register(
      name: name,
      email: email,
      password: password,
    );
    state = AsyncData(user);
  }

  Future<void> logout() async {
    await _repository.logout();
    state = const AsyncData(null);
  }

  Future<void> deleteAccount() async {
    await _repository.deleteAccount();
    state = const AsyncData(null);
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, User?>(
  AuthController.new,
  // Riverpod retries failed providers automatically by default. For the
  // session check we'd rather show "Try again" and let the user decide.
  retry: (_, _) => null,
);
