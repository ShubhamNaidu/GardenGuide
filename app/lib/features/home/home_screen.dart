import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/widgets/empty_state.dart';
import '../auth/application/auth_controller.dart';
import '../profile/profile_button.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: Text('Hi, ${user?.firstName ?? 'gardener'}'),
        actions: const [ProfileButton()],
      ),
      body: EmptyState(
        icon: Icons.wb_sunny_outlined,
        title: "Today's garden tasks",
        message: 'Once you add plants, watering and care reminders show up here.',
        action: FilledButton.icon(
          onPressed: () => context.push(Routes.camera),
          icon: const Icon(Icons.photo_camera),
          label: const Text('Snap your first plant'),
        ),
      ),
    );
  }
}
