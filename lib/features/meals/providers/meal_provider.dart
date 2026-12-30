import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/database.dart';
import '../../../core/time/current_day_provider.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';
import '../../reminders/providers/reminder_provider.dart';
import '../logic/meal_time.dart';
import '../logic/plan_meal_store.dart';
import '../models/meal.dart';

part 'meal_provider.g.dart';

// Failed meals are included on purpose: hiding them made a photo vanish with no
// way to retry. Their kcal is 0, so day totals are unaffected.
@riverpod
Stream<List<Meal>> todayMeals(TodayMealsRef ref) {
  final today = ref.watch(currentDayProvider);
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  return isar.meals
      .filter()
      .capturedAtBetween(today, tomorrow, includeUpper: false)
      .sortByCapturedAt()
      .thenByCreatedAt()
      .watch(fireImmediately: true);
}

@riverpod
Stream<List<Meal>> mealsForDay(MealsForDayRef ref, DateTime day) {
  final start = DateTime(day.year, day.month, day.day);
  final end = DateTime(day.year, day.month, day.day + 1);
  return isar.meals
      .filter()
      .capturedAtBetween(start, end, includeUpper: false)
      .sortByCapturedAt()
      .thenByCreatedAt()
      .watch(fireImmediately: true);
}

@riverpod
Stream<Meal?> mealById(MealByIdRef ref, int id) {
  return isar.meals.watchObject(id, fireImmediately: true);
}

@riverpod
class MealQueueNotifier extends _$MealQueueNotifier {
  @override
  Future<List<Meal>> build() async {
    return isar.meals.filter().statusEqualTo(MealStatus.queued).findAll();
  }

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
    final now = DateTime.now();
    final status = switch (source) {
      MealSource.quickAdd || MealSource.manual => MealStatus.provisional,
      MealSource.barcode || MealSource.plan => MealStatus.done,
      MealSource.aiPhoto => MealStatus.queued,
    };

    final normalizedPhotos = photoPaths.where((p) => p.isNotEmpty).toList();
    if (normalizedPhotos.isEmpty && photoPath != null && photoPath.isNotEmpty) {
      normalizedPhotos.add(photoPath);
    }

    final meal = Meal()
      ..capturedAt = capturedAt ?? now
      ..photoPath = normalizedPhotos.isNotEmpty ? normalizedPhotos.first : null
      ..photoPaths = normalizedPhotos
      ..userNote = userNote
      ..source = source
      ..status = status
      ..kcalPoint = kcalPoint
      ..kcalMin = (kcalPoint * 0.8).round()
      ..kcalMax = (kcalPoint * 1.4).round()
      ..proteinPoint = proteinPoint
      ..proteinMin = (proteinPoint * 0.8).round()
      ..proteinMax = (proteinPoint * 1.4).round()
      ..carbPoint = carbPoint
      ..carbMin = (carbPoint * 0.8).round()
      ..carbMax = (carbPoint * 1.4).round()
      ..fatPoint = fatPoint
      ..fatMin = (fatPoint * 0.8).round()
      ..fatMax = (fatPoint * 1.4).round()
      ..planRef = planRef
      ..planSlotId = planSlotId
      ..planFollowed = planFollowed
      ..createdAt = now
      ..updatedAt = now;

