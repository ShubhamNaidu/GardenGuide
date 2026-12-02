import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_exception.dart';
import '../application/auth_controller.dart';
import 'auth_widgets.dart';

/// Shown at startup while we check the saved session, or if the server
/// couldn't be reached during that check.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final failed = auth.hasError && !auth.isLoading;

    return Scaffold(
      body: AuthFormLayout(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(showTagline: false),
            const SizedBox(height: 32),
            if (failed) ...[
              ErrorBanner(ApiException.from(auth.error!).message),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => ref.invalidate(authControllerProvider),
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ] else
              const CircularProgressIndicator.adaptive(),
          ],
        ),
      ),
    );
  }
}
