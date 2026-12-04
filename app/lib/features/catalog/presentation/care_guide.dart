import 'package:material_ui/material_ui.dart';

import '../domain/catalog_plant.dart';

/// Pieces of a plant's care guide, shared by the catalog detail page and the
/// "Care guide" section on one of your own plants.

/// Light, water, humidity and temperature, one row each.
class CareFacts extends StatelessWidget {
  const CareFacts({super.key, required this.plant});

  final CatalogPlant plant;

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          _FactRow(
            icon: Icons.wb_sunny_outlined,
            title: plant.light.label,
            detail: plant.light.explanation,
          ),
          _FactRow(
            icon: Icons.water_drop_outlined,
            title:
                'Water about every ${plant.waterEveryDays} '
                '${plant.waterEveryDays == 1 ? 'day' : 'days'}',
            detail:
                'A starting point. Feel the soil first: water when the top '
                'few centimetres are dry.',
          ),
          _FactRow(
            icon: Icons.opacity,
            title: '${plant.humidity.label} humidity',
            detail: plant.humidity.explanation,
          ),
          _FactRow(
            icon: Icons.thermostat,
            title: '${plant.tempMinC}–${plant.tempMaxC} °C',
            detail: 'The temperature range it grows well in',
          ),
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: Text(detail),
    );
  }
}

/// Small labels: difficulty, pet safety, edible, where it grows, size.
class CatalogBadges extends StatelessWidget {
  const CatalogBadges({super.key, required this.plant});

  final CatalogPlant plant;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _Badge(icon: Icons.signal_cellular_alt, label: plant.difficulty.label),
        plant.petSafe
            ? const _Badge(icon: Icons.pets, label: 'Pet-safe')
            : _Badge(
                icon: Icons.pets,
                label: 'Keep away from pets',
                color: colors.errorContainer,
              ),
        if (plant.edible) const _Badge(icon: Icons.restaurant, label: 'Edible'),
        if (plant.airPurifying)
          const _Badge(icon: Icons.air, label: 'Air-purifying'),
        _Badge(
          icon: plant.indoor ? Icons.home_outlined : Icons.park_outlined,
          label: plant.whereItGrows,
        ),
        _Badge(
          icon: Icons.straighten,
          label: '${plant.size.label}: ${plant.size.explanation}',
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      backgroundColor: color,
      visualDensity: VisualDensity.compact,
    );
  }
}

/// A simple bulleted list, e.g. tips or common problems.
class BulletList extends StatelessWidget {
  const BulletList({
    super.key,
    required this.items,
    this.icon = Icons.check_circle_outline,
  });

  final List<String> items;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(item, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Round icon showing the plant's category (we have no photos yet).
class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.radius = 22});

  final PlantCategory category;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      child: Icon(
        category.icon,
        size: radius,
        color: colors.onPrimaryContainer,
      ),
    );
  }
}

const petSafetyNote =
    'Pet safety is a general guide. If a pet chews a plant '
    'and seems unwell, call your vet.';
