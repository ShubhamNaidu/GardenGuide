import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:garden_guide/app/app.dart';
import 'package:garden_guide/features/analysis/data/analysis_repository.dart';
import 'package:garden_guide/features/analysis/domain/analysis.dart';
import 'package:garden_guide/features/camera/photo_picker.dart';
import 'package:garden_guide/features/catalog/domain/recommendation.dart';
import 'package:garden_guide/features/auth/application/auth_controller.dart';
import 'package:garden_guide/features/auth/domain/user.dart';
import 'package:garden_guide/features/chat/data/chat_repository.dart';
import 'package:garden_guide/features/chat/domain/chat.dart';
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
/// Pass [auth] to replace the fake sign-in check (for example, one that fails).
Widget testApp({
  User? user,
  AuthController Function()? auth,
  FakeGarden? garden,
  FakeCatalog? catalog,
  FakeAnalysis? analysis,
  FakePhotoPicker? picker,
  FakeChat? chat,
}) {
  final fakeGarden = garden ?? FakeGarden();
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        auth ?? () => FakeAuthController(user),
      ),
      catalogRepositoryProvider.overrideWithValue(catalog ?? FakeCatalog()),
      plantsRepositoryProvider.overrideWithValue(fakeGarden.plants),
      tasksRepositoryProvider.overrideWithValue(fakeGarden.tasks),
      analysisRepositoryProvider.overrideWithValue(
        analysis ?? FakeAnalysis(fakeGarden),
      ),
      chatRepositoryProvider.overrideWithValue(chat ?? FakeChat()),
      photoPickerProvider.overrideWithValue(picker ?? FakePhotoPicker()),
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

  final quizzes = <RecommendQuiz>[];

  @override
  Future<RecommendResult> recommend(RecommendQuiz quiz) async {
    quizzes.add(quiz);
    return RecommendResult(
      picks: [
        Recommendation(plant: plants[1], reason: 'Safe for your cat.'),
        Recommendation(plant: plants[2], reason: 'Loves your sunny balcony.'),
      ],
      tip: 'Start with one or two plants.',
      model: 'claude-opus-5-5',
      inputTokens: 1200,
      outputTokens: 300,
      estimatedCostUsd: 0.011,
    );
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
  int? healthScore,
  String? healthStatus,
  bool hasPhoto = false,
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
  healthScore: healthScore,
  healthStatus: healthStatus,
  hasPhoto: hasPhoto,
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

// ---------------------------------------------------------------- photo checks

/// A 1x1 PNG, so Image.memory has something real to decode.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

/// The same JSON the backend sends for a typical answer: a stressed monstera.
Map<String, dynamic> monsteraAnalysisJson({int id = 1, int? plantId}) => {
  'id': id,
  'plant_id': plantId,
  'note': 'Leaves going yellow',
  'saved': false,
  'created_at': DateTime.now().toUtc().toIso8601String(),
  'catalog_match': {'id': 1, 'common_name': 'Monstera'},
  'model': 'claude-opus-5-5',
  'input_tokens': 1800,
  'output_tokens': 700,
  'estimated_cost_usd': 0.0212,
  'result': {
    'is_plant': true,
    'image_quality_ok': true,
    'retake_tip': null,
    'species': {
      'common_name': 'Monstera',
      'scientific_name': 'Monstera deliciosa',
      'confidence': 0.92,
    },
    'alternatives': [],
    'maturity_stage': 'juvenile',
    'health': {
      'score': 62,
      'status': 'stressed',
      'summary': 'Mostly healthy, but the lower leaves are yellowing.',
    },
    'issues': [
      {
        'name': 'Overwatering',
        'visual_evidence': 'Yellow lower leaves',
        'likelihood': 'high',
        'severity': 'moderate',
      },
    ],
    'actions': [
      {
        'title': 'Let the soil dry out',
        'detail': 'Wait until the top 5 cm are dry.',
        'category': 'check',
        'priority': 'high',
        'due_in_days': 0,
      },
      {
        'title': 'Repot into a pot with drainage',
        'detail': 'Use a chunky mix.',
        'category': 'repot',
        'priority': 'low',
        'due_in_days': 14,
      },
    ],
    'care_summary': {
      'water': 'When the top 5 cm are dry',
      'light': 'Bright, indirect',
      'humidity': 'Medium',
      'temperature': '18-30 °C',
    },
    'toxicity_note': 'Toxic to cats and dogs if chewed.',
    'needs_expert': false,
    'trend_note': null,
  },
};

Map<String, dynamic> notAPlantJson({int id = 1}) {
  final json = monsteraAnalysisJson(id: id);
  json['catalog_match'] = null;
  json['result'] = {
    'is_plant': false,
    'image_quality_ok': true,
    'retake_tip': 'This looks like a cup of tea. Point the camera at a plant.',
    'species': null,
    'alternatives': [],
    'maturity_stage': null,
    'health': null,
    'issues': [],
    'actions': [],
    'care_summary': null,
    'toxicity_note': null,
    'needs_expert': false,
    'trend_note': null,
  };
  return json;
}

/// Pretends to be the backend's /analysis endpoints, saving into [garden].
class FakeAnalysis implements AnalysisRepository {
  FakeAnalysis(this.garden, {Map<String, dynamic>? reply})
    : reply = reply ?? monsteraAnalysisJson();

  final FakeGarden garden;
  Map<String, dynamic> reply;
  final requests = <({String photoPath, String? note, int? plantId})>[];
  final _analyses = <int, PlantAnalysis>{};

  @override
  Future<PlantAnalysis> analyze({
    required String photoPath,
    String? note,
    int? plantId,
  }) async {
    requests.add((photoPath: photoPath, note: note, plantId: plantId));
    final analysis = PlantAnalysis.fromJson({...reply, 'plant_id': plantId});
    return _analyses[analysis.id] = analysis;
  }

  @override
  Future<PlantAnalysis> get(int id) async =>
      _analyses[id] ?? PlantAnalysis.fromJson({...reply, 'id': id});

  @override
  Future<Uint8List> photo(int analysisId) async => tinyPng;

  @override
  Future<Uint8List> plantPhoto(int plantId) async => tinyPng;

  @override
  Future<(Plant, int)> save(
    int analysisId, {
    int? plantId,
    String? nickname,
    List<int> actionIndexes = const [],
  }) async {
    final analysis = await get(analysisId);
    final result = analysis.result;
    final Plant plant;
    if (plantId != null) {
      final index = garden.plantList.indexWhere((p) => p.id == plantId);
      final old = garden.plantList[index];
      plant = garden.plantList[index] = _plant(
        id: old.id,
        nickname: old.nickname,
        species: old.species ?? result.species!.commonName,
        waterEveryDays: old.waterEveryDays,
        lastWateredAt: old.lastWateredAt,
        createdAt: old.createdAt,
        healthScore: result.health?.score,
        healthStatus: result.health?.status.apiName,
        hasPhoto: true,
      );
    } else {
      plant = _plant(
        id: garden._nextId++,
        nickname: nickname ?? result.species!.commonName,
        species: result.species!.commonName,
        catalogId: analysis.catalogMatchId,
        waterEveryDays: 7,
        createdAt: DateTime.now(),
        healthScore: result.health?.score,
        healthStatus: result.health?.status.apiName,
        hasPhoto: true,
      );
      garden.plantList.insert(0, plant);
    }
    for (final i in actionIndexes) {
      final action = result.actions[i];
      garden.addTask(
        plant.id,
        action.title,
        category: action.category,
        dueAt: DateTime.now().add(Duration(days: action.dueInDays)),
      );
    }
    return (plant, actionIndexes.length);
  }

  @override
  Future<List<AnalysisSummary>> forPlant(int plantId) async => const [];
}

/// Returns [path] instead of opening the real camera, or throws [error].
class FakePhotoPicker implements PhotoPicker {
  FakePhotoPicker({this.path, this.error});

  String? path;
  Object? error;
  final sources = <ImageSource>[];

  @override
  Future<String?> pick(ImageSource source) async {
    sources.add(source);
    if (error != null) throw error!;
    return path;
  }
}

// ---------------------------------------------------------------- chat

class FakeChat implements ChatRepository {
  List<Map<String, dynamic>> events = [];
  final sent = <String>[];
  final answers = <(int, bool)>[];

  @override
  Future<List<ChatMessage>> load() async => const [];

  @override
  Future<List<ChatMessage>> startNew() async => const [];

  @override
  Stream<Map<String, dynamic>> send(String text, {String? photoPath}) {
    sent.add(text);
    return Stream.fromIterable(events);
  }

  @override
  Future<void> answerAction(int id, {required bool confirm}) async =>
      answers.add((id, confirm));
}
