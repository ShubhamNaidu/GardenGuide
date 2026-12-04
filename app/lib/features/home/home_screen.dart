import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/time_format.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_view.dart';
import '../auth/application/auth_controller.dart';
import '../plants/application/garden_providers.dart';
import '../plants/domain/care_task.dart';
import '../plants/domain/plant.dart';
import '../plants/presentation/garden_widgets.dart';
import '../profile/profile_button.dart';

/// Today's jobs: plants to water and tasks that are due, then what's coming up.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).value;
    final plants = ref.watch(plantsProvider);
    final tasks = ref.watch(openTasksProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Hi, ${user?.firstName ?? 'gardener'}'),
        actions: const [ProfileButton()],
      ),
      body: switch ((plants, tasks)) {
        // Both loaded (a refresh in progress still counts: we keep showing the data).
        (
          AsyncValue(value: final plantList?),
          AsyncValue(value: final taskList?),
        ) =>
          plantList.isEmpty
              ? const _Welcome()
              : RefreshIndicator.adaptive(
                  onRefresh: () => Future.wait([
                    ref.refresh(plantsProvider.future),
                    ref.refresh(openTasksProvider.future),
                  ]),
                  child: _Agenda(plants: plantList, tasks: taskList),
                ),
        (AsyncError(:final error), _) ||
        (_, AsyncError(:final error)) => ErrorView(
          error: error,
          onRetry: () => ref
            ..invalidate(plantsProvider)
            ..invalidate(openTasksProvider),
        ),
        _ => const Center(child: CircularProgressIndicator.adaptive()),
      },
    );
  }
}

class _Agenda extends StatelessWidget {
  const _Agenda({required this.plants, required this.tasks});

  final List<Plant> plants;
  final List<CareTask> tasks;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final names = {for (final plant in plants) plant.id: plant.nickname};
    int? dueIn(CareTask task) =>
        task.dueAt == null ? null : calendarDaysBetween(now, task.dueAt!);

    // Sort everything into three buckets by how many days away it is.
    final waterToday = plants.where((p) => p.needsWater(now: now)).toList()
      ..sort((a, b) => a.nextWaterAt!.compareTo(b.nextWaterAt!));
    final waterSoon = plants.where((p) {
      final days = p.daysUntilWater(now: now);
      return days != null && days >= 1 && days <= 7;
    }).toList()..sort((a, b) => a.nextWaterAt!.compareTo(b.nextWaterAt!));
    final tasksToday = tasks.where((t) => (dueIn(t) ?? 1) <= 0).toList();
    final tasksSoon = tasks.where((t) {
      final days = dueIn(t);
      return days != null && days >= 1 && days <= 7;
    }).toList();
    final tasksAnytime = tasks.where((t) => t.dueAt == null).toList();

    void openPlant(int id) => context.go(Routes.plantDetail(id));

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        const SectionHeader('Today'),
        if (waterToday.isEmpty && tasksToday.isEmpty) const _AllCaughtUp(),
        for (final plant in waterToday)
          _WaterTile(
            plant: plant,
            onTap: () => openPlant(plant.id),
            actionable: true,
          ),
        for (final task in tasksToday)
          TaskTile(
            task: task,
            plantName: names[task.plantId],
            onTap: () => openPlant(task.plantId),
          ),
        if (waterSoon.isNotEmpty || tasksSoon.isNotEmpty) ...[
          const SectionHeader('Coming up this week'),
          for (final plant in waterSoon)
            _WaterTile(
              plant: plant,
              onTap: () => openPlant(plant.id),
              actionable: false,
            ),
          for (final task in tasksSoon)
            TaskTile(
              task: task,
              plantName: names[task.plantId],
              onTap: () => openPlant(task.plantId),
            ),
        ],
        if (tasksAnytime.isNotEmpty) ...[
          const SectionHeader('Anytime'),
          for (final task in tasksAnytime)
            TaskTile(
              task: task,
              plantName: names[task.plantId],
              onTap: () => openPlant(task.plantId),
            ),
        ],
      ],
    );
  }
}

class _WaterTile extends StatelessWidget {
  const _WaterTile({
    required this.plant,
    required this.onTap,
    required this.actionable,
  });

  final Plant plant;
  final VoidCallback onTap;

  /// Only "due today" rows get the "I watered it" button.
  final bool actionable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: colors.tertiaryContainer,
        child: Icon(Icons.water_drop, color: colors.onTertiaryContainer),
      ),
      title: Text('Water ${plant.nickname}'),
      subtitle: WaterStatusText(plant: plant),
      trailing: actionable ? WaterNowButton(plant: plant) : null,
      onTap: onTap,
    );
  }
}

class _AllCaughtUp extends StatelessWidget {
  const _AllCaughtUp();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card.filled(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: Icon(Icons.sentiment_satisfied, color: colors.primary),
        title: const Text('All caught up'),
        subtitle: const Text('Nothing needs doing today. Enjoy your plants!'),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.wb_sunny_outlined,
      title: "Today's garden tasks",
      message: 'Add your first plant and its watering and care reminders show up here.',
      action: Column(
        children: [
          FilledButton.icon(
            onPressed: () => context.go(Routes.catalog),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Find a plant in the catalog'),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => context.push(Routes.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Snap a plant'),
          ),
        ],
      ),
    );
  }
}
