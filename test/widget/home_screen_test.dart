import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/gamification/providers/xp_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/home/home_screen.dart';
import 'package:gema/features/home/widgets/next_meal_plan_card.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/providers/recurring_meal_suggestions_provider.dart';
import 'package:gema/features/meals/widgets/recurring_meal_suggestions.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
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
  @override
  Future<int> build() async => 0;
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
}) async {
  final fakeNotifier = _FakeMealQueueNotifier();
  final fixedNow = now ?? DateTime(2026, 12, 28, 8, 10);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => fixedNow),
        activeGoalProvider.overrideWith((ref) async => null),
        todayMealsProvider.overrideWith((ref) => Stream.value(<Meal>[])),
        todayWaterMlProvider.overrideWith(() => _FakeTodayWaterMl()),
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
      child: const MaterialApp(home: HomeScreen()),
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

    await tester.tap(find.text('⚡ Quick Add'));
    await tester.pumpAndSettle();

    expect(find.byType(RecurringMealSuggestions), findsOneWidget);
    expect(find.textContaining('café com leite e pão'), findsOneWidget);
  });

  testWidgets(
    'Quick Add sheet shows nothing extra when there are no suggestions',
    (tester) async {
      await _pumpHome(tester, suggestions: const []);

      await tester.tap(find.text('⚡ Quick Add'));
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

      await tester.tap(find.text('Comi'));
      await tester.pumpAndSettle();

      expect(fakeNotifier.lastLoggedSlotId, 'cafe');
      expect(find.text('Desfazer'), findsOneWidget);

      await tester.tap(find.text('Desfazer'));
      await tester.pumpAndSettle();

      expect(fakeNotifier.deletedMealId, 101);
    },
  );
}
