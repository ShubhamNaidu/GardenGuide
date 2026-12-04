import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/time_format.dart';
import '../../../core/widgets/adaptive_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_view.dart';
import '../../analysis/application/analysis_providers.dart';
import '../../catalog/application/catalog_providers.dart';
import '../../catalog/presentation/care_guide.dart';
import '../application/garden_providers.dart';
import '../domain/plant.dart';
import 'garden_sheets.dart';
import 'garden_widgets.dart';

/// One of your plants: watering, to-dos, history and its care guide.
class PlantDetailScreen extends ConsumerWidget {
  const PlantDetailScreen({super.key, required this.plantId});

  final int plantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plants = ref.watch(plantsProvider);
    final plant = plants.value?.where((p) => p.id == plantId).firstOrNull;

    if (plant == null) {
      return Scaffold(
        appBar: AppBar(),
        body: switch (plants) {
          AsyncError(:final error) => ErrorView(
            error: error,
            onRetry: () => ref.invalidate(plantsProvider),
          ),
          AsyncData() => const EmptyState(
            icon: Icons.search_off,
            title: 'Plant not found',
            message: 'It may have been deleted.',
          ),
          _ => const Center(child: CircularProgressIndicator.adaptive()),
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(plant.nickname),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push(Routes.editPlant(plant.id)),
          ),
          PopupMenuButton<String>(
            onSelected: (_) => _delete(context, ref, plant),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('Delete plant')),
            ],
          ),
        ],
      ),
      body: RefreshIndicator.adaptive(
        onRefresh: () async {
          ref.invalidate(plantEventsProvider(plant.id));
          await ref.read(plantsProvider.notifier).reloadPlant(plant.id);
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            _Header(plant: plant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                onPressed: () => context.push(Routes.cameraForPlant(plant.id)),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Check its health with a photo'),
              ),
            ),
            _WateringCard(plant: plant),
            _Tasks(plant: plant),
            _History(plant: plant),
            _PhotoChecks(plant: plant),
            if (plant.catalogId != null)
              _CareGuide(catalogId: plant.catalogId!),
            if (plant.notes != null) ...[
              const SectionHeader('Notes'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(plant.notes!),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Plant plant) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Delete ${plant.nickname}?',
      message:
          'Its tasks and care history are deleted too. This can\'t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(plantsProvider.notifier).remove(plant.id);
      if (!context.mounted) return;
      showMessage(context, '${plant.nickname} deleted');
      context.go(Routes.plants);
    } on ApiException catch (error) {
      if (context.mounted) showMessage(context, error.message);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.plant});

  final Plant plant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          PlantAvatar(plant: plant, radius: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plant.species ?? 'Unknown kind',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _InfoChip(
                      icon: plant.placement.icon,
                      label: plant.placement.label,
                    ),
                    if (plant.maturityStage != null)
                      _InfoChip(
                        icon: Icons.timeline,
                        label: plant.maturityStage!.label,
                      ),
                    if (plant.healthScore != null)
                      _InfoChip(
                        icon: Icons.favorite_outline,
                        label: 'Health ${plant.healthScore}/100',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(icon, size: 16),
    label: Text(label),
    visualDensity: VisualDensity.compact,
  );
}

class _WateringCard extends StatelessWidget {
  const _WateringCard({required this.plant});

