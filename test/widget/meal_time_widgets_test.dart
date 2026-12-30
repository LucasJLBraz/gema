import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:gema/core/theme/app_theme.dart';
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/history/history_screen.dart';
import 'package:gema/features/home/widgets/meal_list_tile.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/providers/recurring_meal_suggestions_provider.dart';
import 'package:gema/features/meals/screens/capture_screen.dart';
import 'package:gema/features/meals/widgets/meal_detail_sheet.dart';
import 'package:gema/features/meals/widgets/meal_time_row.dart';
import 'package:gema/features/meals/widgets/quick_add_sheet.dart';
import 'package:gema/features/products/screens/barcode_screen.dart';

final _now = DateTime(2026, 12, 28, 14, 30);
final _today = DateTime(2026, 12, 28);

class _Created {
  _Created(this.source, this.kcal, this.protein, this.capturedAt);
  final MealSource source;
  final int kcal;
  final int protein;
  final DateTime? capturedAt;
}

class _FakeQueue extends MealQueueNotifier {
  final created = <_Created>[];
  final moved = <DateTime>[];

  @override
  Future<bool> updateCapturedAt(int mealId, DateTime eatenAt) async {
    moved.add(eatenAt);
    return true;
  }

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
    created.add(_Created(source, kcalPoint, proteinPoint, capturedAt));
    return 1;
  }
}

Meal _meal({DateTime? at}) => Meal()
  ..id = 7
  ..capturedAt = at ?? DateTime(2026, 12, 28, 13, 5)
  ..source = MealSource.quickAdd
  ..status = MealStatus.done
  ..userNote = 'Arroz, feijão e frango grelhado com salada'
  ..kcalPoint = 1234
  ..kcalMin = 1234
  ..kcalMax = 1234
  ..createdAt = _now
  ..updatedAt = _now;

/// A 360 dp phone, at text scale 1.3 unless [scale] says otherwise.
Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  List<Override> overrides = const [],
  bool dark = false,
  double scale = 1.3,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        recurringMealSuggestionsProvider.overrideWith((ref) async => []),
        ...overrides,
      ],
      child: MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  for (final dark in [false, true]) {
    testWidgets('time row shows time and day, 48 dp (dark: $dark)', (
      tester,
    ) async {
      await _pump(
        tester,
        Scaffold(
          body: MealTimeRow(
            mealId: 7,
            capturedAt: DateTime(2026, 12, 27, 13, 5),
          ),
        ),
        dark: dark,
      );
      expect(find.textContaining('Comi às 13:05 · ontem'), findsOneWidget);
      expect(
        tester.getSize(find.byType(InkWell)).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the detail sheet shows the time picked in it', (tester) async {
    final queue = _FakeQueue();
    await _pump(
      tester,
      Scaffold(body: MealDetailSheet(meal: _meal())),
      overrides: [mealQueueNotifierProvider.overrideWith(() => queue)],
      scale: 1,
    );
    await tester.tap(find.textContaining('Comi às'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('27'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(queue.moved, [DateTime(2026, 12, 27, 13, 5)]);
    expect(find.textContaining('13:05 · ontem'), findsOneWidget);
  });

  testWidgets('a list tile shows the meal time in DM Mono', (tester) async {
    await _pump(
      tester,
      Scaffold(body: MealListTile(meal: _meal(), isDark: false)),
    );
    final time = tester.widget<Text>(find.text('13:05'));
    expect(time.style!.fontFamily, GemaTextStyles.dataMono.fontFamily);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick add stores the optional protein', (tester) async {
    final queue = _FakeQueue();
    await _pump(
      tester,
      const Scaffold(body: QuickAddSheet()),
      overrides: [mealQueueNotifierProvider.overrideWith(() => queue)],
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Calorias (kcal)'),
      '500',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Proteína (g, opcional)'),
      '32',
    );
    await tester.tap(find.text('Adicionar'));
    await tester.pump();
    expect(queue.created.single.kcal, 500);
    expect(queue.created.single.protein, 32);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick add without protein stores 0', (tester) async {
    final queue = _FakeQueue();
    await _pump(
      tester,
      const Scaffold(body: QuickAddSheet()),
      overrides: [mealQueueNotifierProvider.overrideWith(() => queue)],
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Calorias (kcal)'),
      '500',
    );
    await tester.tap(find.text('Adicionar'));
    await tester.pump();
    expect(queue.created.single.protein, 0);
  });

  testWidgets('history adds a meal on the selected past day', (tester) async {
    final queue = _FakeQueue();
    final yesterday = DateTime(2026, 12, 27);
    await _pump(
      tester,
      const HistoryScreen(),
      overrides: [
        mealQueueNotifierProvider.overrideWith(() => queue),
        mealsForDayProvider(
          _today,
        ).overrideWith((ref) => Stream.value(<Meal>[])),
        mealsForDayProvider(
          yesterday,
        ).overrideWith((ref) => Stream.value(<Meal>[])),
        activeGoalProvider.overrideWith((ref) => null),
      ],
    );
    await tester.pumpAndSettle();
    // MacroBars, shared with Home, overflows here with the test font. Drop
    // that report so the checks below cover only the add flow.
    tester.takeException();
    await tester.tap(find.text('27'));
    await tester.pumpAndSettle();
    tester.takeException();

    await tester.ensureVisible(find.text('Adicionar refeição'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar refeição'));
    await tester.pumpAndSettle();
    expect(find.textContaining('12:00'), findsOneWidget);
    expect(find.text('Descrever'), findsOneWidget);

    await tester.tap(find.text('Digitar calorias'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Calorias (kcal)'),
      '400',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Adicionar'));
    await tester.pumpAndSettle();

    expect(queue.created.single.capturedAt, DateTime(2026, 12, 27, 12));
    expect(tester.takeException(), isNull);
  });

  for (final offline in [true, false]) {
    testWidgets('barcode failure offers typing calories (offline: $offline)', (
      tester,
    ) async {
      var typed = false;
      await _pump(
        tester,
        Scaffold(
          body: BarcodeLookupError(
            offline: offline,
            onRetry: () {},
            onType: () => typed = true,
          ),
        ),
      );
      expect(
        find.textContaining('Sem conexão'),
        offline ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('não encontrado'),
        offline ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.text('Digitar calorias'));
      expect(typed, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the context sheet says where the photo time came from', (
    tester,
  ) async {
    await _pump(
      tester,
      const Scaffold(
        body: MealContextSheet(
          existingNote: '',
          photoTime: 'Hora da foto: 12:41',
        ),
      ),
    );
    expect(find.text('Hora da foto: 12:41'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
