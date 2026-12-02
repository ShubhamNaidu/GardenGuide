import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:garden_guide/app/app.dart';
import 'package:garden_guide/features/auth/application/auth_controller.dart';
import 'package:garden_guide/features/auth/domain/user.dart';
import 'package:garden_guide/features/catalog/data/catalog_repository.dart';
import 'package:garden_guide/features/catalog/domain/catalog_plant.dart';
import 'package:garden_guide/features/plants/data/plants_repository.dart';
import 'package:garden_guide/features/plants/data/tasks_repository.dart';
import 'package:garden_guide/features/plants/domain/care_event.dart';
import 'package:garden_guide/features/plants/domain/care_task.dart';
import 'package:garden_guide/features/plants/domain/plant.dart';
import 'package:material_ui/material_ui.dart';

/// In-memory stand-ins for the backend, so widget tests never use the network.
/// They copy just enough of the server's rules (watering schedule, task →
/// history) for the screens to behave realistically.

const ana = User(id: 1, email: 'ana@example.com', name: 'Ana Silva');

/// Builds the whole app with fake login and fake data.
Widget testApp({User? user, FakeGarden? garden, FakeCatalog? catalog}) {
  final fakeGarden = garden ?? FakeGarden();
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(() => FakeAuthController(user)),
      catalogRepositoryProvider.overrideWithValue(catalog ?? FakeCatalog()),
      plantsRepositoryProvider.overrideWithValue(fakeGarden.plants),
      tasksRepositoryProvider.overrideWithValue(fakeGarden.tasks),
    ],
    child: const GardenGuideApp(),
  );
}

/// Replaces the real auth controller, so tests never touch secure storage.
class FakeAuthController extends AuthController {
  FakeAuthController(this._user);

  final User? _user;

  @override
  Future<User?> build() async => _user;

  @override
  Future<void> logout() async => state = const AsyncData(null);
}

// ---------------------------------------------------------------- catalog

CatalogPlant catalogPlant({
  required int id,
  required String name,
  PlantCategory category = PlantCategory.houseplant,
  bool petSafe = false,
  int waterEveryDays = 7,
  bool indoor = true,
}) => CatalogPlant(
  id: id,
  slug: name.toLowerCase().replaceAll(' ', '-'),
  commonName: name,
  scientificName: 'Plantus ${name.toLowerCase()}',
  category: category,
  description: 'A lovely $name.',
  difficulty: Difficulty.easy,
  light: LightLevel.bright,
  waterEveryDays: waterEveryDays,
  humidity: Humidity.medium,
  tempMinC: 15,
  tempMaxC: 30,
  petSafe: petSafe,
  indoor: indoor,
  outdoor: !indoor,
  edible: category == PlantCategory.herb,
  airPurifying: false,
  size: PlantSize.medium,
  tips: ['Water when the top of the soil is dry.'],
  commonProblems: ['Yellow leaves: too much water.'],
);

class FakeCatalog implements CatalogRepository {
  FakeCatalog([List<CatalogPlant>? plants])
    : plants =
          plants ??
          [
            catalogPlant(id: 1, name: 'Monstera'),
            catalogPlant(id: 2, name: 'Spider plant', petSafe: true),
            catalogPlant(
              id: 3,
              name: 'Basil',
              category: PlantCategory.herb,
              petSafe: true,
              waterEveryDays: 2,
              indoor: false,
            ),
          ];

  final List<CatalogPlant> plants;
  final searches = <CatalogFilters>[];

  @override
  Future<List<CatalogPlant>> search(CatalogFilters filters) async {
    searches.add(filters);
    final q = filters.search.trim().toLowerCase();
    return plants
        .where((p) => q.isEmpty || p.commonName.toLowerCase().contains(q))
        .where((p) => !filters.petSafe || p.petSafe)
        .where(
          (p) => filters.category == null || p.category == filters.category,
        )
        .toList();
  }

  @override
  Future<CatalogPlant> get(int id) async =>
      plants.firstWhere((p) => p.id == id);
}

// ---------------------------------------------------------------- the user's garden

/// Holds plants, tasks and history in lists, like a tiny database.
class FakeGarden {
  final plantList = <Plant>[];
  final taskList = <CareTask>[];
  final eventList = <CareEvent>[];
  int _nextId = 1;

  late final plants = _FakePlants(this);
  late final tasks = _FakeTasks(this);

  /// Adds a plant directly (test setup).
  Plant addPlant(
    String nickname, {
    int? waterEveryDays,
    DateTime? lastWateredAt,
    int? catalogId,
  }) {
    final plant = _plant(
      id: _nextId++,
      nickname: nickname,
      catalogId: catalogId,
      waterEveryDays: waterEveryDays,
      lastWateredAt: lastWateredAt,
      createdAt: DateTime.now().subtract(const Duration(days: 30)),
    );
    plantList.insert(0, plant);
    return plant;
  }

