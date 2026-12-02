import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/core/time_format.dart';
import 'package:garden_guide/features/catalog/data/catalog_repository.dart';
import 'package:garden_guide/features/catalog/domain/catalog_plant.dart';
import 'package:garden_guide/features/plants/domain/care_task.dart';
import 'package:garden_guide/features/plants/domain/plant.dart';
import 'package:garden_guide/features/plants/presentation/garden_widgets.dart';

void main() {
  final now = DateTime(2026, 12, 2, 9, 30); // a Wednesday morning, local time

  group('dates', () {
    test('calendar days ignore the time of day', () {
      expect(calendarDaysBetween(now, DateTime(2026, 12, 2, 23, 59)), 0);
      expect(calendarDaysBetween(now, DateTime(2026, 12, 3, 0, 1)), 1);
      expect(calendarDaysBetween(now, DateTime(2026, 11, 30, 23)), -2);
    });

    test('relative day labels', () {
      expect(relativeDay(DateTime(2026, 12, 2, 18), now: now), 'today');
      expect(relativeDay(DateTime(2026, 12, 3), now: now), 'tomorrow');
      expect(relativeDay(DateTime(2026, 12, 1), now: now), 'yesterday');
      expect(relativeDay(DateTime(2026, 12, 9), now: now), 'in 7 days');
      expect(relativeDay(DateTime(2026, 11, 29), now: now), '3 days ago');
    });

    test('a UTC time from the server is counted in local days', () {
      final utc = now.toUtc().add(const Duration(days: 1));
      expect(calendarDaysBetween(now, utc), 1);
    });
  });

  group('watering status', () {
    Plant plant({int? every, DateTime? last}) => Plant(
      id: 1,
      nickname: 'Monty',
      placement: Placement.indoor,
      createdAt: DateTime(2026, 11, 1),
      waterEveryDays: every,
      lastWateredAt: last,
      nextWaterAt: every == null
          ? null
          : (last ?? DateTime(2026, 11, 1)).add(Duration(days: every)),
    );

    test('labels', () {
      expect(waterStatus(plant(), now: now).text, 'No watering reminders');
      expect(waterStatus(plant(every: 7), now: now), (
        text: 'Check the soil, water if dry',
        urgent: true,
      ));
      expect(
        waterStatus(plant(every: 7, last: DateTime(2026, 11, 23)), now: now),
        (text: 'Water today (2 days late)', urgent: true),
      );
      expect(
        waterStatus(plant(every: 7, last: DateTime(2026, 11, 25)), now: now),
        (text: 'Water today', urgent: true),
      );
      expect(
        waterStatus(plant(every: 7, last: DateTime(2026, 11, 26)), now: now),
        (text: 'Water tomorrow', urgent: false),
      );
      expect(
        waterStatus(plant(every: 7, last: DateTime(2026, 12, 2)), now: now),
        (text: 'Water in 7 days', urgent: false),
      );
    });

    test('needsWater means due today or late', () {
      expect(plant().needsWater(now: now), isFalse);
      expect(
        plant(every: 7, last: DateTime(2026, 11, 25)).needsWater(now: now),
        isTrue,
      );
      expect(
        plant(every: 7, last: DateTime(2026, 11, 26)).needsWater(now: now),
        isFalse,
      );
    });
  });

  test('catalog filters become query parameters', () {
    expect(const CatalogFilters().toQueryParameters(), isEmpty);
    final filters = const CatalogFilters().copyWith(
      search: '  palm ',
      category: () => PlantCategory.houseplant,
      placement: () => Placement.indoor,
      beginnerFriendly: true,
      petSafe: true,
      lowLight: true,
    );
    expect(filters.toQueryParameters(), {
      'q': 'palm',
      'category': 'houseplant',
      'placement': 'indoor',
      'difficulty': 'easy',
      'pet_safe': 'true',
      'light': 'low',
    });
    expect(filters.copyWith(category: () => null).category, isNull);
    expect(filters == filters.copyWith(), isTrue);
  });

  test(
    'JSON from the server parses, including snake_case enums and UTC times',
    () {
      final plant = Plant.fromJson({
        'id': 4,
        'nickname': 'Basil',
        'catalog_id': 3,
        'species': 'Basil',
        'placement': 'outdoor',
        'maturity_stage': 'flowering',
        'health_score': null,
        'health_status': null,
        'water_every_days': 2,
        'last_watered_at': '2026-12-02T04:00:00Z',
        'next_water_at': '2026-12-04T04:00:00Z',
        'notes': null,
        'created_at': '2026-11-01T10:00:00Z',
        'updated_at': '2026-12-02T04:00:00Z',
      });
      expect(plant.placement, Placement.outdoor);
      expect(plant.maturityStage, MaturityStage.flowering);
      expect(plant.lastWateredAt!.isUtc, isTrue);
      expect(
        plant.nextWaterAt!.difference(plant.lastWateredAt!),
        const Duration(days: 2),
      );

      final task = CareTask.fromJson({
        'id': 1,
        'plant_id': 4,
        'title': 'Spray for aphids',
        'category': 'pest_control',
        'priority': 'high',
        'due_at': null,
        'done_at': null,
        'source': 'ai',
        'notes': null,
        'created_at': '2026-12-02T04:00:00Z',
      });
      expect(task.category, TaskCategory.pestControl);
      expect(task.fromAi, isTrue);

      expect(
        () => Plant.fromJson(
          {'placement': 'moon'}..addAll({'id': 1, 'nickname': 'x'}),
        ),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('tasks sort soonest first, undated last', () {
    CareTask task(int id, DateTime? due) => CareTask(
      id: id,
      plantId: 1,
      title: '$id',
      category: TaskCategory.other,
      priority: TaskPriority.medium,
      dueAt: due,
      createdAt: DateTime(2026, 12, 1, 0, 0, id),
    );
    final sorted = [
      task(1, null),
      task(2, DateTime(2026, 12, 9)),
      task(3, DateTime(2026, 12, 3)),
    ]..sort(compareTasks);
    expect(sorted.map((t) => t.id), [3, 2, 1]);
  });
}
