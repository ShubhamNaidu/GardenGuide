import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/error_view.dart';
import '../application/catalog_providers.dart';
import '../domain/catalog_plant.dart';
import 'care_guide.dart';

/// Everything about one kind of plant, and the "Add to my garden" button.
class CatalogDetailScreen extends ConsumerWidget {
  const CatalogDetailScreen({super.key, required this.catalogId});

  final int catalogId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(catalogPlantProvider(catalogId));
    return Scaffold(
      appBar: AppBar(title: Text(entry.value?.commonName ?? 'Plant')),
      body: entry.when(
        data: (plant) => _Details(plant: plant),
        loading: () =>
            const Center(child: CircularProgressIndicator.adaptive()),
        error: (error, _) => ErrorView(
          error: error,
          onRetry: () => ref.invalidate(catalogPlantProvider(catalogId)),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.plant});

  final CatalogPlant plant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Row(
          children: [
            CategoryAvatar(category: plant.category, radius: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plant.commonName, style: theme.textTheme.headlineSmall),
                  Text(
                    plant.scientificName,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  Text(
                    plant.category.label,
                    style: theme.textTheme.labelMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(plant.description, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        CatalogBadges(plant: plant),
        const SizedBox(height: 16),
        // Near the top rather than pinned to the bottom, where the tab bar's
        // camera button would cover it.
        FilledButton.icon(
          onPressed: () => context.push(Routes.addPlantFromCatalog(plant.id)),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.add),
          label: const Text('Add to my garden'),
        ),
        const SizedBox(height: 16),
        CareFacts(plant: plant),
        const SectionHeader('Tips'),
        BulletList(items: plant.tips),
        const SectionHeader('Common problems'),
        BulletList(items: plant.commonProblems, icon: Icons.help_outline),
        const SizedBox(height: 16),
        Text(
          petSafetyNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
