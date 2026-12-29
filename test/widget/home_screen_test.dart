import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/theme/app_theme.dart';
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/gamification/providers/xp_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/home/home_screen.dart';
import 'package:gema/features/home/widgets/next_meal_plan_card.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/providers/recurring_meal_suggestions_provider.dart';
import 'package:gema/features/meals/widgets/recurring_meal_suggestions.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/reminders/models/reminder_settings.dart';
import 'package:gema/features/reminders/providers/reminder_provider.dart';
import 'package:gema/features/water/providers/water_provider.dart';

class _FakeMealQueueNotifier extends MealQueueNotifier {
  int? lastLoggedSlotKcal;
  String? lastLoggedSlotId;
  int? deletedMealId;
  int nextId = 100;

  @override
  Future<List<Meal>> build() async => [];

  @override
  Future<int> logPlanMeal({
    required PlanDoc plan,
    required String slotId,
    required String variantId,
    required Map<String, List<String>> selection,
    required DateTime eatenAt,
    PlanDetail? detail,
  }) async {
    lastLoggedSlotId = slotId;
    return ++nextId;
  }

  @override
  Future<void> deleteMeal(int mealId) async {
    deletedMealId = mealId;
  }
}

class _FakeTodayWaterMl extends TodayWaterMl {
  _FakeTodayWaterMl([List<int>? added, List<int>? removed])
    : added = added ?? [],
      removed = removed ?? [];

  final List<int> added;
  final List<int> removed;

  @override
  Future<int> build() async => 0;

  @override
  Future<void> add(int ml) async => added.add(ml);

  @override
  Future<void> remove(int ml) async => removed.add(ml);
}

MealPlan _sampleMealPlanRecord() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return MealPlan()
    ..id = 1
    ..planId = 'exemplo'
    ..revision = 1
    ..name = 'Plano de exemplo'
    ..schemaVersion = 1
    ..sourceJson = raw
    ..importedAt = DateTime(2026, 12, 28, 7, 0)
    ..isActive = true;
}

Future<_FakeMealQueueNotifier> _pumpHome(
  WidgetTester tester, {
  required List<MealSuggestion> suggestions,
  MealPlan? activePlan,
  DateTime? now,
  WaterReminderSetting? water,
  List<int>? added,
  List<int>? removed,
  Widget home = const HomeScreen(),
  ThemeData? theme,
}) async {
  final fakeNotifier = _FakeMealQueueNotifier();
  final fixedNow = now ?? DateTime(2026, 12, 28, 8, 10);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => fixedNow),
        activeGoalProvider.overrideWith((ref) async => null),
        todayMealsProvider.overrideWith((ref) => Stream.value(<Meal>[])),
        todayWaterMlProvider.overrideWith(
          () => _FakeTodayWaterMl(added, removed),
        ),
        waterReminderSettingProvider.overrideWith(
          (ref) => Stream.value(water ?? WaterReminderSetting()),
        ),
        planReminderConfigProvider.overrideWith(
          (ref) => Stream.value(PlanReminderConfig.empty),
        ),
        xpLevelProvider.overrideWith((ref) async => 0),
        mealQueueNotifierProvider.overrideWith(() => fakeNotifier),
        recurringMealSuggestionsProvider.overrideWith(
          (ref) async => suggestions,
        ),
        activePlanRecordProvider.overrideWith(
          (ref) => Stream.value(activePlan),
        ),
        planHistoricalMealsProvider.overrideWith(
          (ref) => Stream.value(<Meal>[]),
        ),
      ],
      child: MaterialApp(theme: theme, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return fakeNotifier;
}

