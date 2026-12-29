import 'dart:async';

import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/database.dart';
import '../../../core/time/current_day_provider.dart';
import '../../meals/models/meal.dart';
import '../../meals/providers/meal_provider.dart';
import '../../reminders/providers/reminder_provider.dart';
import '../logic/plan_logic.dart';
import '../logic/plan_parser.dart';
import '../models/meal_plan.dart';

part 'plan_provider.g.dart';

enum PlanImportOutcome { importedNew, reactivatedSame }

class PlanImportResult {
  const PlanImportResult({
    required this.plan,
    required this.doc,
    required this.outcome,
  });

  final MealPlan plan;
  final PlanDoc doc;
  final PlanImportOutcome outcome;
}

class PlanImportException implements Exception {
  const PlanImportException(this.message, {this.validationErrors = const []});

  final String message;
  final List<PlanValidationError> validationErrors;

  @override
  String toString() => message;
}

@riverpod
Stream<MealPlan?> activePlanRecord(ActivePlanRecordRef ref) {
  return isar.mealPlans
      .filter()
      .isActiveEqualTo(true)
      .watch(fireImmediately: true)
      .map((plans) => plans.isEmpty ? null : plans.first);
}

/// The active plan as imported, with the times written in it.
@riverpod
PlanDoc? activePlanBaseDoc(ActivePlanBaseDocRef ref) {
  final record = ref.watch(activePlanRecordProvider).valueOrNull;
  if (record == null) return null;
  final parsed = parsePlanJson(record.sourceJson);
  return parsed.doc;
}

/// The active plan with the user's own meal times applied (slots ordered by
/// time). Screens, "Agora/Próxima", recognition and reminders all read this.
@riverpod
PlanDoc? activePlanDoc(ActivePlanDocRef ref) {
  final base = ref.watch(activePlanBaseDocProvider);
  if (base == null) return null;
  final times = ref.watch(
    planReminderConfigProvider.select((c) => c.valueOrNull?.slotTimes),
  );
  return applySlotTimes(base, times ?? const {});
}

@riverpod
Stream<List<MealPlan>> planHistory(PlanHistoryRef ref) {
  return isar.mealPlans
      .where()
      .watch(fireImmediately: true)
      .map(
        (plans) =>
            [...plans]..sort((a, b) => b.importedAt.compareTo(a.importedAt)),
      );
}

@riverpod
Stream<List<Meal>> planHistoricalMeals(PlanHistoricalMealsRef ref) {
  return isar.meals
      .filter()
      .planSlotIdIsNotNull()
      .planFollowedEqualTo(true)
      .not()
      .statusEqualTo(MealStatus.error)
      .sortByCapturedAtDesc()
      .watch(fireImmediately: true);
}

@riverpod
List<ResolvedSlotState> todayPlanSlots(TodayPlanSlotsRef ref) {
  final plan = ref.watch(activePlanDocProvider);
  if (plan == null) return const [];

  // Re-evaluate whenever the calendar day rolls over.
  ref.watch(currentDayProvider);
  // Keeps "Agora"/"Próxima" right while the app stays open. The timer also fires
  // on resume when it expired in the background.
  final tick = Timer(const Duration(minutes: 1), ref.invalidateSelf);
  ref.onDispose(tick.cancel);
  final now = ref.watch(clockProvider)();
  final todayMeals = ref.watch(todayMealsProvider).valueOrNull ?? const [];
  final historicalMeals =
      ref.watch(planHistoricalMealsProvider).valueOrNull ?? const [];

  return resolveDaySlots(
    plan: plan,
    now: now,
    todayMeals: todayMeals,
    historicalMeals: historicalMeals,
  );
}

@riverpod
ResolvedSlotState? homeHighlightSlot(HomeHighlightSlotRef ref) {
  final slots = ref.watch(todayPlanSlotsProvider);
  if (slots.isEmpty) return null;
  return pickHomeHighlightSlot(slots);
}

@riverpod
class PlanNotifier extends _$PlanNotifier {
  @override
  Future<MealPlan?> build() async {
    return isar.mealPlans.filter().isActiveEqualTo(true).findFirst();
  }

  /// Validates [rawJson] and activates the plan in a single Isar writeTxn:
  /// - same `plan_id` + `revision` + structurally identical JSON → reactivate;
  /// - same `plan_id` + `revision` + different JSON → error asking to bump revision;
  /// - new `plan_id` or new `revision` → insert & activate, deactivating previous.
  Future<PlanImportResult> importPlan(String rawJson) async {
    final parsed = parsePlanJson(rawJson);
    if (!parsed.isValid) {
      throw PlanImportException(
        'O JSON do plano contém erros de validação.',
        validationErrors: parsed.errors,
      );
    }
    final doc = parsed.doc!;

    late PlanImportResult result;
    await isar.writeTxn(() async {
      final existing = await isar.mealPlans
          .filter()
          .planIdEqualTo(doc.planId)
          .revisionEqualTo(doc.revision)
          .findFirst();

      if (existing != null) {
        if (!planJsonStructurallyEqual(existing.sourceJson, rawJson)) {
          throw PlanImportException(
            'Já existe a revisão ${doc.revision} deste plano com conteúdo diferente. Aumente o campo revision.',
          );
        }

        final currentlyActive = await isar.mealPlans
            .filter()
            .isActiveEqualTo(true)
            .findAll();
        final toUpdate = <MealPlan>[];
        for (final p in currentlyActive) {
          if (p.id != existing.id) {
            p.isActive = false;
            toUpdate.add(p);
          }
        }
        if (!existing.isActive) {
          existing.isActive = true;
          toUpdate.add(existing);
        }
        if (toUpdate.isNotEmpty) {
          await isar.mealPlans.putAll(toUpdate);
        }

        result = PlanImportResult(
          plan: existing,
          doc: doc,
          outcome: PlanImportOutcome.reactivatedSame,
        );
        return;
      }

      final currentlyActive = await isar.mealPlans
          .filter()
          .isActiveEqualTo(true)
          .findAll();
      for (final p in currentlyActive) {
        p.isActive = false;
      }
      if (currentlyActive.isNotEmpty) {
        await isar.mealPlans.putAll(currentlyActive);
      }

      final newPlan = MealPlan()
        ..planId = doc.planId
        ..revision = doc.revision
        ..name = doc.name
        ..schemaVersion = doc.schemaVersion
        ..sourceJson = rawJson
        ..importedAt = DateTime.now()
        ..isActive = true;

      await isar.mealPlans.put(newPlan);
      result = PlanImportResult(
        plan: newPlan,
        doc: doc,
        outcome: PlanImportOutcome.importedNew,
      );
    });

    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
    return result;
  }
}
