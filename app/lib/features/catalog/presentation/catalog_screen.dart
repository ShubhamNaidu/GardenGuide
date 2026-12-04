import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_view.dart';
import '../../plants/domain/plant.dart';
import '../../profile/profile_button.dart';
import '../application/catalog_providers.dart';
import '../data/catalog_repository.dart';
import '../domain/catalog_plant.dart';
import 'care_guide.dart';

/// Browse and search the catalog: a search box, category chips, filter chips,
/// and the matching plants.
class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  late final _search = TextEditingController(
    text: ref.read(catalogFiltersProvider).search,
  );
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  CatalogFilters get _filters => ref.read(catalogFiltersProvider);
  void _apply(CatalogFilters filters) =>
      ref.read(catalogFiltersProvider.notifier).change(filters);

  // Wait until the user stops typing for a moment, instead of asking the
  // server again on every key press.
  void _onSearchChanged(String text) {
    setState(() {}); // shows/hides the clear button
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _apply(_filters.copyWith(search: text)),
    );
  }

  void _clearAll() {
    _debounce?.cancel();
    _search.clear();
    ref.read(catalogFiltersProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(catalogFiltersProvider);
    final results = ref.watch(catalogResultsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catalog'),
        actions: [
          IconButton(
            tooltip: 'Recommend for me',
            icon: const Icon(Icons.auto_awesome),
            onPressed: () => context.push(Routes.recommend),
          ),
          const ProfileButton(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search plants, e.g. "palm" or "basil"',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          _onSearchChanged('');
                        },
                      ),
              ),
            ),
          ),
          _ChipRow(
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: filters.category == null,
                onSelected: (_) =>
                    _apply(filters.copyWith(category: () => null)),
              ),
              for (final category in PlantCategory.values)
                ChoiceChip(
                  avatar: Icon(category.icon, size: 18),
                  label: Text(category.pluralLabel),
                  selected: filters.category == category,
                  onSelected: (selected) => _apply(
                    filters.copyWith(
                      category: () => selected ? category : null,
                    ),
                  ),
                ),
            ],
          ),
          _ChipRow(
            children: [
              _toggle(
                'Beginner-friendly',
                filters.beginnerFriendly,
                (on) => filters.copyWith(beginnerFriendly: on),
              ),
              _toggle(
                'Pet-safe',
                filters.petSafe,
                (on) => filters.copyWith(petSafe: on),
              ),
              _toggle(
                'Low light',
                filters.lowLight,
                (on) => filters.copyWith(lowLight: on),
              ),
              for (final placement in Placement.values)
                _toggle(
                  placement.label,
                  filters.placement == placement,
                  (on) =>
                      filters.copyWith(placement: () => on ? placement : null),
                ),
              _toggle(
                'Edible',
                filters.edible,
                (on) => filters.copyWith(edible: on),
              ),
              _toggle(
                'Air-purifying',
                filters.airPurifying,
                (on) => filters.copyWith(airPurifying: on),
              ),
              _toggle(
                'Small space',
                filters.smallSpace,
                (on) => filters.copyWith(smallSpace: on),
              ),
            ],
          ),
          // A thin bar while new results load; the old list stays visible.
          SizedBox(
            height: 3,
            child: results.isLoading ? const LinearProgressIndicator() : null,
          ),
          Expanded(child: _results(results, filters)),
        ],
      ),
    );
  }

  Widget _toggle(
    String label,
    bool selected,
    CatalogFilters Function(bool on) change,
  ) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (on) => _apply(change(on)),
    );
  }

  Widget _results(
    AsyncValue<List<CatalogPlant>> results,
    CatalogFilters filters,
  ) {
    final plants = results.value; // keeps the previous list while reloading
    if (plants == null) {
      return results.hasError
          ? ErrorView(
              error: results.error!,
              onRetry: () => ref.invalidate(catalogResultsProvider),
            )
          : const Center(child: CircularProgressIndicator.adaptive());
    }
    if (plants.isEmpty) {
      return EmptyState(
        icon: Icons.search_off,
        title: 'No plants match',
        message: 'Try fewer filters or a different name.',
        action: TextButton(
          onPressed: _clearAll,
          child: const Text('Clear filters'),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: plants.length + 1,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              '${plants.length} ${plants.length == 1 ? 'plant' : 'plants'}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          );
        }
        return CatalogTile(plant: plants[index - 1]);
      },
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, index) => Center(child: children[index]),
      ),
    );
  }
}

class CatalogTile extends StatelessWidget {
  const CatalogTile({super.key, required this.plant, this.onTap});

  final CatalogPlant plant;

  /// Defaults to opening the plant's catalog page.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: CategoryAvatar(category: plant.category),
      title: Text(plant.commonName),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${plant.scientificName}\n',
              style: const TextStyle(fontStyle: FontStyle.italic),
            ),
            TextSpan(
              text:
                  '${plant.difficulty.label} · ${plant.light.label} · '
                  'water ~${plant.waterEveryDays}d',
            ),
          ],
        ),
      ),
      isThreeLine: true,
      trailing: plant.petSafe
          ? Tooltip(
              message: 'Pet-safe',
              child: Icon(
                Icons.pets,
                size: 20,
                color: theme.colorScheme.primary,
              ),
            )
          : null,
      onTap: onTap ?? () => context.go(Routes.catalogDetail(plant.id)),
    );
  }
}
