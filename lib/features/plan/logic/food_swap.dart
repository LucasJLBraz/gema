import 'dart:math' as math;

import '../models/meal_plan.dart';
import '../models/shopping_list.dart';
import 'market_catalog.dart';
import 'plan_logic.dart';
import 'shopping_list_logic.dart';

/// A swap is an option built from another plan food, recorded in the meal
/// selection as `swap:<foodId>:<grams>`.
const _swapPrefix = 'swap:';
const _minGrams = 20.0;
const _maxGrams = 500.0;
const _maxCandidates = 5;

/// A protein swap may add this much energy, and must keep at least this share
/// of the protein. Matching protein alone suggests 170 g of cheese for chicken.
const _maxProteinSwapKcal = 1.25;
const _minProteinShare = 0.5;

bool isSwapId(String id) => id.startsWith(_swapPrefix);

/// The option a swap [id] stands for, or null when it is not a valid one. Ids
/// may come from a restored backup, so nothing is trusted.
PlanOption? parseSwapOption(PlanDoc plan, String id) {
  if (!isSwapId(id)) return null;
  final cut = id.lastIndexOf(':');
  if (cut < _swapPrefix.length) return null;
  final food = plan.foods[id.substring(_swapPrefix.length, cut)];
  final grams = double.tryParse(id.substring(cut + 1));
  if (food == null || grams == null || !_validGrams(grams)) return null;
  return _swapOption(id, food, grams);
}

/// The option [id] names in [group], either the plan's own or a swap.
PlanOption? resolveOption(PlanDoc plan, PlanGroup group, String id) =>
    group.optionById(id) ?? parseSwapOption(plan, id);

/// [plan] with the swaps of [selection] added to their groups, so totals, note,
/// components and storage work as for any option. Returns [plan] itself when
/// there is no valid swap.
PlanDoc withSwapOptions(
  PlanDoc plan,
  String slotId,
  String variantId,
  Map<String, List<String>> selection,
) {
  final slot = plan.slotById(slotId);
  final variant = slot?.variantById(variantId);
  if (slot == null || variant == null) return plan;

  var changed = false;
  final groups = <PlanGroup>[];
  for (final group in variant.groups) {
    final swaps = <PlanOption>[];
    for (final id in selection[group.id] ?? const <String>[]) {
      if (group.optionById(id) != null) continue;
      final option = parseSwapOption(plan, id);
      if (option != null) swaps.add(option);
    }
    if (swaps.isEmpty) {
      groups.add(group);
      continue;
    }
    changed = true;
    groups.add(
      PlanGroup(
        id: group.id,
        label: group.label,
        min: group.min,
        max: group.max,
        defaultOptionIds: group.defaultOptionIds,
        options: [...group.options, ...swaps],
      ),
    );
  }
  if (!changed) return plan;

  final newSlot = PlanSlot(
    id: slot.id,
    label: slot.label,
    time: slot.time,
    timeMinutes: slot.timeMinutes,
    emoji: slot.emoji,
    notes: slot.notes,
    variants: [
      for (final v in slot.variants)
        v.id == variantId
            ? PlanVariant(id: v.id, label: v.label, groups: groups)
            : v,
    ],
  );
  return PlanDoc(
    format: plan.format,
    schemaVersion: plan.schemaVersion,
    planId: plan.planId,
    revision: plan.revision,
    name: plan.name,
    foods: plan.foods,
    slots: [for (final s in plan.slots) s.id == slotId ? newSlot : s],
    guidelines: plan.guidelines,
  );
}

