import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/auth_controller.dart';
import '../data/plants_repository.dart';
import '../data/tasks_repository.dart';
import '../domain/care_event.dart';
import '../domain/care_task.dart';
import '../domain/plant.dart';

/// Who is logged in. Providers below *watch* this, so when someone else logs in
/// on the same phone they start over instead of showing the last person's plants.
int? _watchUserId(Ref ref) =>
    ref.watch(authControllerProvider.select((auth) => auth.value?.id));

/// The logged-in user's plants (My Plants, Home).
///
/// After each change we update the list with what the server sent back, so
/// the screen changes at once without loading the whole list again.
class PlantsController extends AsyncNotifier<List<Plant>> {
  PlantsRepository get _repository => ref.read(plantsRepositoryProvider);
  List<Plant> get _current => state.value ?? const [];

  @override
  Future<List<Plant>> build() async {
    if (_watchUserId(ref) == null) return const [];
    return _repository.list();
  }

  Future<Plant> add(PlantDraft draft) async {
    final plant = await _repository.create(draft);
    if (ref.mounted) state = AsyncData([plant, ..._current]);
    return plant;
  }

  Future<void> edit(int id, PlantDraft draft) async {
    _replace(await _repository.update(id, draft));
  }

  Future<void> remove(int id) async {
    await _repository.delete(id);
    if (!ref.mounted) return;
    state = AsyncData(_current.where((plant) => plant.id != id).toList());
    ref.invalidate(openTasksProvider); // the server deleted its tasks too
  }

  /// Logs care, e.g. "watered". Watering moves the plant's schedule, so we
  /// fetch the plant again to get the new `nextWaterAt`.
  Future<void> logCare(int plantId, CareEventKind kind, {String? note}) async {
    await _repository.logEvent(plantId, kind, note: note);
    if (!ref.mounted) return;
    ref.invalidate(plantEventsProvider(plantId));
    await reloadPlant(plantId);
  }

  /// Puts a plant the server just created or changed into the list, e.g.
  /// after a photo check was saved.
  void upsert(Plant plant) {
    if (!ref.mounted) return;
    final exists = _current.any((p) => p.id == plant.id);
    state = AsyncData(
      exists
          ? [for (final p in _current) p.id == plant.id ? plant : p]
          : [plant, ..._current],
    );
  }

  Future<void> reloadPlant(int id) async {
    _replace(await _repository.get(id));
  }

  void _replace(Plant updated) {
    if (!ref.mounted) return;
    state = AsyncData([
      for (final plant in _current) plant.id == updated.id ? updated : plant,
    ]);
  }
}

final plantsProvider = AsyncNotifierProvider<PlantsController, List<Plant>>(
  PlantsController.new,
  retry: noRetry,
);

/// Every open task of the user, soonest due first (Home, plant detail).
class TasksController extends AsyncNotifier<List<CareTask>> {
  TasksRepository get _repository => ref.read(tasksRepositoryProvider);
  List<CareTask> get _current => state.value ?? const [];

  @override
  Future<List<CareTask>> build() async {
    if (_watchUserId(ref) == null) return const [];
    return _repository.listOpen();
  }

  Future<void> add(TaskDraft draft) async {
    final task = await _repository.create(draft);
    if (ref.mounted) state = AsyncData([..._current, task]..sort(compareTasks));
  }

  Future<void> complete(CareTask task) async {
    await _repository.complete(task.id);
    if (!ref.mounted) return;
    state = AsyncData(_current.where((t) => t.id != task.id).toList());
    // The server wrote the finished task into the plant's history, and a
    // watering task also moved the plant's watering schedule.
    ref.invalidate(plantEventsProvider(task.plantId));
    if (task.category == TaskCategory.water) {
      await ref.read(plantsProvider.notifier).reloadPlant(task.plantId);
    }
  }

  Future<void> remove(CareTask task) async {
    await _repository.delete(task.id);
    if (ref.mounted) {
      state = AsyncData(_current.where((t) => t.id != task.id).toList());
    }
  }
}

final openTasksProvider =
    AsyncNotifierProvider<TasksController, List<CareTask>>(
      TasksController.new,
      retry: noRetry,
    );

/// One plant's history, newest first. `autoDispose` drops it when you leave the
/// plant's page, so it's fresh next time.
final plantEventsProvider = FutureProvider.autoDispose
    .family<List<CareEvent>, int>(
      (ref, plantId) => ref.watch(plantsRepositoryProvider).events(plantId),
      retry: noRetry,
    );
