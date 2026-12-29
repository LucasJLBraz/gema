import 'package:flutter_test/flutter_test.dart';

import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/plan/logic/food_swap.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';

import '../helpers/swap_plan.dart';

void main() {
  final plan = swapPlan();
  PlanGroup group(String id, [String slot = 'almoco']) =>
      plan.slotById(slot)!.variants.first.groupById(id)!;
  List<PlanOption> candidates(String groupId, [String? optionId]) {
    final g = group(groupId);
    return swapCandidates(
      plan,
      g,
      optionId == null ? g.options.first : g.optionById(optionId)!,
    );
  }

  List<String> foods(List<PlanOption> options) => [
    for (final o in options) o.items.single.foodId,
  ];

  test('protein swap keeps a human portion instead of matching protein', () {
    final list = candidates('proteina');
    // Matching the protein takes 6 eggs or 160 g of cheese, with over twice the
    // energy: both are capped. Beans have no equivalent, and the generic beef
    // is not a concrete food.
    expect(foods(list), ['ovo', 'queijo']);
    expect(list.last.measure, '80 g');
    final egg = list.first;
    expect(egg.id, 'swap:ovo:150');
    expect(egg.label, 'Ovo');
    expect(egg.measure, '3 unidades (150 g)');
    final eggs = computeOptionTotals(plan: plan, option: egg);
    final chicken = computeOptionTotals(
      plan: plan,
      option: group('proteina').options.first,
    );
    expect(eggs.fat - chicken.fat, greaterThan(8));
  });

  test('half unit and 5 g rounding', () {
    final list = candidates('lanche');
    expect(
      list.firstWhere((o) => o.id.startsWith('swap:ovo')).id,
      'swap:ovo:150',
    );
    final carb = candidates('carbo');
    // 150 g rice = 192 kcal: bread 64 g -> 1,5 unit; potato 369 g -> 370 g.
    expect(foods(carb), containsAll(['pao', 'batata']));
    expect(
      carb.firstWhere((o) => o.id.startsWith('swap:pao')).measure,
      '1,5 unidades (75 g)',
    );
    expect(carb.firstWhere((o) => o.id == 'swap:batata:370').measure, '370 g');
  });

  test('fruit role keeps the generic food and excludes foods of the group', () {
    final list = candidates('fruta');
    expect(foods(list), containsAll(['maca', 'fruta_generica']));
    expect(foods(list), isNot(contains('banana')));
  });

  test(
    'multi item option: role from the biggest item, totals of the option',
    () {
      // Chicken 100 g (160 kcal) + rice 50 g (64 kcal): protein role, 33 g.
      final list = candidates('misto');
      expect(foods(list), contains('ovo'));
      expect(foods(list), isNot(contains('arroz')));
      expect(
        list.firstWhere((o) => o.id.startsWith('swap:ovo')).id,
        'swap:ovo:175',
      );
    },
  );

  test('at most five, closest macros first', () {
    final list = swapCandidates(
      swapPlan(extraProteins: 8),
      group('proteina'),
      group('proteina').options.first,
    );
    expect(list, hasLength(5));
    expect(foods(list).first, 'extra0');
  });

  test('a leaner food still matches the protein in full', () {
    final list = swapCandidates(
      swapPlan(extraProteins: 1),
      group('proteina'),
      group('proteina').options.first,
    );
    expect(list.first.id, 'swap:extra0:120');
  });

  test('no candidates for a role outside the list', () {
    expect(candidates('gordura'), isEmpty);
  });

  test('invalid swap ids are ignored and never throw', () {
    for (final id in [
      'swap:',
      'swap::',
      'swap:ovo',
      'swap:ovo:',
      'swap:nada:100',
      'swap:ovo:NaN',
      'swap:ovo:Infinity',
      'swap:ovo:-20',
      'swap:ovo:19',
      'swap:ovo:501',
      'swap:ovo:abc',
      'ovo',
    ]) {
      expect(parseSwapOption(plan, id), isNull, reason: id);
      final augmented = withSwapOptions(plan, 'almoco', 'padrao', {
        'proteina': [id],
      });
      expect(identical(augmented, plan), isTrue, reason: id);
    }
    expect(identical(withSwapOptions(plan, 'x', 'y', const {}), plan), isTrue);
  });

  test('augmented plan feeds totals, note and components', () {
    const selection = {
      'proteina': ['swap:ovo:300'],
    };
    final augmented = withSwapOptions(plan, 'almoco', 'padrao', selection);
    final variant = augmented.slotById('almoco')!.variants.first;
    expect(
      computeSelectionTotals(
        plan: augmented,
        variant: variant,
        selection: selection,
      ).kcal,
      438,
    );
    expect(
      buildPlanMealNote(
        variant: variant,
        selection: selection,
        slotLabel: 'Almoço',
      ),
      'Ovo',
    );
    final drafts = buildPlanComponentDrafts(
      plan: augmented,
      variant: variant,
      selection: selection,
    );
    expect(drafts.single.name, 'Ovo');
    expect(drafts.single.estimatedMassG, 300);
  });

  Meal logged(DateTime at) => Meal()
    ..id = 1
    ..capturedAt = at
    ..status = MealStatus.done
    ..source = MealSource.plan
    ..planRef = plan.ref
    ..planSlotId = 'almoco'
    ..planVariantId = 'padrao'
    ..planSelectionJson = '{"proteina":["swap:ovo:300"]}'
    ..planFollowed = true;

  test('the day shows the swap; the next day goes back to the default', () {
    final meal = logged(DateTime(2026, 12, 28, 12));
    final today = resolveDaySlots(
      plan: plan,
      now: DateTime(2026, 12, 28, 13),
      todayMeals: [meal],
      historicalMeals: [meal],
    ).first;
    expect(today.initialSelection.groups['proteina'], ['swap:ovo:300']);
    expect(
      selectedOptionsForVariant(
        variant: today.slot.variants.first,
        selection: today.initialSelection.groups,
      ).map((o) => o.label),
      contains('Ovo'),
    );

    final tomorrow = resolveDaySlots(
      plan: plan,
      now: DateTime(2026, 12, 29, 9),
      todayMeals: const [],
      historicalMeals: [meal],
    ).first;
    expect(tomorrow.initialSelection.groups['proteina'], ['frango']);
  });
}