  CareTask addTask(
    int plantId,
    String title, {
    DateTime? dueAt,
    TaskCategory category = TaskCategory.other,
  }) {
    final task = CareTask(
      id: _nextId++,
      plantId: plantId,
      title: title,
      category: category,
      priority: TaskPriority.medium,
      dueAt: dueAt,
      createdAt: DateTime.now(),
    );
    taskList.add(task);
    return task;
  }

  void _logEvent(int plantId, CareEventKind kind, String? note) {
    final now = DateTime.now();
    eventList.insert(
      0,
      CareEvent(
        id: _nextId++,
        plantId: plantId,
        kind: kind,
        note: note,
        happenedAt: now,
      ),
    );
    if (kind == CareEventKind.watered) {
      final index = plantList.indexWhere((p) => p.id == plantId);
      final old = plantList[index];
      plantList[index] = _plant(
        id: old.id,
        nickname: old.nickname,
        catalogId: old.catalogId,
        species: old.species,
        placement: old.placement,
        waterEveryDays: old.waterEveryDays,
        lastWateredAt: now,
        createdAt: old.createdAt,
      );
    }
  }
}

/// Builds a Plant and works out `nextWaterAt` the way the server does.
Plant _plant({
  required int id,
  required String nickname,
  required DateTime createdAt,
  int? catalogId,
  String? species,
  Placement placement = Placement.indoor,
  MaturityStage? maturityStage,
  int? waterEveryDays,
  DateTime? lastWateredAt,
  String? notes,
}) => Plant(
  id: id,
  nickname: nickname,
  catalogId: catalogId,
  species: species,
  placement: placement,
  maturityStage: maturityStage,
  waterEveryDays: waterEveryDays,
  lastWateredAt: lastWateredAt,
  // Never watered (that we know of) means due right away.
  nextWaterAt: waterEveryDays == null
      ? null
      : lastWateredAt?.add(Duration(days: waterEveryDays)) ?? createdAt,
  notes: notes,
  createdAt: createdAt,
);

class _FakePlants implements PlantsRepository {
  _FakePlants(this.garden);

  final FakeGarden garden;

  @override
  Future<List<Plant>> list() async => List.of(garden.plantList);

  @override
  Future<Plant> get(int id) async =>
      garden.plantList.firstWhere((p) => p.id == id);

  @override
  Future<Plant> create(PlantDraft draft) async {
    final plant = _plant(
      id: garden._nextId++,
      nickname: draft.nickname,
      catalogId: draft.catalogId,
      species: draft.species,
      placement: draft.placement,
      maturityStage: draft.maturityStage,
      waterEveryDays: draft.waterEveryDays,
      lastWateredAt: draft.lastWateredAt,
      notes: draft.notes,
      createdAt: DateTime.now(),
    );
    garden.plantList.insert(0, plant);
    return plant;
  }

  @override
  Future<Plant> update(int id, PlantDraft draft) async {
    final index = garden.plantList.indexWhere((p) => p.id == id);
    final old = garden.plantList[index];
    return garden.plantList[index] = _plant(
      id: id,
      nickname: draft.nickname,
      catalogId: draft.catalogId,
      species: draft.species,
      placement: draft.placement,
      maturityStage: draft.maturityStage,
      waterEveryDays: draft.waterEveryDays,
      lastWateredAt: old.lastWateredAt,
      notes: draft.notes,
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> delete(int id) async {
    garden.plantList.removeWhere((p) => p.id == id);
    garden.taskList.removeWhere((t) => t.plantId == id);
    garden.eventList.removeWhere((e) => e.plantId == id);
  }

  @override
  Future<List<CareEvent>> events(int plantId) async =>
      garden.eventList.where((e) => e.plantId == plantId).toList();

  @override
  Future<CareEvent> logEvent(
    int plantId,
    CareEventKind kind, {
    String? note,
  }) async {
    garden._logEvent(plantId, kind, note);
    return garden.eventList.first;
  }
}

class _FakeTasks implements TasksRepository {
  _FakeTasks(this.garden);

  final FakeGarden garden;

  @override
  Future<List<CareTask>> listOpen() async =>
      List.of(garden.taskList)..sort(compareTasks);

  @override
  Future<CareTask> create(TaskDraft draft) async {
    final task = garden.addTask(
      draft.plantId,
      draft.title,
      dueAt: draft.dueAt,
      category: draft.category,
    );
    return task;
  }

  @override
  Future<CareTask> complete(int id) async {
    final task = garden.taskList.firstWhere((t) => t.id == id);
    garden.taskList.remove(task);
    if (task.category == TaskCategory.water) {
      garden._logEvent(task.plantId, CareEventKind.watered, task.title);
    }
    return task;
  }

  @override
  Future<void> delete(int id) async =>
      garden.taskList.removeWhere((t) => t.id == id);
}
