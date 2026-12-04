import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_view.dart';
import '../../profile/profile_button.dart';
import '../application/garden_providers.dart';
import '../domain/plant.dart';
import 'garden_widgets.dart';

class PlantsScreen extends ConsumerWidget {
  const PlantsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plants = ref.watch(plantsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Plants'),
        actions: [
          IconButton(
            tooltip: 'Add a plant',
            icon: const Icon(Icons.add),
            onPressed: () => context.push(Routes.addPlant),
          ),
          const ProfileButton(),
        ],
      ),
      body: plants.when(
        loading: () =>
            const Center(child: CircularProgressIndicator.adaptive()),
        error: (error, _) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(plantsProvider),
        ),
        data: (list) => list.isEmpty
            ? const _NoPlantsYet()
            : RefreshIndicator.adaptive(
                // Pull down to load the list again from the server.
                onRefresh: () => ref.refresh(plantsProvider.future),
                child: ListView.builder(
                  padding: const EdgeInsets.only(top: 4, bottom: 96),
                  itemCount: list.length,
                  itemBuilder: (_, index) => _PlantCard(plant: list[index]),
                ),
              ),
      ),
    );
  }
}

class _PlantCard extends StatelessWidget {
  const _PlantCard({required this.plant});

  final Plant plant;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        leading: PlantAvatar(plant: plant),
        title: Text(plant.nickname),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (plant.species != null) Text(plant.species!),
            WaterStatusText(plant: plant),
          ],
        ),
        trailing: plant.waterEveryDays == null
            ? null
            : WaterNowButton(plant: plant),
        onTap: () => context.go(Routes.plantDetail(plant.id)),
      ),
    );
  }
}

class _NoPlantsYet extends StatelessWidget {
  const _NoPlantsYet();

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.local_florist_outlined,
      title: 'No plants yet',
      message:
          'Pick one from the catalog to get its care guide, or add your own.',
      action: Column(
        children: [
          FilledButton.icon(
            onPressed: () => context.go(Routes.catalog),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Browse the catalog'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => context.push(Routes.addPlant),
            icon: const Icon(Icons.add),
            label: const Text('Add a plant myself'),
          ),
        ],
      ),
    );
  }
}
