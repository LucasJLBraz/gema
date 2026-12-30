import 'dart:convert';

import 'package:isar/isar.dart';

import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';
import '../models/meal.dart';

/// Writing plan meals, shared by the provider (user actions) and the queue
/// (second analysis).

/// Stores [detail] on [meal] with the point and range it implies.
void applyPlanDetail(
  Meal meal, {
  required PlanDoc plan,
  required PlanVariant variant,
  required Map<String, List<String>> selection,
  required PlanDetail detail,
}) {
  setPlanEstimate(
    meal,
    computePlanMeal(
      plan: plan,
      variant: variant,
      selection: selection,
      detail: detail,
    ),
  );
  meal
    ..planDetailJson = detail.encode()
    ..updatedAt = DateTime.now();
}

/// Fills [meal] as a plan record and returns its components, not yet stored.
List<MealComponent> fillPlanMeal(
  Meal meal, {
  required PlanDoc plan,
  required String slotId,
  required String variantId,
  required Map<String, List<String>> selection,
  required DateTime eatenAt,
  required PlanDetail detail,
}) {
  final slot = plan.slotById(slotId);
  if (slot == null) {
    throw ArgumentError('Plan slot "$slotId" not found in ${plan.ref}');
  }
  final variant = slot.variantById(variantId);
  if (variant == null) {
    throw ArgumentError('Plan variant "$variantId" not found in $slotId');
  }

  final normalizedSelection = <String, List<String>>{
    for (final g in variant.groups)
      g.id: List<String>.of(selection[g.id] ?? const <String>[]),
  };

  applyPlanDetail(
    meal,
    plan: plan,
    variant: variant,
    selection: normalizedSelection,
    detail: detail,
  );
  meal
    ..capturedAt = eatenAt
    ..userNote = buildPlanMealNote(
      variant: variant,
      selection: normalizedSelection,
      slotLabel: slot.label,
    )
    ..source = MealSource.plan
    ..status = MealStatus.done
    ..aiRawJson = null
    ..aiEmoji = slot.emoji
    ..planRef = plan.ref
    ..planSlotId = slot.id
    ..planVariantId = variant.id
    ..planSelectionJson = jsonEncode(normalizedSelection)
    ..planFollowed = true
    ..retryCount = 0
    ..userEditedKcal = false;

  return buildPlanComponentDrafts(
        plan: plan,
        variant: variant,
        selection: normalizedSelection,
        detail: detail,
      )
      .map(
        (d) => MealComponent()
          ..name = d.name
          ..normalizedTag = d.normalizedTag
          ..kcalPoint = d.kcalPoint
          ..proteinPoint = d.proteinPoint
          ..carbPoint = d.carbPoint
          ..fatPoint = d.fatPoint
          ..grupoAlimentar = d.grupoAlimentar
          ..metodoPreparo = d.metodoPreparo
          ..estimatedMassG = d.estimatedMassG,
      )
      .toList();
}

/// Replaces the meal's components. Must run inside a `writeTxn`.
Future<void> storePlanMeal(
  Isar db,
  Meal meal,
  List<MealComponent> components,
) async {
  await db.meals.put(meal);
  await meal.components.load();
  await db.mealComponents.deleteAll([for (final c in meal.components) c.id]);
  await meal.components.reset();
  if (components.isEmpty) return;
  await db.mealComponents.putAll(components);
  meal.components.addAll(components);
  await meal.components.save();
}