/// Other plan foods that can stand in for [reference] in [group]: same role,
/// portion matching its main macro within the energy ceiling, closest remaining macros first.
List<PlanOption> swapCandidates(
  PlanDoc plan,
  PlanGroup group,
  PlanOption reference,
) {
  // The item with most kcal says what role the option plays.
  PlanFood? main;
  var mainKcal = -1.0;
  for (final item in reference.items) {
    final food = plan.foods[item.foodId];
    if (food == null) continue;
    final kcal = food.per100g.kcal * item.grams;
    if (kcal > mainKcal) {
      main = food;
      mainKcal = kcal;
    }
  }
  final role = main == null ? null : _role(main.foodGroup);
  if (role == null) return const [];

  final used = {
    for (final option in group.options)
      for (final item in option.items) item.foodId,
  };
  final target = computeOptionTotals(plan: plan, option: reference);
  final byProtein = role == _Role.protein;

  final found = <(double, PlanOption)>[];
  for (final food in plan.foods.values) {
    if (used.contains(food.id) || _role(food.foodGroup) != role) continue;
    if (role != _Role.fruit && detectMarketFamily(food) != null) continue;
    final per100 = food.per100g;
    if (per100.kcal <= 0 || (byProtein && per100.proteinG <= 0)) continue;
    final wanted = byProtein
        ? target.protein / per100.proteinG * 100
        : target.kcal / per100.kcal * 100;
    final ceiling = byProtein
        ? target.kcal * _maxProteinSwapKcal / per100.kcal * 100
        : double.infinity;
    var grams = _roundGrams(wanted, food.purchase.gramsPerUnit);
    if (grams > ceiling) {
      grams = _roundGrams(ceiling, food.purchase.gramsPerUnit, down: true);
    }
    if (!_validGrams(grams)) continue;

    final option = _swapOption(
      '$_swapPrefix${food.id}:${_gramsText(grams)}',
      food,
      grams,
    );
    final totals = computeOptionTotals(plan: plan, option: option);
    if (byProtein && totals.protein < target.protein * _minProteinShare) {
      continue;
    }
    var distance =
        math.pow(totals.carb - target.carb, 2) +
        math.pow(totals.fat - target.fat, 2);
    distance += math.pow(totals.protein - target.protein, 2);
    found.add((distance.toDouble(), option));
  }

  found.sort((a, b) {
    final byDistance = a.$1.compareTo(b.$1);
    return byDistance != 0 ? byDistance : a.$2.label.compareTo(b.$2.label);
  });
  return [for (final (_, option) in found.take(_maxCandidates)) option];
}

/// Beans and vegetables have no role: the plan has nothing equivalent to them.
enum _Role { protein, carb, fruit }

_Role? _role(String foodGroup) => switch (foodGroup) {
  'proteina_animal' || 'laticinio' => _Role.protein,
  'graos_cereais' || 'tuberculo' => _Role.carb,
  'fruta' => _Role.fruit,
  _ => null,
};

bool _validGrams(double grams) =>
    grams.isFinite && grams >= _minGrams && grams <= _maxGrams;

/// Whole or half units when the food is counted, else steps of 5 g.
double _roundGrams(double grams, double? gramsPerUnit, {bool down = false}) {
  final step = gramsPerUnit == null || gramsPerUnit <= 0
      ? 5.0
      : gramsPerUnit / 2;
  final steps = down ? (grams / step).floor() : (grams / step).round();
  return math.max(1, steps) * step;
}

String _gramsText(double grams) => grams == grams.roundToDouble()
    ? '${grams.round()}'
    : grams.toStringAsFixed(1);

PlanOption _swapOption(String id, PlanFood food, double grams) {
  var measure = '${grams.round()} g';
  final unit = food.purchase.unit;
  final gramsPerUnit = food.purchase.gramsPerUnit;
  if (unit != null && gramsPerUnit != null && gramsPerUnit > 0) {
    final quantity = formatShoppingItemQuantity(
      ShoppingItem()
        ..unit = unit
        ..quantity = (grams / gramsPerUnit * 2).round() / 2,
    );
    measure = '$quantity ($measure)';
  }
  return PlanOption(
    id: id,
    label: food.name,
    measure: measure,
    items: [PlanOptionItem(foodId: food.id, grams: grams)],
  );
}
