import 'dart:convert';

import '../../../core/utils/text_normalization.dart';
import '../../meals/models/meal.dart';
import '../models/meal_plan.dart';
import 'food_swap.dart';
import 'plan_portions.dart';

export 'plan_portions.dart';

class PlanSelection {
  const PlanSelection({required this.variantId, required this.groups});

  final String variantId;
  final Map<String, List<String>> groups;

  bool get hasAnySelection => groups.values.any((list) => list.isNotEmpty);
}

enum PlanSlotStatus { logged, now, upcoming, unlogged }

class ResolvedSlotState {
  const ResolvedSlotState({
    required this.slot,
    required this.status,
    required this.loggedMeals,
    required this.initialSelection,
    required this.totals,
  });

  final PlanSlot slot;
  final PlanSlotStatus status;
  final List<Meal> loggedMeals;
  final PlanSelection initialSelection;
  final PlanTotals totals;

  bool get isLogged => loggedMeals.isNotEmpty;
}

class PlanComponentDraft {
  const PlanComponentDraft({
    required this.name,
    required this.normalizedTag,
    required this.kcalPoint,
    this.proteinPoint,
    this.carbPoint,
    this.fatPoint,
    required this.grupoAlimentar,
    required this.metodoPreparo,
    required this.estimatedMassG,
  });

  final String name;
  final String normalizedTag;
  final int kcalPoint;
  final int? proteinPoint;
  final int? carbPoint;
  final int? fatPoint;
  final String grupoAlimentar;
  final String metodoPreparo;
  final int? estimatedMassG;
}

/// Sums kcal and macros in double (`grams * per_100g / 100`) across all
/// selected option items and rounds only at the end.
PlanTotals computeSelectionTotals({
  required PlanDoc plan,
  required PlanVariant variant,
  required Map<String, List<String>> selection,
}) {
  var kcal = 0.0;
  var protein = 0.0;
  var carb = 0.0;
  var fat = 0.0;

  for (final group in variant.groups) {
    final optionIds = selection[group.id] ?? const <String>[];
    for (final optionId in optionIds) {
      final option = group.optionById(optionId);
      if (option == null) continue;
      for (final item in option.items) {
        final food = plan.foods[item.foodId];
        if (food == null) continue;
        final factor = item.grams / 100.0;
        kcal += food.per100g.kcal * factor;
        protein += food.per100g.proteinG * factor;
        carb += food.per100g.carbG * factor;
        fat += food.per100g.fatG * factor;
      }
    }
  }

  return PlanTotals(
    kcal: kcal.round(),
    protein: protein.round(),
    carb: carb.round(),
    fat: fat.round(),
  );
}

PlanTotals computeOptionTotals({
  required PlanDoc plan,
  required PlanOption option,
}) {
  var kcal = 0.0;
  var protein = 0.0;
  var carb = 0.0;
  var fat = 0.0;

  for (final item in option.items) {
    final food = plan.foods[item.foodId];
    if (food == null) continue;
    final factor = item.grams / 100.0;
    kcal += food.per100g.kcal * factor;
    protein += food.per100g.proteinG * factor;
    carb += food.per100g.carbG * factor;
    fat += food.per100g.fatG * factor;
  }

  return PlanTotals(
    kcal: kcal.round(),
    protein: protein.round(),
    carb: carb.round(),
    fat: fat.round(),
  );
}

