import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/gemini/gemini_service.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/services/queue_processor.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/plan_recognition.dart';

import '../helpers/isar_test_helper.dart';

const _estimate = GeminiResult(
  kcalMin: 400,
  kcalMax: 500,
  kcalPoint: 450,
  proteinMin: 30,
  proteinMax: 40,
  proteinPoint: 35,
  carbMin: 40,
  carbMax: 50,
  carbPoint: 45,
  fatMin: 10,
  fatMax: 15,
  fatPoint: 12,
  aiConfidence: 'high',
  mealName: 'Estimada',
  mealSummary: 'Resumo',
  mealEmoji: '🍔',
  assumptions: [],
  scaleReferenceFound: false,
  components: [],
  rawJson: '{}',
);

final _plan = parsePlanJson(
  File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
).doc!;

PlanMatch _breakfastMatch() {
  final slot = _plan.slotById('cafe')!;
  return PlanMatch(
    plan: _plan,
    slot: slot,
    variant: slot.variants.first,
    selection: const {
      'carbo': ['pao'],
      'proteina': ['ovos'],
    },
    confidence: 0.9,
  );
}

void main() {
  late Directory tempDir;
  late ProviderContainer container;
  late MealQueueNotifier notifier;
  var estimates = 0;
  var planChecks = 0;

  setUpAll(ensureIsarCoreInitialized);

  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_queue_test_');
    container = ProviderContainer();
    notifier = container.read(mealQueueNotifierProvider.notifier);
    estimates = 0;
    planChecks = 0;
  });

  tearDown(() async {
    container.dispose();
    await closeTestIsar(tempDir);
  });

  QueueProcessor startQueue({
    Future<PlanMatch?> Function()? recognize,
    Future<GeminiResult> Function()? estimate,
  }) {
    final queue = QueueProcessor.forTest(
      isarProvider: () => db.isar,
      apiKeyLoader: () async => 'key',
      planRecognizer: ({required db, required apiKey, required meal}) async {
        planChecks++;
        return recognize?.call();
      },
      mealEstimator:
          ({
            required apiKey,
            required photoPath,
            required userNote,
            required retryCount,
          }) async {
            estimates++;
            return estimate == null ? _estimate : estimate();
          },
    );
    addTearDown(queue.pauseAndDrain);
    addTearDown(queue.stop);
    return queue..start();
  }

  Future<Meal> waitFor(int id, MealStatus status) => db.isar.meals
      .watchObject(id, fireImmediately: true)
      .firstWhere((m) => m?.status == status)
      .timeout(const Duration(seconds: 5))
      .then((m) => m!);

  Future<int> photoMeal() => notifier.createMeal(
    source: MealSource.aiPhoto,
    userNote: 'pão com ovo',
    capturedAt: DateTime(2026, 12, 28, 8, 15),
  );

  test('a plan match waits for the user and skips the estimate', () async {
    final id = await photoMeal();
    startQueue(recognize: () async => _breakfastMatch());

    final suggested = await waitFor(id, MealStatus.provisional);
    expect(isPlanSuggestion(suggested), isTrue);
    expect(suggested.kcalPoint, 296);
    expect(suggested.planFollowed, isNull);
    expect(suggested.userNote, 'pão com ovo');
    expect(estimates, 0);

    await notifier.savePlanMeal(
      id,
      plan: _plan,
      slotId: 'cafe',
      variantId: 'padrao',
      selection: decodePlanSelection(suggested.planSelectionJson),
      eatenAt: suggested.capturedAt,
    );

    final confirmed = (await db.isar.meals.get(id))!;
    expect(confirmed.status, MealStatus.done);
    expect(confirmed.source, MealSource.plan);
    expect(confirmed.planFollowed, isTrue);
    expect(await db.isar.meals.count(), 1);
    await confirmed.components.load();
    expect(confirmed.components, hasLength(2));
  });

  test('a rejected match is estimated and not checked again', () async {
    final id = await photoMeal();
    startQueue(recognize: () async => _breakfastMatch());
    await waitFor(id, MealStatus.provisional);

    await notifier.rejectPlanSuggestion(id);

    final done = await waitFor(id, MealStatus.done);
    expect(done.kcalPoint, 450);
    expect(done.planSlotId, isNull);
    expect(done.planFollowed, isFalse);
    expect((planChecks, estimates), (1, 1));
  });

  test('a meal time corrected during the analysis is kept', () async {
    final corrected = DateTime(2026, 12, 27, 19, 30);
    for (final matches in [true, false]) {
      final id = await photoMeal();
      final queue = startQueue(
        recognize: () async {
          await notifier.updateCapturedAt(id, corrected);
          return matches ? _breakfastMatch() : null;
        },
      );
      final meal = await waitFor(
        id,
        matches ? MealStatus.provisional : MealStatus.done,
      );
      expect(meal.capturedAt, corrected, reason: 'matches: $matches');
      queue.stop();
      await queue.pauseAndDrain();
    }
  });

  test('a failing plan check falls back to the estimate', () async {
    final id = await photoMeal();
    startQueue(recognize: () async => throw const GeminiApiException('404'));
    expect((await waitFor(id, MealStatus.done)).kcalPoint, 450);
  });

  test('"Comi outra coisa" skips the plan check', () async {
    final id = await notifier.createMeal(
      source: MealSource.aiPhoto,
      userNote: 'pizza',
      planSlotId: 'cafe',
      planFollowed: false,
    );
    startQueue(recognize: () async => _breakfastMatch());
    await waitFor(id, MealStatus.done);
    expect(planChecks, 0);
  });

  test('offline meals stay queued until the connection is back', () async {
    final id = await photoMeal();
    startQueue(
      estimate: () async =>
          estimates < 3 ? throw http.ClientException('offline') : _estimate,
    );
    expect((await waitFor(id, MealStatus.done)).kcalPoint, 450);
    expect(estimates, 3);
  });

  test('a meal orphaned in processing is picked up on start', () async {
    final id = await photoMeal();
    await db.isar.writeTxn(() async {
      final meal = (await db.isar.meals.get(id))!;
      await db.isar.meals.put(meal..status = MealStatus.processing);
    });
    startQueue();
    await waitFor(id, MealStatus.done);
  });

  test('a meal discarded mid-request does not come back', () async {
    final id = await photoMeal();
    final queue = startQueue(
      estimate: () async {
        await notifier.deleteMeal(id);
        return _estimate;
      },
    );
    while (estimates == 0 || queue.isRunning) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await db.isar.meals.get(id), isNull);
    expect(await db.isar.mealComponents.count(), 0);
  });

  test('an unconfirmed suggestion does not log the plan slot', () async {
    final id = await photoMeal();
    startQueue(recognize: () async => _breakfastMatch());
    final suggested = await waitFor(id, MealStatus.provisional);

    final slots = resolveDaySlots(
      plan: _plan,
      now: DateTime(2026, 12, 28, 8, 30),
      todayMeals: [suggested],
      historicalMeals: const [],
    );
    expect(slots.first.isLogged, isFalse);
  });

  test('rate limits end in a visible error and check the plan once', () async {
    final id = await photoMeal();
    startQueue(estimate: () async => throw const GeminiRateLimitException(0));
    final failed = await waitFor(id, MealStatus.error);
    expect((failed.retryCount, estimates, planChecks), (8, 8, 1));
  });

  test('a rate limit does not use up the timeout budget', () async {
    final id = await photoMeal();
    startQueue(
      estimate: () async => switch (estimates) {
        1 => throw const GeminiRateLimitException(0),
        <= 6 => throw TimeoutException('slow'),
        _ => _estimate,
      },
    );
    await waitFor(id, MealStatus.done);
    expect(estimates, 7);
  });

  test('offline during the plan check keeps the meal queued', () async {
    final id = await photoMeal();
    startQueue(
      recognize: () async => planChecks < 3
          ? throw http.ClientException('offline')
          : _breakfastMatch(),
    );
    await waitFor(id, MealStatus.provisional);
    expect((planChecks, estimates), (3, 0));
  });

  test('a meal discarded during the plan check is not estimated', () async {
    final id = await photoMeal();
    final queue = startQueue(
      recognize: () async {
        await notifier.deleteMeal(id);
        return null;
      },
    );
    while (planChecks == 0 || queue.isRunning) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await db.isar.meals.get(id), isNull);
    expect(estimates, 0);
  });

  test(
    'a late estimate does not overwrite a status changed meanwhile',
    () async {
      final id = await photoMeal();
      final queue = startQueue(
        estimate: () async {
          await db.isar.writeTxn(() async {
            final meal = (await db.isar.meals.get(id))!;
            await db.isar.meals.put(meal..status = MealStatus.error);
          });
          return _estimate;
        },
      );
      while (estimates == 0 || queue.isRunning) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final meal = (await db.isar.meals.get(id))!;
      expect((meal.status, meal.kcalPoint), (MealStatus.error, 0));
    },
  );

  test('correcting a recorded plan meal replaces its components', () async {
    final id = await notifier.logPlanMeal(
      plan: _plan,
      slotId: 'cafe',
      variantId: 'padrao',
      selection: const {
        'carbo': ['pao'],
        'proteina': ['ovos'],
      },
      eatenAt: DateTime(2026, 12, 28, 8),
    );
    await notifier.savePlanMeal(
      id,
      plan: _plan,
      slotId: 'cafe',
      variantId: 'padrao',
      selection: const {
        'carbo': ['pao'],
      },
      eatenAt: DateTime(2026, 12, 28, 9),
    );

    final meal = (await db.isar.meals.get(id))!;
    expect(await db.isar.meals.count(), 1);
    expect(meal.capturedAt.hour, 9);
    expect(meal.kcalPoint, lessThan(296));
    await meal.components.load();
    expect(meal.components, hasLength(1));
    // The replaced ones must not linger in the database either.
    expect(await db.isar.mealComponents.count(), 1);
  });

  test('confirm and reject ignore a meal that is no suggestion', () async {
    final id = await photoMeal();
    startQueue();
    await waitFor(id, MealStatus.done);

    await notifier.savePlanMeal(
      id,
      plan: _plan,
      slotId: 'cafe',
      variantId: 'padrao',
      selection: const {
        'carbo': ['pao'],
      },
      eatenAt: DateTime(2026, 12, 28, 8),
    );
    await notifier.rejectPlanSuggestion(id);
    await notifier.retryMeal(id);

    final meal = (await db.isar.meals.get(id))!;
    expect((meal.status, meal.source), (MealStatus.done, MealSource.aiPhoto));
    expect(meal.kcalPoint, 450);
  });

  test('a failed meal stays in the day and can be retried', () async {
    final id = await photoMeal();
    startQueue(
      estimate: () async =>
          estimates == 1 ? throw const GeminiApiException('400') : _estimate,
    );
    await waitFor(id, MealStatus.error);
    final day = await container.read(
      mealsForDayProvider(DateTime(2026, 12, 28)).future,
    );
    expect(day.single.status, MealStatus.error);

    await notifier.retryMeal(id);
    await waitFor(id, MealStatus.done);
  });
}
