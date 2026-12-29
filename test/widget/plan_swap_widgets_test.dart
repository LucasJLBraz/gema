import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/widgets/plan_slot_sheet.dart';

import '../helpers/swap_plan.dart';

class _Recorder extends MealQueueNotifier {
  PlanDoc? plan;
  Map<String, List<String>>? selection;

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
    this.plan = plan;
    this.selection = selection;
    return 1;
  }
}

void main() {
  testWidgets('choosing another plan food records it as a swap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final full = swapPlan();
    final slot = full.slots.first;
    final recorder = _Recorder();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 12)),
          mealQueueNotifierProvider.overrideWith(() => recorder),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: PlanSlotSheet(
              plan: full,
              slot: slot,
              initialSelection: const PlanSelection(
                variantId: 'padrao',
                groups: {
                  'proteina': ['frango'],
                  'lanche': [],
                  'carbo': [],
                  'fruta': [],
                  'misto': [],
                  'gordura': [],
                },
              ),
              alreadyLoggedToday: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('~192'), findsOneWidget);

    await tester.tap(find.text('Frango').first);
    await tester.pumpAndSettle();
    expect(find.text('Ovo'), findsNothing);

    await tester.ensureVisible(find.text('Outros alimentos do plano'));
    await tester.tap(find.text('Outros alimentos do plano'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('3 unidades (150 g)'));
    await tester.pumpAndSettle();
    // Fat jumps, so it is shown.
    expect(find.textContaining('g gord.'), findsWidgets);
    expect(find.text('+27 kcal'), findsOneWidget);

    await tester.tap(find.text('3 unidades (150 g)'));
    await tester.pumpAndSettle();
    expect(find.text('~219'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.text('Ovo'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Registrar'));
    await tester.pumpAndSettle();
    expect(recorder.selection!['proteina'], ['swap:ovo:150']);
    expect(
      recorder.plan!
          .slotById('almoco')!
          .variants
          .first
          .groupById('proteina')!
          .optionById('swap:ovo:150'),
      isNotNull,
    );
  });
}