/// Formats minutes since midnight as `HH:mm`.
String formatClockMinutes(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// Returns [plan] with the meal times in [slotMinutes] (slot id -> minutes
/// since midnight) in place of the planned ones, slots reordered by time (ties
/// keep plan order). The stored JSON is never touched. Unknown ids and values
/// outside the day are ignored; returns [plan] itself when nothing changes.
PlanDoc applySlotTimes(PlanDoc plan, Map<String, int> slotMinutes) {
  var changed = false;
  final slots = <PlanSlot>[];
  for (final slot in plan.slots) {
    final minutes = slotMinutes[slot.id];
    if (minutes == null ||
        minutes < 0 ||
        minutes >= 24 * 60 ||
        minutes == slot.timeMinutes) {
      slots.add(slot);
      continue;
    }
    changed = true;
    slots.add(
      PlanSlot(
        id: slot.id,
        label: slot.label,
        time: formatClockMinutes(minutes),
        timeMinutes: minutes,
        emoji: slot.emoji,
        variants: slot.variants,
        notes: slot.notes,
      ),
    );
  }
  if (!changed) return plan;

  // Dart's List.sort is not stable, so the plan position breaks ties.
  final order = [for (var i = 0; i < slots.length; i++) i]
    ..sort((a, b) {
      final byTime = slots[a].timeMinutes.compareTo(slots[b].timeMinutes);
      return byTime != 0 ? byTime : a.compareTo(b);
    });
  return PlanDoc(
    format: plan.format,
    schemaVersion: plan.schemaVersion,
    planId: plan.planId,
    revision: plan.revision,
    name: plan.name,
    foods: plan.foods,
    slots: List.unmodifiable([for (final i in order) slots[i]]),
    guidelines: plan.guidelines,
  );
}

/// Computes the slot's status at local wall-clock time [now].
///
/// Window for slot `i`: `[slot_i - 30 min, slot_{i+1} - 30 min)`,
/// and for the last slot: `[slot_last - 30 min, next midnight)`.
PlanSlotStatus computeSlotStatus({
  required List<PlanSlot> slots,
  required int slotIndex,
  required DateTime now,
  required bool isLogged,
}) {
  if (isLogged) return PlanSlotStatus.logged;

  final slot = slots[slotIndex];
  final slotTime = DateTime(
    now.year,
    now.month,
    now.day,
    slot.hour,
    slot.minute,
  );
  final windowStart = slotTime.subtract(const Duration(minutes: 30));

  final DateTime windowEnd;
  if (slotIndex + 1 < slots.length) {
    final nextSlot = slots[slotIndex + 1];
    final nextSlotTime = DateTime(
      now.year,
      now.month,
      now.day,
      nextSlot.hour,
      nextSlot.minute,
    );
    windowEnd = nextSlotTime.subtract(const Duration(minutes: 30));
  } else {
    windowEnd = DateTime(now.year, now.month, now.day + 1);
  }

  if (now.isBefore(windowStart)) return PlanSlotStatus.upcoming;
  if (now.isBefore(windowEnd)) return PlanSlotStatus.now;
  return PlanSlotStatus.unlogged;
}

/// Picks the highlight slot for the Home card: the "now" slot if any,
/// otherwise the first "upcoming" slot, or `null` when today's plan is done.
ResolvedSlotState? pickHomeHighlightSlot(List<ResolvedSlotState> slots) {
  for (final s in slots) {
    if (s.status == PlanSlotStatus.now) return s;
  }
  for (final s in slots) {
    if (s.status == PlanSlotStatus.upcoming) return s;
  }
  return null;
}

PlanSelection defaultSelectionForVariant(PlanVariant variant) {
  return PlanSelection(
    variantId: variant.id,
    groups: {
      for (final g in variant.groups) g.id: List<String>.of(g.defaultOptionIds),
    },
  );
}

/// Resolves the initial selection for [slot] based on the most recent
/// `planFollowed == true` meal (ordered by `capturedAt DESC, id DESC`),
/// validated group by group against the active plan.
PlanSelection resolveInitialSelection({
  required PlanSlot slot,
  required List<Meal> historicalMeals,
}) {
  final candidates =
      historicalMeals
          .where(
            (m) =>
                m.planSlotId == slot.id &&
                m.planFollowed == true &&
                m.status != MealStatus.error &&
                m.planVariantId != null &&
                m.planSelectionJson != null,
          )
          .toList()
        ..sort((a, b) {
          final cmp = b.capturedAt.compareTo(a.capturedAt);
          if (cmp != 0) return cmp;
          return b.id.compareTo(a.id);
        });

  if (candidates.isEmpty) {
    return defaultSelectionForVariant(slot.variants.first);
  }

  final latest = candidates.first;
  final variant = slot.variantById(latest.planVariantId!);
  if (variant == null) {
    return defaultSelectionForVariant(slot.variants.first);
  }

  Map<String, dynamic> rawMap;
  try {
    final decoded = jsonDecode(latest.planSelectionJson!);
    if (decoded is! Map<String, dynamic>) {
      return defaultSelectionForVariant(slot.variants.first);
    }
    rawMap = decoded;
  } catch (_) {
    return defaultSelectionForVariant(slot.variants.first);
  }

  final resolvedGroups = <String, List<String>>{};
  for (final group in variant.groups) {
    final rawSaved = rawMap[group.id];
    if (rawSaved is! List) {
      resolvedGroups[group.id] = List<String>.of(group.defaultOptionIds);
      continue;
    }

    final savedIds = rawSaved.whereType<String>().toList();
    final validIds = <String>[];
    var hadRemovedOption = false;
    for (final id in savedIds) {
      if (group.optionById(id) != null) {
        if (!validIds.contains(id) && validIds.length < group.max) {
          validIds.add(id);
        }
      } else {
        hadRemovedOption = true;
      }
    }

    // Group with min: 1 saved empty ([] via "Não comi este item") or any
    // removed option falls back to the JSON default for that group only.
    if (hadRemovedOption || (group.min >= 1 && validIds.isEmpty)) {
      resolvedGroups[group.id] = List<String>.of(group.defaultOptionIds);
    } else {
      resolvedGroups[group.id] = validIds;
    }
  }

  return PlanSelection(variantId: variant.id, groups: resolvedGroups);
}

/// For totals that really are exact: min, max and point are the same.
void setExactTotals(Meal meal, PlanTotals totals) => setPlanEstimate(
  meal,
  PlanEstimate(min: totals, point: totals, max: totals),
);

void setPlanEstimate(Meal meal, PlanEstimate estimate) {
  meal
    ..kcalPoint = estimate.point.kcal
    ..kcalMin = estimate.min.kcal
    ..kcalMax = estimate.max.kcal
    ..proteinPoint = estimate.point.protein
    ..proteinMin = estimate.min.protein
    ..proteinMax = estimate.max.protein
    ..carbPoint = estimate.point.carb
    ..carbMin = estimate.min.carb
    ..carbMax = estimate.max.carb
    ..fatPoint = estimate.point.fat
    ..fatMin = estimate.min.fat
    ..fatMax = estimate.max.fat;
}

/// Whether [meal] holds a plan match found by the AI that the user has not
/// confirmed yet: plan totals are filled in, `planFollowed` is still null.
bool isPlanSuggestion(Meal meal) =>
    meal.source == MealSource.aiPhoto &&
    meal.status == MealStatus.provisional &&
    meal.planSelectionJson != null;

/// Whether [selection] holds any food.
bool hasPlanSelection(Map<String, List<String>> selection) =>
    selection.values.any((ids) => ids.isNotEmpty);

/// Whether the AI can judge [meal] against a plan slot the user picks: it needs
/// a photo or the user's own description, and must not be in the queue already.
bool canJudgeAsPlanSlot(Meal meal) =>
    meal.status != MealStatus.queued &&
    meal.status != MealStatus.processing &&
    (meal.source == MealSource.aiPhoto || meal.source == MealSource.plan) &&
    (meal.allPhotoPaths.isNotEmpty ||
        (meal.source == MealSource.aiPhoto && meal.userNote.isNotEmpty));

/// Decodes `Meal.planSelectionJson`, returning an empty map when malformed.
Map<String, List<String>> decodePlanSelection(String? raw) {
  if (raw == null) return const {};
  try {
    return {
      for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries)
        e.key: (e.value as List).whereType<String>().toList(),
    };
  } catch (_) {
    return const {};
  }
}

