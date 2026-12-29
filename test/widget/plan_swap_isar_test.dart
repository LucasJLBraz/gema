import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/plan/logic/food_swap.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';

import '../helpers/isar_test_helper.dart';
import '../helpers/swap_plan.dart';

void main() {
  late Directory tempDir;
  setUpAll(ensureIsarCoreInitialized);
  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_swap_isar_test_');
  });
  tearDown(() => closeTestIsar(tempDir));

  test('a swapped meal persists totals, note, components and ids', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    const selection = {
      'proteina': ['swap:ovo:300'],
    };
    final plan = swapPlan();
    final id = await container
        .read(mealQueueNotifierProvider.notifier)
        .logPlanMeal(
          plan: withSwapOptions(plan, 'almoco', 'padrao', selection),
          slotId: 'almoco',
          variantId: 'padrao',
          selection: selection,
          eatenAt: DateTime(2026, 12, 28, 12),
        );

    final meal = (await db.isar.meals.get(id))!;
    expect(meal.kcalPoint, 438);
    expect(meal.userNote, 'Ovo');
    expect(meal.planFollowed, isTrue);
    expect(decodePlanSelection(meal.planSelectionJson)['proteina'], [
      'swap:ovo:300',
    ]);
    await meal.components.load();
    expect(meal.components.single.name, 'Ovo');
    expect(meal.components.single.estimatedMassG, 300);
  });
}
