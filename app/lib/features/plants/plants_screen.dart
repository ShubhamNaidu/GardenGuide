import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/widgets/empty_state.dart';
import '../profile/profile_button.dart';

class PlantsScreen extends StatelessWidget {
  const PlantsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Plants'),
        actions: const [ProfileButton()],
      ),
      body: EmptyState(
        icon: Icons.local_florist_outlined,
        title: 'No plants yet',
        message: 'Take a photo of a plant, or pick one from the catalog, to '
            'start tracking its health.',
        action: OutlinedButton.icon(
          onPressed: () => context.go(Routes.catalog),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Browse the catalog'),
        ),
      ),
    );
  }
}