List<PlanOption> selectedOptionsForVariant({
  required PlanVariant variant,
  required Map<String, List<String>> selection,
}) {
  final selected = <PlanOption>[];
  for (final group in variant.groups) {
    final ids = selection[group.id] ?? const <String>[];
    for (final id in ids) {
      final option = group.optionById(id);
      if (option != null) selected.add(option);
    }
  }
  return selected;
}

/// Builds a concise title (`userNote`) with up to 2 main option labels joined
/// by `" + "`, falling back to [slotLabel] if nothing was selected.
String buildPlanMealNote({
  required PlanVariant variant,
  required Map<String, List<String>> selection,
  required String slotLabel,
}) {
  final options = selectedOptionsForVariant(
    variant: variant,
    selection: selection,
  );
  if (options.isEmpty) return slotLabel;
  return options.take(2).map((o) => o.label).join(' + ');
}

/// Builds the list of `MealComponent` drafts (one per item in every selected
/// option, scaled by its group's portion, then one per extra) with
/// `normalizedTag` computed via [normalizeText].
List<PlanComponentDraft> buildPlanComponentDrafts({
  required PlanDoc plan,
  required PlanVariant variant,
  required Map<String, List<String>> selection,
  PlanDetail detail = PlanDetail.empty,
}) {
  final drafts = <PlanComponentDraft>[];

  for (final group in variant.groups) {
    final options = selectedInGroup(group, selection);
    final factor = portionFactor(detail.portions[group.id], options);
    for (final option in options) {
      for (final item in option.items) {
        final food = plan.foods[item.foodId];
        if (food == null) continue;
        final grams = item.grams * factor;
        final macroScale = grams / 100.0;
        drafts.add(
          PlanComponentDraft(
            name: food.name,
            normalizedTag: normalizeText(food.name),
            kcalPoint: (food.per100g.kcal * macroScale).round(),
            proteinPoint: (food.per100g.proteinG * macroScale).round(),
            carbPoint: (food.per100g.carbG * macroScale).round(),
            fatPoint: (food.per100g.fatG * macroScale).round(),
            grupoAlimentar: food.foodGroup,
            metodoPreparo: food.prep,
            estimatedMassG: grams.round(),
          ),
        );
      }
    }
  }

  for (final extra in detail.extras) {
    drafts.add(
      PlanComponentDraft(
        name: extra.name,
        normalizedTag: normalizeText(extra.name),
        kcalPoint: extra.kcalPoint,
        proteinPoint: extra.protein.round(),
        carbPoint: extra.carb.round(),
        fatPoint: extra.fat.round(),
        grupoAlimentar: extra.foodGroup,
        metodoPreparo: extra.prep,
        estimatedMassG: extra.grams?.round(),
      ),
    );
  }

  return drafts;
}

