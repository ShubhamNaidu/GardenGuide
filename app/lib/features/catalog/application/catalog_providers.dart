import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../data/catalog_repository.dart';
import '../domain/catalog_plant.dart';

/// The search text and filter chips on the catalog screen.
class CatalogFiltersController extends Notifier<CatalogFilters> {
  @override
  CatalogFilters build() => const CatalogFilters();

  void change(CatalogFilters filters) => state = filters;

  void clear() => state = const CatalogFilters();
}

final catalogFiltersProvider =
    NotifierProvider<CatalogFiltersController, CatalogFilters>(
      CatalogFiltersController.new,
    );

/// The catalog list for the current filters. Because it *watches* the filters,
/// changing a chip automatically asks the server again.
final catalogResultsProvider = FutureProvider<List<CatalogPlant>>((ref) {
  final filters = ref.watch(catalogFiltersProvider);
  return ref.watch(catalogRepositoryProvider).search(filters);
}, retry: noRetry);

/// The whole catalog (50 plants), for the "kind of plant" picker on the add form.
final fullCatalogProvider = FutureProvider<List<CatalogPlant>>(
  (ref) => ref.watch(catalogRepositoryProvider).search(const CatalogFilters()),
  retry: noRetry,
);

/// One catalog entry by id, for the detail screen and a plant's care guide.
final catalogPlantProvider = FutureProvider.family<CatalogPlant, int>(
  (ref, id) => ref.watch(catalogRepositoryProvider).get(id),
  retry: noRetry,
);
