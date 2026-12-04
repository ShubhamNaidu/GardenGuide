import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/features/plants/domain/care_task.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// Widget tests for Phase 2: Home, the catalog and My Plants, all running
/// against the in-memory fakes in fakes.dart.
void main() {
  /// Test on a phone-sized screen (412 x 915 points) instead of the default 800 x 600.
  void usePhoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a new user sees the welcome message on Home and an empty My Plants',
    (tester) async {
      await tester.pumpWidget(testApp(user: ana));
      await tester.pumpAndSettle();
      expect(find.text('Find a plant in the catalog'), findsOneWidget);

      await openTab(tester, 'My Plants');
      expect(find.text('No plants yet'), findsOneWidget);
    },
  );

  testWidgets('Home lists what is due today; watering clears it', (
    tester,
  ) async {
    final garden = FakeGarden();
    final monty = garden.addPlant(
      'Monty',
      waterEveryDays: 7,
      lastWateredAt: DateTime.now().subtract(const Duration(days: 8)),
    );
    garden.addPlant(
      'Cactus',
      waterEveryDays: 14,
      lastWateredAt: DateTime.now(),
    );
    garden.addTask(monty.id, 'Repot Monty', dueAt: DateTime.now());
    garden.addTask(monty.id, 'Buy fertilizer');

    await tester.pumpWidget(testApp(user: ana, garden: garden));
    await tester.pumpAndSettle();

    expect(find.text('Water Monty'), findsOneWidget);
    expect(find.text('Water today (1 day late)'), findsOneWidget);
    expect(find.text('Repot Monty'), findsOneWidget);
    expect(find.text('Water Cactus'), findsNothing); // not due for two weeks
    expect(find.text('Anytime'), findsOneWidget); // the task without a date
    expect(find.text('Buy fertilizer'), findsOneWidget);

    await tester.tap(find.byTooltip('Mark Monty as watered'));
    await tester.pumpAndSettle();

    // Watered: it leaves "Today" and shows up again a week from now.
    expect(find.text('Water today (1 day late)'), findsNothing);
    expect(find.text('Coming up this week'), findsOneWidget);
    expect(find.text('Water in 7 days'), findsOneWidget);
    expect(find.text('Watered Monty. Next time: in 7 days.'), findsOneWidget);
    expect(garden.eventList.single.plantId, monty.id);
  });

  testWidgets('ticking off a task removes it', (tester) async {
    final garden = FakeGarden();
    final monty = garden.addPlant(
      'Monty',
      waterEveryDays: 7,
      lastWateredAt: DateTime.now(),
    );
    garden.addTask(
      monty.id,
      'Repot Monty',
      dueAt: DateTime.now(),
      category: TaskCategory.repot,
    );

    await tester.pumpWidget(testApp(user: ana, garden: garden));
    await tester.pumpAndSettle();
    expect(find.text('All caught up'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Mark "Repot Monty" as done'));
    await tester.pumpAndSettle();

    expect(find.text('Repot Monty'), findsNothing);
    expect(find.text('All caught up'), findsOneWidget);
    expect(garden.taskList, isEmpty);
  });

  testWidgets('catalog filters ask the server again', (tester) async {
    final catalog = FakeCatalog();
    await tester.pumpWidget(testApp(user: ana, catalog: catalog));
    await tester.pumpAndSettle();
    await openTab(tester, 'Catalog');

    expect(find.text('3 plants'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Pet-safe'));
    await tester.pumpAndSettle();

    expect(catalog.searches.last.petSafe, isTrue);
    expect(find.text('2 plants'), findsOneWidget);
    expect(find.text('Monstera'), findsNothing);

    // Typing searches after a short pause (debounce).
    await tester.enterText(find.byType(TextField), 'bas');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(catalog.searches.last.search, 'bas');
    expect(find.text('1 plant'), findsOneWidget);
    expect(find.text('Spider plant'), findsNothing);
  });

  testWidgets('add a plant from the catalog, then see it in My Plants', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final garden = FakeGarden();
    await tester.pumpWidget(testApp(user: ana, garden: garden));
    await tester.pumpAndSettle();
    await openTab(tester, 'Catalog');

    await tester.tap(find.text('Basil'));
    await tester.pumpAndSettle();
    expect(find.text('A lovely Basil.'), findsOneWidget);

    await tester.tap(find.text('Add to my garden'));
    await tester.pumpAndSettle();
    // The form is pre-filled from the catalog.
    expect(find.text('Add a plant'), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'Basil'),
      findsNWidgets(2),
    ); // nickname + kind
    expect(find.text('2 days'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nickname'),
      'Balcony basil',
    );
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Add to my garden'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add to my garden'));
    await tester.pumpAndSettle();

    final saved = garden.plantList.single;
    expect(saved.nickname, 'Balcony basil');
    expect(saved.catalogId, 3);
    expect(saved.waterEveryDays, 2);
    expect(
      saved.placement.name,
      'outdoor',
    ); // the catalog says basil grows outdoors

    // We land on the new plant's page, in the My Plants tab.
    expect(find.text('Balcony basil'), findsWidgets);
    expect(find.text('I watered it'), findsOneWidget);
    expect(find.text('Care guide'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('My Plants'), findsWidgets);
    expect(find.text('Check the soil, water if dry'), findsOneWidget);
  });

  testWidgets('the add form needs a nickname', (tester) async {
    usePhoneScreen(tester);
    final garden = FakeGarden();
    await tester.pumpWidget(testApp(user: ana, garden: garden));
    await tester.pumpAndSettle();
    await openTab(tester, 'My Plants');

    await tester.tap(find.byTooltip('Add a plant'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Add to my garden'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add to my garden'));
    await tester.pumpAndSettle();

    expect(find.text('Give your plant a name'), findsOneWidget);
    expect(garden.plantList, isEmpty);
  });

  testWidgets('add a task on a plant page', (tester) async {
    final garden = FakeGarden();
    garden.addPlant('Monty', waterEveryDays: 7, lastWateredAt: DateTime.now());
    await tester.pumpWidget(testApp(user: ana, garden: garden));
    await tester.pumpAndSettle();
    await openTab(tester, 'My Plants');

    await tester.tap(find.text('Monty'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing planned'), findsOneWidget);

    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'What needs doing?'),
      'Repot',
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tomorrow'));
    await tester.tap(find.widgetWithText(FilledButton, 'Add task'));
    await tester.pumpAndSettle();

    expect(find.text('Repot'), findsOneWidget);
    expect(find.text('Due tomorrow'), findsOneWidget);
    expect(garden.taskList.single.title, 'Repot');
  });
}
