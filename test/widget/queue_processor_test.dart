import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/gemini/gemini_service.dart';
import 'package:gema/core/gemini/plan_refine_service.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/services/queue_processor.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/plan_recognition.dart';
import 'package:gema/features/plan/models/meal_plan.dart';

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

PlanMatch _breakfastMatch({bool offPlan = false}) {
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
    portions: const {
      'carbo': PlanPortion(basis: PortionBasis.photo),
      'proteina': PlanPortion(basis: PortionBasis.photo),
    },
    offPlan: offPlan,
  );
}

const _refinement = PlanRefinement(
  grams: {'carbo': 80, 'proteina': 100},
  extras: [PlanExtra(name: 'Bolo', kcalMin: 160, kcalMax: 280, kcalPoint: 200)],
);

void main() {
  late Directory tempDir;
  late ProviderContainer container;
  late MealQueueNotifier notifier;
  var estimates = 0;
  var planChecks = 0;
  var refines = 0;

  setUpAll(ensureIsarCoreInitialized);

  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_queue_test_');
    container = ProviderContainer();
    notifier = container.read(mealQueueNotifierProvider.notifier);
    estimates = 0;
    planChecks = 0;
    refines = 0;
  });

  tearDown(() async {
    container.dispose();
    await closeTestIsar(tempDir);
  });

  QueueProcessor startQueue({
    Future<PlanMatch?> Function()? recognize,
    Future<GeminiResult> Function()? estimate,
    Future<PlanRefinement> Function()? refine,
  }) {
    final queue = QueueProcessor.forTest(
      isarProvider: () => db.isar,
      apiKeyLoader: () async => 'key',
      planRecognizer: ({required db, required apiKey, required meal}) async {
        planChecks++;
        return recognize?.call();
      },
      planRefiner:
          ({
            required apiKey,
            required components,
            required photoPath,
            List<String> photoPaths = const [],
            required userNote,
            required retryCount,
          }) async {
            refines++;
            expect(userNote, 'pão com ovo');
            expect(components.map((c) => c.id), ['carbo', 'proteina']);
            return refine == null ? _refinement : refine();
          },
      mealEstimator:
          ({
            required apiKey,
            required photoPath,
            List<String> photoPaths = const [],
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

  Future<void> seedPlan() => db.isar.writeTxn(
    () => db.isar.mealPlans.put(
      MealPlan()
        ..planId = _plan.planId
        ..revision = _plan.revision
        ..name = _plan.name
        ..schemaVersion = _plan.schemaVersion
        ..sourceJson = File(
          'test/fixtures/meal_plan_sample.json',
        ).readAsStringSync()
        ..importedAt = DateTime(2026, 12, 28)
        ..isActive = true,
    ),
  );

  Future<Meal> waitRefined(int id) => db.isar.meals
      .watchObject(id, fireImmediately: true)
      .firstWhere(
        (m) =>
            m != null &&
            m.status != MealStatus.queued &&
            m.status != MealStatus.processing &&
            m.planRefining != true,
      )
      .timeout(const Duration(seconds: 5))
      .then((m) => m!);

  Future<void> drain(QueueProcessor queue) async {
    queue.stop();
    await queue.pauseAndDrain();
  }

  group('second analysis', () {
    setUp(seedPlan);

    Future<PlanMatch?> offPlan() async => _breakfastMatch(offPlan: true);

    test('fills portions and extras of the suggestion', () async {
      final id = await photoMeal();
      startQueue(
        recognize: offPlan,
        refine: () async {
          final shown = (await db.isar.meals.get(id))!;
          // The card is already up, with the planned totals.
          expect(isPlanSuggestion(shown), isTrue);
          expect((shown.planRefining, shown.kcalPoint), (true, 296));
          return _refinement;
        },
      );

      final meal = await waitRefined(id);
      final detail = PlanDetail.decode(meal.planDetailJson);
      expect(meal.status, MealStatus.provisional);
      expect(detail.offPlan, isFalse);
      expect(detail.note, isNull);
      expect(detail.portions['carbo']!.level, PortionLevel.more);
      expect(detail.portions['proteina']!.level, PortionLevel.planned);
      expect(detail.extras.single.name, 'Bolo');
      // 150 × 1.35 + 146 + 200.
      expect(meal.kcalPoint, 549);
      expect((refines, estimates), (1, 0));
    });

    test('keeps a portion the user corrected meanwhile', () async {
      final id = await photoMeal();
      startQueue(
        recognize: offPlan,
        refine: () async {
          await notifier.updatePlanDetail(
            id,
            _plan,
            (d) => d.withPortion('carbo', const PlanPortion.weighed(25)),
          );
          return _refinement;
        },
      );

      final meal = await waitRefined(id);
      final detail = PlanDetail.decode(meal.planDetailJson);
      expect(detail.portions['carbo']!.grams, 25);
      expect(detail.extras, hasLength(1));
      expect(meal.kcalPoint, 75 + 146 + 200);
    });

    test('rewrites a suggestion confirmed as is', () async {
      final id = await photoMeal();
      final eatenAt = DateTime(2026, 12, 28, 8, 15);
      startQueue(
        recognize: offPlan,
        refine: () async {
          await notifier.savePlanMeal(
            id,
            plan: _plan,
            slotId: 'cafe',
            variantId: 'padrao',
            selection: _breakfastMatch().selection,
            eatenAt: eatenAt,
          );
          return _refinement;
        },
      );

      final meal = await waitRefined(id);
      expect((meal.status, meal.source), (MealStatus.done, MealSource.plan));
      expect(meal.capturedAt, eatenAt);
      expect(meal.kcalPoint, 549);
      await meal.components.load();
      expect(meal.components.map((c) => c.name), contains('Bolo'));
      expect(await db.isar.mealComponents.count(), 3);
    });

    test('is discarded after a rejection', () async {
      final id = await photoMeal();
      startQueue(
        recognize: offPlan,
        refine: () async {
          await notifier.rejectPlanSuggestion(id);
          return _refinement;
        },
      );

      final meal = await waitFor(id, MealStatus.done);
      expect(meal.kcalPoint, 450);
      expect(meal.planDetailJson, isNull);
      expect(meal.planRefining, isNull);
    });

    test('is discarded after an edit on the sheet', () async {
      final id = await photoMeal();
      final queue = startQueue(
        recognize: offPlan,
        refine: () async {
          await notifier.savePlanMeal(
            id,
            plan: _plan,
            slotId: 'cafe',
            variantId: 'padrao',
            selection: const {
              'carbo': ['pao'],
            },
            eatenAt: DateTime(2026, 12, 28, 8, 15),
            detail: PlanDetail.empty,
          );
          return _refinement;
        },
      );
      while (refines == 0 || queue.isRunning) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      final meal = (await db.isar.meals.get(id))!;
      expect((meal.kcalPoint, meal.planRefining), (150, null));
      expect(meal.planDetailJson, isNull);
    });

    test('a failure keeps the suggestion and says it is incomplete', () async {
      final id = await photoMeal();
      startQueue(
        recognize: offPlan,
        refine: () async => throw const GeminiApiException('400'),
      );

      final meal = await waitRefined(id);
      expect(meal.status, MealStatus.provisional);
      expect(meal.kcalPoint, 296);
      expect(PlanDetail.decode(meal.planDetailJson).offPlan, isTrue);
      expect(refines, 1);
    });

    test('rate limits give up after the same budget as estimates', () async {
      final id = await photoMeal();
      startQueue(
        recognize: offPlan,
        refine: () async => throw const GeminiRateLimitException(0),
      );

      expect((await waitRefined(id)).status, MealStatus.provisional);
      expect(refines, 8);
    });

    test('a new meal does not wait for its pause', () async {
      await photoMeal();
      startQueue(
        recognize: () async =>
            planChecks == 1 ? _breakfastMatch(offPlan: true) : null,
        refine: () async => refines == 1
            ? throw const GeminiRateLimitException(100)
            : _refinement,
      );
      while (refines == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      final next = await photoMeal();
      expect((await waitFor(next, MealStatus.done)).kcalPoint, 450);
    });

    test('waits for the connection, then resumes after a restart', () async {
      final id = await photoMeal();
      final first = startQueue(
        recognize: offPlan,
        refine: () async => throw http.ClientException('offline'),
      );
      while (refines < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await drain(first);
      expect((await db.isar.meals.get(id))!.planRefining, isTrue);

      startQueue();
      final meal = await waitRefined(id);
      expect(PlanDetail.decode(meal.planDetailJson).extras, hasLength(1));
    });

    test('a doubtful portion without a photo needs no second look', () async {
      final id = await photoMeal();
      final match = _breakfastMatch();
      startQueue(
        recognize: () async => PlanMatch(
          plan: match.plan,
          slot: match.slot,
          variant: match.variant,
          selection: match.selection,
          confidence: match.confidence,
          portions: match.portions,
          portionDoubt: true,
        ),
      );

      final meal = await waitFor(id, MealStatus.provisional);
      expect(meal.planRefining, isNull);
      expect(refines, 0);
    });
  });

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

  group('slot chosen by the user', () {
    Future<Meal> judged(int id) async {
      expect(
        await notifier.judgeAsPlanSlot(id, planRef: _plan.ref, slotId: 'cafe'),
        isTrue,
      );
      return (await db.isar.meals.get(id))!;
    }

    test('an estimated meal is judged again as that slot', () async {
      final id = await photoMeal();
      final first = startQueue(
        estimate: () async => const GeminiResult(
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
          mealName: '',
          mealSummary: '',
          mealEmoji: '🍔',
          assumptions: [],
          scaleReferenceFound: false,
          components: [
            {'name': 'Pão', 'kcal_point': 450},
          ],
          rawJson: '{}',
        ),
      );
      await waitFor(id, MealStatus.done);
      await drain(first);
      expect(await db.isar.mealComponents.count(), 1);

      final meal = await judged(id);
      expect(
        (meal.status, meal.kcalPoint, meal.planSlotId, meal.planFollowed),
        (MealStatus.queued, 0, 'cafe', null),
      );
      expect(await db.isar.mealComponents.count(), 0);

      startQueue(recognize: () async => _breakfastMatch());
      expect(isPlanSuggestion(await waitFor(id, MealStatus.provisional)), true);
      expect((planChecks, estimates), (2, 1));
    });

    test('a plan record goes back to a suggestion, photo kept', () async {
      final id = await notifier.logPlanMeal(
        plan: _plan,
        slotId: _plan.slots[1].id,
        variantId: _plan.slots[1].variants.first.id,
        selection: const {},
        eatenAt: DateTime(2026, 12, 28, 8),
      );
      // Nothing to judge without a photo.
      expect(
        await notifier.judgeAsPlanSlot(id, planRef: 'x', slotId: 'cafe'),
        isFalse,
      );
      await db.isar.writeTxn(() async {
        final meal = (await db.isar.meals.get(id))!;
        await db.isar.meals.put(meal..photoPath = 'missing.jpg');
      });
      final meal = await judged(id);
      expect(
        (meal.source, meal.userNote, meal.photoPath, meal.planSelectionJson),
        (MealSource.aiPhoto, '', 'missing.jpg', null),
      );
    });

    test('a failed check ends as an estimate outside the plan', () async {
      final id = await photoMeal();
      await db.isar.writeTxn(() async {
        final meal = (await db.isar.meals.get(id))!;
        await db.isar.meals.put(meal..planSlotId = 'cafe');
      });
      startQueue(recognize: () async => throw const GeminiApiException('404'));
      final meal = await waitFor(id, MealStatus.done);
      expect((meal.planSlotId, meal.planFollowed), ('cafe', false));
    });

    test('a timeout of the check is tried again', () async {
      final id = await photoMeal();
      await db.isar.writeTxn(() async {
        final meal = (await db.isar.meals.get(id))!;
        await db.isar.meals.put(meal..planSlotId = 'cafe');
      });
      startQueue(recognize: () async => throw TimeoutException('slow'));
      await waitFor(id, MealStatus.done);
      expect((planChecks, estimates), (3, 1));
    });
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
