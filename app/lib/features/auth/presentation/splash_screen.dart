import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/splash.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/form_widgets.dart';
import '../application/auth_controller.dart';

/// The splash page: shown at start-up while we check the saved sign-in, or if
/// the server couldn't be reached during that check.
///
/// It looks the same as the splash intro that plays over the app when it opens
/// (see app/splash.dart), plus a spinner or an error at the bottom.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final failed = auth.hasError && !auth.isLoading;

    return SplashLayout(
      status: failed
          ? _SignInFailed(
              message: ApiException.from(auth.error!).message,
              onTryAgain: () => ref.invalidate(authControllerProvider),
            )
          : const _SigningIn(),
    );
  }
}

class _SigningIn extends StatelessWidget {
  const _SigningIn();

  @override
  Widget build(BuildContext context) {
    // On iPhone, the adaptive spinner is the iOS one, which takes its colour
    // from backgroundColor. The Android one uses valueColor.
    final iosSpinner = switch (Theme.of(context).platform) {
      TargetPlatform.iOS || TargetPlatform.macOS => true,
      _ => false,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator.adaptive(
            strokeWidth: 2.5,
            valueColor: const AlwaysStoppedAnimation(Colors.white),
            backgroundColor: iosSpinner ? Colors.white : Colors.transparent,
          ),
        ),
        const SizedBox(width: 12),
        const Flexible(
          child: Text('Signing you in…', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class _SignInFailed extends StatelessWidget {
  const _SignInFailed({required this.message, required this.onTryAgain});

  final String message;
  final VoidCallback onTryAgain;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ErrorBanner(message),
        const SizedBox(height: 16),
        FilledButton.icon(
          // A white button stands out on the green.
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: splashGreen,
          ),
          onPressed: onTryAgain,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ],
    );
  }
}
