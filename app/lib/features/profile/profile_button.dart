import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../auth/application/auth_controller.dart';

/// The round avatar in the top-right of every tab; opens the profile page.
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    return IconButton(
      tooltip: 'Profile',
      onPressed: () => context.push(Routes.profile),
      icon: CircleAvatar(
        radius: 16,
        child: Text(
          user?.initials ?? '',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
    );
  }
}