    await isar.writeTxn(() async {
      await isar.meals.put(meal);
    });
    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
    return meal.id;
  }

  Future<int> logPlanMeal({
    required PlanDoc plan,
    required String slotId,
    required String variantId,
    required Map<String, List<String>> selection,
    required DateTime eatenAt,
    PlanDetail? detail,
  }) async {
    final meal = Meal()..createdAt = DateTime.now();
    final components = fillPlanMeal(
      meal,
      plan: plan,
      slotId: slotId,
      variantId: variantId,
      selection: selection,
      eatenAt: eatenAt,
      detail: detail ?? PlanDetail.empty,
    );
    await isar.writeTxn(() => storePlanMeal(isar, meal, components));
    await _afterPlanMeal();
    return meal.id;
  }

  /// Rewrites meal [mealId] with a new plan selection: confirms an AI suggestion
  /// (see [isPlanSuggestion]) or corrects a plan meal already recorded. The
  /// photo is kept and the old components are replaced. Does nothing if the
  /// meal is neither anymore.
  ///
  /// Without [detail] the meal is confirmed as is: stored portions, extras and
  /// the pending second analysis stay. With it, the user described the meal by
  /// hand, so that analysis is dropped.
  Future<void> savePlanMeal(
    int mealId, {
    required PlanDoc plan,
    required String slotId,
    required String variantId,
    required Map<String, List<String>> selection,
    required DateTime eatenAt,
    PlanDetail? detail,
  }) async {
    final saved = await isar.writeTxn(() async {
      final meal = await isar.meals.get(mealId);
      final isRecord =
          meal?.status == MealStatus.done && meal?.planFollowed == true;
      if (meal == null || !(isPlanSuggestion(meal) || isRecord)) return false;
      final components = fillPlanMeal(
        meal,
        plan: plan,
        slotId: slotId,
        variantId: variantId,
        selection: selection,
        eatenAt: eatenAt,
        detail: detail ?? PlanDetail.decode(meal.planDetailJson),
      );
      if (detail != null) meal.planRefining = null;
      await storePlanMeal(isar, meal, components);
      return true;
    });
    if (saved) await _afterPlanMeal();
  }

  /// Corrects portions or extras of an unconfirmed suggestion, recomputing its
  /// totals. Does nothing once it is no longer one.
  Future<void> updatePlanDetail(
    int mealId,
    PlanDoc plan,
    PlanDetail Function(PlanDetail) change,
  ) => isar.writeTxn(() async {
    final meal = await isar.meals.get(mealId);
    if (meal == null || !isPlanSuggestion(meal) || meal.planRef != plan.ref) {
      return;
    }
    final variant = plan
        .slotById(meal.planSlotId ?? '')
        ?.variantById(meal.planVariantId ?? '');
    if (variant == null) return;
    applyPlanDetail(
      meal,
      plan: plan,
      variant: variant,
      selection: decodePlanSelection(meal.planSelectionJson),
      detail: change(PlanDetail.decode(meal.planDetailJson)),
    );
    await isar.meals.put(meal);
  });

  Future<void> _afterPlanMeal() async {
    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// The user said the suggestion is wrong: clears it and queues the meal for
  /// the generative estimate. `planFollowed = false` keeps the plan check from
  /// running again.
  Future<void> rejectPlanSuggestion(int mealId) async {
    final rejected = await _requeueIf(mealId, isPlanSuggestion, (meal) {
      setExactTotals(meal, PlanTotals.zero);
      meal
        ..aiEmoji = null
        ..planRef = null
        ..planSlotId = null
        ..planVariantId = null
        ..planSelectionJson = null
        ..planDetailJson = null
        ..planRefining = null
        ..planFollowed = false;
    });
    // The slot is open again.
    if (rejected) {
      await ref.read(notificationServiceProvider).syncAllRemindersSafe();
    }
  }

  /// The user said which plan slot this meal was: clears what was estimated and
  /// queues it to be judged against that slot only. It comes back as a
  /// suggestion to confirm. Returns false when there is nothing to judge, see
  /// [canJudgeAsPlanSlot].
  Future<bool> judgeAsPlanSlot(
    int mealId, {
    required String planRef,
    required String slotId,
  }) async {
    final queued = await _requeueIf(mealId, canJudgeAsPlanSlot, (meal) async {
      if (meal.source == MealSource.plan) {
        // The note names the wrong slot's foods and would bias the analysis.
        meal.userNote = PlanDetail.decode(meal.planDetailJson).note ?? '';
      }
      setExactTotals(meal, PlanTotals.zero);
      meal
        ..source = MealSource.aiPhoto
        ..aiEmoji = null
        ..aiRawJson = null
        ..aiConfidence = null
        ..userEditedKcal = false
        ..planRef = planRef
        ..planSlotId = slotId
        ..planVariantId = null
        ..planSelectionJson = null
        ..planDetailJson = null
        ..planRefining = null
        ..planFollowed = null;
      await meal.components.load();
      await isar.mealComponents.deleteAll([
        for (final c in meal.components) c.id,
      ]);
      await meal.components.reset();
    });
    if (queued) {
      await ref.read(notificationServiceProvider).syncAllRemindersSafe();
    }
    return queued;
  }

  /// Sends a failed meal back to the queue.
  Future<void> retryMeal(int mealId) async {
    await _requeueIf(mealId, (meal) => meal.status == MealStatus.error);
  }

  /// Reads, checks and requeues in one transaction, so a concurrent change
  /// cannot be overwritten.
  Future<bool> _requeueIf(
    int mealId,
    bool Function(Meal) allowed, [
    FutureOr<void> Function(Meal)? change,
  ]) async {
    final requeued = await isar.writeTxn(() async {
      final meal = await isar.meals.get(mealId);
      if (meal == null || !allowed(meal)) return false;
      await change?.call(meal);
      meal
        ..status = MealStatus.queued
        ..retryCount = 0
        ..updatedAt = DateTime.now();
      await isar.meals.put(meal);
      return true;
    });
    if (requeued) ref.invalidateSelf();
    return requeued;
  }

  /// Sets when meal [mealId] was eaten; a new day moves it between day lists.
  /// Returns false, changing nothing, for a future time or a missing meal.
  /// The meal is re-read inside the transaction: the queue may be finishing
  /// its estimate, and a copy loaded earlier would undo that.
  Future<bool> updateCapturedAt(int mealId, DateTime eatenAt) async {
    if (!isValidMealTime(eatenAt, ref.read(clockProvider)())) return false;
    final updated = await isar.writeTxn(() async {
      final meal = await isar.meals.get(mealId);
      if (meal == null) return false;
      meal
        ..capturedAt = eatenAt
        ..updatedAt = DateTime.now();
      await isar.meals.put(meal);
      return true;
    });
    if (updated) {
      ref.invalidateSelf();
      await ref.read(notificationServiceProvider).syncAllRemindersSafe();
    }
    return updated;
  }

  Future<void> updateKcalPoint(int mealId, int newKcal) async {
    final meal = await isar.meals.get(mealId);
    if (meal == null) return;

    final ratio = meal.kcalPoint > 0 ? newKcal / meal.kcalPoint : 1.0;
    final newProtein = (meal.proteinPoint * ratio).round();
    final newCarb = (meal.carbPoint * ratio).round();
    final newFat = (meal.fatPoint * ratio).round();
    final isPlan = meal.source == MealSource.plan;

    await isar.writeTxn(() async {
      meal
        ..kcalPoint = newKcal
        ..kcalMin = isPlan ? newKcal : (newKcal * 0.82).round()
        ..kcalMax = isPlan ? newKcal : (newKcal * 1.38).round()
        ..proteinPoint = newProtein
        ..carbPoint = newCarb
        ..fatPoint = newFat
        ..userEditedKcal = true
        ..updatedAt = DateTime.now();
      if (isPlan) {
        meal
          ..proteinMin = newProtein
          ..proteinMax = newProtein
          ..carbMin = newCarb
          ..carbMax = newCarb
          ..fatMin = newFat
          ..fatMax = newFat;
      }
      await isar.meals.put(meal);
      await meal.components.load();
      if (meal.components.isNotEmpty) {
        for (final comp in meal.components) {
          comp.kcalPoint = (comp.kcalPoint * ratio).round();
          if (comp.proteinPoint != null) {
            comp.proteinPoint = (comp.proteinPoint! * ratio).round();
          }
          if (comp.carbPoint != null) {
            comp.carbPoint = (comp.carbPoint! * ratio).round();
          }
          if (comp.fatPoint != null) {
            comp.fatPoint = (comp.fatPoint! * ratio).round();
          }
        }
        await isar.mealComponents.putAll(meal.components.toList());
      }
    });
    ref.invalidateSelf();
  }

  Future<void> deleteMeal(int mealId) async {
    final meal = await isar.meals.get(mealId);
    final photosToDelete = meal?.allPhotoPaths ?? const <String>[];
    await isar.writeTxn(() async {
      if (meal != null) {
        await meal.components.load();
        final componentIds = meal.components
            .map((component) => component.id)
            .toList();
        if (componentIds.isNotEmpty) {
          await isar.mealComponents.deleteAll(componentIds);
        }
      }
      await isar.meals.delete(mealId);
    });
    for (final path in photosToDelete) {
      try {
        final photoFile = File(path);
        if (await photoFile.exists()) {
          await photoFile.delete();
        }
      } catch (e) {
        debugPrint('Failed to delete photo file: $e');
      }
    }
    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<int> duplicateMeal(int originalMealId) async {
    final original = await isar.meals.get(originalMealId);
    if (original == null) {
      throw ArgumentError('Meal $originalMealId not found');
    }
    await original.components.load();

    final now = DateTime.now();
    final duplicate = Meal()
      ..capturedAt = now
      ..userNote = original.userNote
      ..source = MealSource.quickAdd
      ..status = MealStatus.done
      ..kcalMin = original.kcalMin
      ..kcalMax = original.kcalMax
      ..kcalPoint = original.kcalPoint
      ..carbMin = original.carbMin
      ..carbMax = original.carbMax
      ..carbPoint = original.carbPoint
      ..proteinMin = original.proteinMin
      ..proteinMax = original.proteinMax
      ..proteinPoint = original.proteinPoint
      ..fatMin = original.fatMin
      ..fatMax = original.fatMax
      ..fatPoint = original.fatPoint
      ..aiConfidence = original.aiConfidence
      ..aiEmoji = original.aiEmoji
      ..retryCount = 0
      ..userEditedKcal = false
      ..createdAt = now
      ..updatedAt = now;

    final newComponents = original.components
        .map(
          (c) => MealComponent()
            ..name = c.name
            ..normalizedTag = c.normalizedTag
            ..kcalPoint = c.kcalPoint
            ..proteinPoint = c.proteinPoint
            ..carbPoint = c.carbPoint
            ..fatPoint = c.fatPoint
            ..grupoAlimentar = c.grupoAlimentar
            ..metodoPreparo = c.metodoPreparo
            ..estimatedMassG = c.estimatedMassG,
        )
        .toList();

    await isar.writeTxn(() async {
      await isar.meals.put(duplicate);
      if (newComponents.isNotEmpty) {
        await isar.mealComponents.putAll(newComponents);
        await duplicate.components.load();
        duplicate.components.addAll(newComponents);
        await duplicate.components.save();
      }
    });
    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
    return duplicate.id;
  }
}
