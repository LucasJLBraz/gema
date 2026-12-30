import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/theme/app_theme.dart';
import 'package:gema/features/meals/logic/food_search.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/food_history_provider.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/providers/recurring_meal_suggestions_provider.dart';
import 'package:gema/features/meals/widgets/quick_add_sheet.dart';

typedef _Saved = ({
  MealSource source,
  String note,
  int kcal,
  int protein,
  int carb,
  int fat,
  DateTime? at,
  String? planRef,
  String? planSlotId,
});

class _FakeQueue extends MealQueueNotifier {
  final created = <_Saved>[];

  @override
  Future<List<Meal>> build() async => [];

  @override
  Future<int> createMeal({
    required MealSource source,
    String? photoPath,
    List<String> photoPaths = const [],
    String userNote = '',
    int kcalPoint = 0,
    int proteinPoint = 0,
    int carbPoint = 0,
    int fatPoint = 0,
    DateTime? capturedAt,
    String? planRef,
    String? planSlotId,
    bool? planFollowed,
  }) async {
    created.add((
      source: source,
      note: userNote,
      kcal: kcalPoint,
      protein: proteinPoint,
      carb: carbPoint,
      fat: fatPoint,
      at: capturedAt,
      planRef: planRef,
      planSlotId: planSlotId,
    ));
    return 1;
  }
}

final _history = [
  FoodHit(
    name: 'Arroz com frango grelhado, feijão preto e salada de folhas verdes',
    time: DateTime(2026, 12, 27),
    kcal: 500,
    protein: 40,
    carb: 60,
    fat: 10,
  ),
  FoodHit(
    name: 'Iogurte natural',
    time: DateTime(2026, 12, 26),
    kcal: 60,
    protein: 4,
    carb: 5,
    fat: 3,
    isProduct: true,
  ),
];

Finder _field(String label) => find.widgetWithText(TextField, label);

String _text(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

Future<_FakeQueue> _pump(
  WidgetTester tester, {
  DateTime? eatenAt,
  String? planRef,
  String? planSlotId,
  List<MealSuggestion> suggestions = const [],
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  // A keyboard is open for most of this flow.
  tester.view.viewInsets = const FakeViewPadding(bottom: 280);
  addTearDown(tester.view.reset);
  final queue = _FakeQueue();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        mealQueueNotifierProvider.overrideWith(() => queue),
        foodHistoryProvider.overrideWith((ref) async => _history),
        recurringMealSuggestionsProvider.overrideWith(
          (ref) async => suggestions,
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(dark: false),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          resizeToAvoidBottomInset: false,
          body: QuickAddSheet(
            eatenAt: eatenAt,
            planRef: planRef,
            planSlotId: planSlotId,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return queue;
}

Future<void> _type(WidgetTester tester, String label, String value) async {
  await tester.ensureVisible(_field(label));
  await tester.enterText(_field(label), value);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

const _what = 'O que você comeu?';
const _kcal = 'Calorias (kcal)';
const _protein = 'Proteína (g, opcional)';

void main() {
  testWidgets('description comes first and results need two letters', (
    tester,
  ) async {
    await _pump(tester);
    expect(
      tester.getTopLeft(_field(_what)).dy,
      lessThan(tester.getTopLeft(_field(_kcal)).dy),
    );
    await _type(tester, _what, 'a');
    expect(find.byType(ListTile), findsNothing);
    await _type(tester, _what, 'ar');
    expect(find.byType(ListTile), findsOneWidget);
    expect(
      tester.getSize(find.byType(ListTile)).height,
      greaterThanOrEqualTo(48),
    );
    await _type(tester, _what, 'xyz');
    expect(find.byType(ListTile), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a meal result fills the fields and keeps carb and fat', (
    tester,
  ) async {
    final at = DateTime(2026, 12, 27, 12);
    final queue = await _pump(
      tester,
      eatenAt: at,
      planRef: 'p@1',
      planSlotId: 'almoco',
    );
    await _type(tester, _what, 'frango');
    await _tap(tester, find.byType(ListTile));
    expect(find.byType(ListTile), findsNothing);
    expect(_text(tester, _kcal), '500');
    expect(_text(tester, _protein), '40');
    expect(queue.created, isEmpty);

    await _tap(tester, find.text('Adicionar'));
    final saved = queue.created.single;
    expect(saved.source, MealSource.quickAdd);
    expect(saved.note, _history.first.name);
    expect(
      (saved.kcal, saved.protein, saved.carb, saved.fat),
      (500, 40, 60, 10),
    );
    expect((saved.at, saved.planRef, saved.planSlotId), (at, 'p@1', 'almoco'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a product result recalculates by grams', (tester) async {
    final queue = await _pump(tester);
    await _type(tester, _what, 'iog');
    await _tap(tester, find.byType(ListTile));
    expect(_text(tester, 'Gramas'), '100');
    expect(_text(tester, _kcal), '60');

    await _type(tester, 'Gramas', '250');
    expect(_text(tester, _kcal), '150');
    expect(_text(tester, _protein), '10');

    await _tap(tester, find.text('Adicionar'));
    final saved = queue.created.single;
    expect(saved.source, MealSource.barcode);
    expect(saved.note, 'Iogurte natural — 250g');
    expect((saved.kcal, saved.carb, saved.fat), (150, 13, 8));
  });

  testWidgets('typing the kcal unlinks and scales carb and fat', (
    tester,
  ) async {
    final queue = await _pump(tester);
    await _type(tester, _what, 'iog');
    await _tap(tester, find.byType(ListTile));
    await _type(tester, 'Gramas', '200');
    await _type(tester, _protein, '9');
    await _type(tester, _kcal, '2');
    await _type(tester, _kcal, '240');
    expect(_field('Gramas'), findsNothing);
    expect(_text(tester, _protein), '9');

    await _tap(tester, find.text('Adicionar'));
    final saved = queue.created.single;
    expect(saved.source, MealSource.quickAdd);
    expect(saved.note, 'Iogurte natural');
    // 200 g: carb 10, fat 6, then doubled with the kcal (120 to 240).
    expect(
      (saved.kcal, saved.protein, saved.carb, saved.fat),
      (240, 9, 20, 12),
    );
  });

  testWidgets('clearing the description drops the hidden macros', (
    tester,
  ) async {
    final queue = await _pump(tester);
    await _type(tester, _what, 'frango');
    await _tap(tester, find.byType(ListTile));
    await _type(tester, _what, '');
    await _tap(tester, find.text('Adicionar'));
    expect((queue.created.single.carb, queue.created.single.fat), (0, 0));
  });

  testWidgets('writing another food drops the hidden macros too', (
    tester,
  ) async {
    final queue = await _pump(tester);
    await _type(tester, 'O que você comeu?', 'arroz');
    await _tap(tester, find.byIcon(Icons.history));
    await _type(tester, 'O que você comeu?', 'Pizza');
    await _type(tester, 'Calorias (kcal)', '900');
    await _tap(tester, find.text('Adicionar'));
    expect((queue.created.single.carb, queue.created.single.fat), (0, 0));
  });

  testWidgets('recurring suggestions only while the description is empty', (
    tester,
  ) async {
    await _pump(
      tester,
      suggestions: [
        MealSuggestion(
          mealId: 1,
          displayText: _history.first.name,
          emoji: '🍚',
          capturedAt: DateTime(2026, 12, 27, 12),
        ),
      ],
    );
    expect(find.text('Refeições recentes parecidas'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _type(tester, _what, 'ar');
    expect(find.text('Refeições recentes parecidas'), findsNothing);
  });
}
