import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garden_guide/app/app.dart';
import 'package:garden_guide/app/router.dart';
import 'package:garden_guide/features/camera/photo_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

/// Widget tests for Phase 3: taking a photo, reading the AI's answer, saving
/// it, and the "Recommend for me" quiz. The AI and the camera are fakes.
void main() {
  late Directory tempDir;
  late String photoPath;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('garden_test');
    photoPath = '${tempDir.path}/plant.png';
    File(photoPath).writeAsBytesSync(tinyPng);
  });
  tearDownAll(() => tempDir.deleteSync(recursive: true));

  void usePhoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// Opens any page directly, as if the user had navigated there.
  Future<void> openRoute(WidgetTester tester, String location) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GardenGuideApp)),
    );
    container.read(routerProvider).push(location);
    await tester.pumpAndSettle();
  }

  /// Long pages only build what's near the screen, so scroll until [finder]
  /// exists and is visible.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.dragUntilVisible(
      finder,
      find.byType(ListView).first,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await scrollTo(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('pick a photo, say which plant, and get the AI answer', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final garden = FakeGarden()..addPlant('Monty', waterEveryDays: 7);
    final analysis = FakeAnalysis(garden);
    final picker = FakePhotoPicker(path: photoPath);
    await tester.pumpWidget(
      testApp(user: ana, garden: garden, analysis: analysis, picker: picker),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Take a plant photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from library'));
    await tester.pumpAndSettle();
    expect(picker.sources, [ImageSource.gallery]);

    // Pick "Monty" as the plant and add a note.
    await tester.tap(find.text('A new plant (not in My Plants yet)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monty').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Anything worrying you? (optional)'),
      'Leaves going yellow',
    );
    await tapVisible(tester, find.text('Check my plant'));

    expect(analysis.requests.single.note, 'Leaves going yellow');
    expect(analysis.requests.single.plantId, garden.plantList.single.id);
    expect(analysis.requests.single.photoPath, photoPath);

    // The result screen replaced the camera screen.
    expect(find.text('Monstera'), findsOneWidget);
    expect(find.text('92% sure'), findsOneWidget);
    expect(find.text('Stressed'), findsOneWidget);
    expect(find.text('Overwatering'), findsOneWidget);
    await scrollTo(tester, find.text('Save to Monty'));
    expect(find.text('Save to Monty'), findsOneWidget);
  });

  testWidgets('a denied camera permission offers to open Settings', (
    tester,
  ) async {
    final picker = FakePhotoPicker(
      error: const PhotoPermissionDenied(camera: true),
    );
    await tester.pumpWidget(testApp(user: ana, picker: picker));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Take a plant photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();

    expect(find.text('Camera access is off'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Camera access is off'), findsNothing);
  });

  testWidgets('save a new plant with the chosen next steps', (tester) async {
    usePhoneScreen(tester);
    final garden = FakeGarden();
    await tester.pumpWidget(
      testApp(user: ana, garden: garden, analysis: FakeAnalysis(garden)),
    );
    await tester.pumpAndSettle();
    await openRoute(tester, '/analysis/1');

    expect(find.text('Toxic to cats and dogs if chewed.'), findsOneWidget);
    await scrollTo(tester, find.textContaining('output tokens'));
    expect(
      find.textContaining('1800 input + 700 output tokens'),
      findsOneWidget,
    );

    // Keep the first step, drop "Repot".
    await tapVisible(tester, find.text('Repot into a pot with drainage'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Name for your plant'),
      'Monty',
    );
    await tapVisible(tester, find.text('Add to My Plants'));

    final plant = garden.plantList.single;
    expect(plant.nickname, 'Monty');
    expect(plant.healthScore, 62);
    expect(garden.taskList.map((t) => t.title), ['Let the soil dry out']);

    // We land on the new plant's page.
    expect(find.text('Check its health with a photo'), findsOneWidget);
    expect(find.text('Let the soil dry out'), findsOneWidget);
    expect(find.text('Health 62/100'), findsOneWidget);
  });

  testWidgets('a photo that is not a plant can only be retaken', (
    tester,
  ) async {
    final garden = FakeGarden();
    await tester.pumpWidget(
      testApp(
        user: ana,
        garden: garden,
        analysis: FakeAnalysis(garden, reply: notAPlantJson()),
      ),
    );
    await tester.pumpAndSettle();
    await openRoute(tester, '/analysis/1');

    expect(find.text("That doesn't look like a plant"), findsOneWidget);
    expect(find.textContaining('cup of tea'), findsOneWidget);
    expect(find.text('Try another photo'), findsOneWidget);
    expect(find.text('Add to My Plants'), findsNothing);
  });

  testWidgets('the recommend quiz shows picks with reasons', (tester) async {
    usePhoneScreen(tester);
    final catalog = FakeCatalog();
    await tester.pumpWidget(testApp(user: ana, catalog: catalog));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Catalog'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Recommend for me'));
    await tester.pumpAndSettle();

    // The first three questions are required.
    await tapVisible(tester, find.text('Find my plants'));
    expect(
      find.text('Please answer the first three questions.'),
      findsOneWidget,
    );

    // Back to the top to answer the questions.
    await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Balcony or windowsill outside'));
    await tester.tap(find.text('A few hours of sun'));
    await tester.tap(find.text('About 15 minutes a week'));
    await tester.tap(find.text('Herbs to cook with'));
    await tapVisible(tester, find.text('Find my plants'));

    final quiz = catalog.quizzes.single;
    expect(quiz.place, 'Balcony or windowsill outside');
    expect(quiz.wants, ['Herbs to cook with']);
    expect(find.text('Start with one or two plants.'), findsOneWidget);
    expect(find.text('Safe for your cat.'), findsOneWidget);
    expect(find.text('Loves your sunny balcony.'), findsOneWidget);
    expect(find.text('Basil'), findsOneWidget);
  });
}