  final Plant plant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final every = plant.waterEveryDays;
    final last = plant.lastWateredAt;
    return Card.filled(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.water_drop, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text('Watering', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 8),
            WaterStatusText(plant: plant),
            const SizedBox(height: 4),
            Text(
              [
                every == null ? 'No schedule' : 'Every ${dayCount(every)}',
                last == null
                    ? 'not watered yet in the app'
                    : 'last watered ${relativeDay(last)}',
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: WaterNowButton(plant: plant, compact: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tasks extends ConsumerWidget {
  const _Tasks({required this.plant});

  final Plant plant;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final draft = await showAddTaskSheet(context, plantId: plant.id);
    if (draft == null) return;
    try {
      await ref.read(openTasksProvider.notifier).add(draft);
    } on ApiException catch (error) {
      if (context.mounted) showMessage(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(openTasksProvider);
    final mine = (tasks.value ?? const [])
        .where((t) => t.plantId == plant.id)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'To do',
          trailing: TextButton.icon(
            onPressed: () => _add(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Add task'),
          ),
        ),
        if (tasks.hasError && !tasks.hasValue)
          ListTile(
            leading: const Icon(Icons.cloud_off),
            title: Text(ApiException.from(tasks.error!).message),
            trailing: TextButton(
              onPressed: () => ref.invalidate(openTasksProvider),
              child: const Text('Retry'),
            ),
          )
        else if (mine.isEmpty)
          const ListTile(
            leading: Icon(Icons.check_circle_outline),
            title: Text('Nothing planned'),
            subtitle: Text('Add reminders like "repot" or "fertilize".'),
          )
        else
          for (final task in mine) TaskTile(task: task),
      ],
    );
  }
}

class _History extends ConsumerWidget {
  const _History({required this.plant});

  final Plant plant;

  Future<void> _log(BuildContext context, WidgetRef ref) async {
    final entry = await showLogCareSheet(context);
    if (entry == null) return;
    try {
      await ref
          .read(plantsProvider.notifier)
          .logCare(plant.id, entry.kind, note: entry.note);
    } on ApiException catch (error) {
      if (context.mounted) showMessage(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(plantEventsProvider(plant.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          'History',
          trailing: TextButton.icon(
            onPressed: () => _log(context, ref),
            icon: const Icon(Icons.edit_note),
            label: const Text('Log care'),
          ),
        ),
        ...events.when(
          loading: () => [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator.adaptive()),
            ),
          ],
          error: (error, _) => [
            ListTile(
              leading: const Icon(Icons.cloud_off),
              title: Text(ApiException.from(error).message),
              trailing: TextButton(
                onPressed: () => ref.invalidate(plantEventsProvider(plant.id)),
                child: const Text('Retry'),
              ),
            ),
          ],
          data: (list) => list.isEmpty
              ? [
                  const ListTile(
                    leading: Icon(Icons.history),
                    title: Text('No care logged yet'),
                  ),
                ]
              : [
                  for (final event in list)
                    ListTile(
                      leading: Icon(event.kind.icon),
                      title: Text(event.kind.label),
                      subtitle: event.note == null ? null : Text(event.note!),
                      trailing: Text(capitalize(relativeDay(event.happenedAt))),
                    ),
                ],
        ),
      ],
    );
  }
}

/// Earlier photo checks, so you can see the health score change over time.
class _PhotoChecks extends ConsumerWidget {
  const _PhotoChecks({required this.plant});

  final Plant plant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checks = ref.watch(plantAnalysesProvider(plant.id)).value;
    if (checks == null || checks.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Photo checks'),
        for (final check in checks)
          ListTile(
            leading: CircleAvatar(
              backgroundColor: colors.surfaceContainerHighest,
              child: Text(
                check.healthScore?.toString() ?? '?',
                style: TextStyle(color: check.healthStatus?.color(colors)),
              ),
            ),
            title: Text(check.healthStatus?.label ?? 'Photo check'),
            subtitle: Text(capitalize(relativeDay(check.createdAt))),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(Routes.analysis(check.id)),
          ),
      ],
    );
  }
}

class _CareGuide extends ConsumerWidget {
  const _CareGuide({required this.catalogId});

  final int catalogId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guide = ref.watch(catalogPlantProvider(catalogId)).value;
    if (guide == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Care guide'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CareFacts(plant: guide),
        ),
        ExpansionTile(
          title: const Text('Tips and common problems'),
          childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            BulletList(items: guide.tips),
            const Divider(),
            BulletList(items: guide.commonProblems, icon: Icons.help_outline),
            const SizedBox(height: 8),
          ],
        ),
      ],
    );
  }
}