/// Computes the day's total estimated plan kcal across all slots using their
/// resolved selections, summing in double and rounding at the end.
int computeDayPlanKcal({
  required PlanDoc plan,
  required List<ResolvedSlotState> slots,
}) {
  var totalKcal = 0.0;
  for (final resolved in slots) {
    final variant =
        resolved.slot.variantById(resolved.initialSelection.variantId) ??
        resolved.slot.variants.first;
    for (final group in variant.groups) {
      final optionIds =
          resolved.initialSelection.groups[group.id] ?? const <String>[];
      for (final optionId in optionIds) {
        final option = group.optionById(optionId);
        if (option == null) continue;
        for (final item in option.items) {
          final food = plan.foods[item.foodId];
          if (food == null) continue;
          totalKcal += food.per100g.kcal * item.grams / 100.0;
        }
      }
    }
  }
  return totalKcal.round();
}

/// Resolves all slots for [plan] on the day of [now], given [todayMeals]
/// (already filtered to today and non-error) and [historicalMeals].
List<ResolvedSlotState> resolveDaySlots({
  required PlanDoc plan,
  required DateTime now,
  required List<Meal> todayMeals,
  required List<Meal> historicalMeals,
}) {
  final result = <ResolvedSlotState>[];
  for (var i = 0; i < plan.slots.length; i++) {
    final slot = plan.slots[i];
    final slotLoggedToday = todayMeals
        .where(
          (m) =>
              m.planSlotId == slot.id &&
              m.status != MealStatus.error &&
              !isPlanSuggestion(m),
        )
        .toList();
    final status = computeSlotStatus(
      slots: plan.slots,
      slotIndex: i,
      now: now,
      isLogged: slotLoggedToday.isNotEmpty,
    );
    var selection = resolveInitialSelection(
      slot: slot,
      historicalMeals: historicalMeals,
    );
    var shownPlan = plan;
    // A swap only lasts for its day: show what today's record holds.
    final swapped = _recordedSwap(plan, slot, slotLoggedToday);
    if (swapped != null) {
      selection = swapped;
      shownPlan = withSwapOptions(
        plan,
        slot.id,
        swapped.variantId,
        swapped.groups,
      );
    }
    final shownSlot = shownPlan.slotById(slot.id)!;
    final variant =
        shownSlot.variantById(selection.variantId) ?? shownSlot.variants.first;
    final totals = computeSelectionTotals(
      plan: shownPlan,
      variant: variant,
      selection: selection.groups,
    );
    result.add(
      ResolvedSlotState(
        slot: shownSlot,
        status: status,
        loggedMeals: List.unmodifiable(slotLoggedToday),
        initialSelection: selection,
        totals: totals,
      ),
    );
  }
  return List.unmodifiable(result);
}

/// The selection of the latest plan record among [meals] when it has a swap.
PlanSelection? _recordedSwap(PlanDoc plan, PlanSlot slot, List<Meal> meals) {
  final records = [
    for (final m in meals)
      if (m.planFollowed == true &&
          m.planRef == plan.ref &&
          slot.variantById(m.planVariantId ?? '') != null)
        m,
  ];
  if (records.isEmpty) return null;
  final latest = records.reduce((a, b) {
    final cmp = a.capturedAt.compareTo(b.capturedAt);
    return cmp > 0 || (cmp == 0 && a.id > b.id) ? a : b;
  });
  final groups = decodePlanSelection(latest.planSelectionJson);
  if (!groups.values.any((ids) => ids.any(isSwapId))) return null;
  return PlanSelection(variantId: latest.planVariantId!, groups: groups);
}