void main() {
  testWidgets('Quick Add sheet shows recurring meal suggestions', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      suggestions: [
        MealSuggestion(
          mealId: 1,
          displayText: 'café com leite e pão',
          emoji: '☕',
          capturedAt: DateTime.now(),
        ),
      ],
    );

    await tester.ensureVisible(find.text('Digitar kcal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Digitar kcal'));
    await tester.pumpAndSettle();

    expect(find.byType(RecurringMealSuggestions), findsOneWidget);
    expect(find.textContaining('café com leite e pão'), findsOneWidget);
  });

  testWidgets(
    'Quick Add sheet shows nothing extra when there are no suggestions',
    (tester) async {
      await _pumpHome(tester, suggestions: const []);

      await tester.ensureVisible(find.text('Digitar kcal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Digitar kcal'));
      await tester.pumpAndSettle();

      expect(find.byType(RecurringMealSuggestions), findsOneWidget);
      expect(find.text('Refeições recentes parecidas'), findsNothing);
    },
  );

  testWidgets('Home without active plan hides next-meal card', (tester) async {
    await _pumpHome(tester, suggestions: const [], activePlan: null);

    expect(find.byType(NextMealPlanCard), findsOneWidget);
    expect(find.text('Comi'), findsNothing);
    expect(find.text('Plano de hoje encerrado'), findsNothing);
  });

  testWidgets(
    'Home with active plan shows current slot card, Comi logs and Desfazer deletes',
    (tester) async {
      final fakeNotifier = await _pumpHome(
        tester,
        suggestions: const [],
        activePlan: _sampleMealPlanRecord(),
        now: DateTime(2026, 12, 28, 8, 10),
      );

      expect(find.text('AGORA · 08:00'), findsOneWidget);
      expect(find.text('Café da manhã'), findsOneWidget);
      expect(find.text('~296 kcal'), findsOneWidget);

      expect(find.byTooltip('Comi, avaliar pela foto'), findsOneWidget);
      await tester.tap(find.text('Comi'));
      await tester.pumpAndSettle();

      expect(fakeNotifier.lastLoggedSlotId, 'cafe');
      expect(find.text('Desfazer'), findsOneWidget);

      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();

      expect(fakeNotifier.deletedMealId, 101);
    },
  );

  testWidgets('a "Bebi" route records once and Desfazer removes it', (
    tester,
  ) async {
    final added = <int>[];
    final removed = <int>[];
    await _pumpHome(
      tester,
      suggestions: const [],
      added: added,
      removed: removed,
      home: const HomeScreen(drank: '2500', drankOn: '2026-12-28'),
    );
    expect(added, [2500]);

    tester.element(find.byType(HomeScreen)).markNeedsBuild();
    await tester.pumpAndSettle();
    expect(added, [2500]);

    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(removed, [2500]);
  });

  for (final (label, drank, day) in [
    ('another day', '300', '2026-12-27'),
    ('too much', '3001', '2026-12-28'),
    ('zero', '0', '2026-12-28'),
    ('not a number', 'x', '2026-12-28'),
  ]) {
    testWidgets('a "Bebi" route records nothing: $label', (tester) async {
      final added = <int>[];
      await _pumpHome(
        tester,
        suggestions: const [],
        added: added,
        home: HomeScreen(drank: drank, drankOn: day),
      );
      expect(added, isEmpty);
      expect(find.text('Desfazer'), findsNothing);
    });
  }

  for (final dark in [false, true]) {
    testWidgets('Home reads the water goal and logs a bottle, dark: $dark', (
      tester,
    ) async {
      // The default test font is far wider than the app's: measure with the real one.
      for (final (family, files) in [
        ('PlusJakartaSans', ['400', '500', '600', '700', '800']),
        ('DMMono', ['Medium']),
      ]) {
        final loader = FontLoader(family);
        for (final file in files) {
          loader.addFont(rootBundle.load('assets/fonts/$family-$file.ttf'));
        }
        await loader.load();
      }
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final added = <int>[];
      await _pumpHome(
        tester,
        suggestions: const [],
        added: added,
        theme: buildTheme(dark: dark),
        water: WaterReminderSetting()
          ..dailyGoalMl = 3250
          ..bottleMl = 2137,
      );
      expect(
        find.textContaining('3,25\u00A0L', findRichText: true),
        findsWidgets,
      );

      final button = find.text('+1 garrafa (2137 ml)');
      await tester.ensureVisible(button);
      await tester.tap(button);
      expect(added, [2137]);

      await tester.longPress(button);
      await tester.pumpAndSettle();
      expect(find.text('Tamanho da garrafa'), findsOneWidget);
    });
  }

  testWidgets('without a bottle the button asks for one', (tester) async {
    await _pumpHome(tester, suggestions: const []);
    await tester.ensureVisible(find.text('Definir garrafa'));
    await tester.tap(find.text('Definir garrafa'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('ml-dialog-field')))
          .controller!
          .text,
      isEmpty,
    );
  });
}
