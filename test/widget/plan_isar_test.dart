import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';

import '../helpers/isar_test_helper.dart';

String _loadFixtureRaw() =>
    File('test/fixtures/meal_plan_sample.json').readAsStringSync();

void main() {
  late Directory tempDir;

  setUpAll(() async {
    await ensureIsarCoreInitialized();
  });

  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_plan_isar_test_');
  });

  tearDown(() async {
    await closeTestIsar(tempDir);
  });

  test('plan stored with broken accents is repaired on open', () async {
    final raw = _loadFixtureRaw();
    // What v1.2.0 stored: UTF-8 bytes read one per character.
    final broken = String.fromCharCodes(utf8.encode(raw));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(planNotifierProvider.notifier);
    final imported = await notifier.importPlan(broken);
    expect(imported.doc.slots.first.label, 'CafÃ© da manhÃ£');
    final mealId = await container
        .read(mealQueueNotifierProvider.notifier)
        .logPlanMeal(
          plan: imported.doc,
          slotId: 'cafe',
          variantId: 'padrao',
          selection: const {
            'carbo': ['pao'],
            'proteina': ['ovos'],
          },
          eatenAt: DateTime(2026, 12, 28, 8),
        );

    await db.repairMisdecodedPlans(db.isar);

    final plan = (await db.isar.mealPlans.where().findFirst())!;
    expect(plan.sourceJson, raw);
    final meal = (await db.isar.meals.get(mealId))!;
    expect(meal.userNote, 'Pão francês + Ovos');
    expect(meal.aiEmoji, '☕');
    await meal.components.load();
    expect(
      meal.components.map((c) => c.normalizedTag),
      containsAll(['pao frances', 'ovo']),
    );
    // Importing the same file again is accepted.
    expect(
      (await notifier.importPlan(raw)).outcome,
      PlanImportOutcome.reactivatedSame,
    );
  });

  test(
    'import, re-import same content, reject modified same revision, switch revision',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(planNotifierProvider.notifier);

      final rawV1 = _loadFixtureRaw();
      final res1 = await notifier.importPlan(rawV1);
      expect(res1.outcome, PlanImportOutcome.importedNew);
      expect(res1.plan.isActive, isTrue);

      // Re-import same plan_id & revision with different JSON formatting -> reactivate
      final decoded = jsonDecode(rawV1) as Map<String, dynamic>;
      final reformattedV1 = const JsonEncoder.withIndent(
        '    ',
      ).convert(decoded);
      final resSame = await notifier.importPlan(reformattedV1);
      expect(resSame.outcome, PlanImportOutcome.reactivatedSame);
      expect(await db.isar.mealPlans.count(), 1);

      // Same plan_id & revision with different content -> error mentioning revision
      final modifiedSameRev = Map<String, dynamic>.from(decoded)
        ..['name'] = 'Outro nome sem subir revisao';
      await expectLater(
        notifier.importPlan(jsonEncode(modifiedSameRev)),
        throwsA(
          isA<PlanImportException>().having(
            (e) => e.message,
            'message',
            contains('revision'),
          ),
        ),
      );
      expect(await db.isar.mealPlans.count(), 1);

      // Import revision 2 -> activates rev 2, deactivates rev 1 without deleting it
      final rev2Map = Map<String, dynamic>.from(decoded)
        ..['revision'] = 2
        ..['name'] = 'Plano de exemplo v2';
      final res2 = await notifier.importPlan(jsonEncode(rev2Map));
      expect(res2.outcome, PlanImportOutcome.importedNew);
      expect(await db.isar.mealPlans.count(), 2);

      final activePlans = await db.isar.mealPlans
          .filter()
          .isActiveEqualTo(true)
          .findAll();
      expect(activePlans, hasLength(1));
      expect(activePlans.single.revision, 2);

      // Re-importing v1 reactivates v1 and deactivates v2
      final resReactivateV1 = await notifier.importPlan(rawV1);
      expect(resReactivateV1.outcome, PlanImportOutcome.reactivatedSame);
      final activeAfter = await db.isar.mealPlans
          .filter()
          .isActiveEqualTo(true)
          .findAll();
      expect(activeAfter, hasLength(1));
      expect(activeAfter.single.revision, 1);
    },
  );

  test(
    'logPlanMeal persists meal, components, and undo deletes both',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final mealNotifier = container.read(mealQueueNotifierProvider.notifier);

      final doc = parsePlanJson(_loadFixtureRaw()).doc!;
      final eatenAt = DateTime(2026, 12, 28, 8, 15);

      final mealId = await mealNotifier.logPlanMeal(
        plan: doc,
        slotId: 'cafe',
        variantId: 'padrao',
        selection: const {
          'carbo': ['pao'],
          'proteina': ['ovos'],
        },
        eatenAt: eatenAt,
      );

      final meal = (await db.isar.meals.get(mealId))!;
      expect(meal.source, MealSource.plan);
      expect(meal.status, MealStatus.done);
      expect(meal.capturedAt, eatenAt);
      expect(meal.kcalPoint, 296);
      // Logged by hand: planned as stated, so ±10%.
      expect(meal.kcalMin, 266);
      expect(meal.kcalMax, 326);
      expect(meal.proteinPoint, 17);
      expect(meal.proteinMin, 15);
      expect(meal.proteinMax, 19);
      expect(meal.carbPoint, 30);
      expect(meal.carbMin, 27);
      expect(meal.carbMax, 33);
      expect(meal.fatPoint, 12);
      expect(meal.fatMin, 10);
      expect(meal.fatMax, 13);
      expect(meal.aiRawJson, isNull);
      expect(meal.aiEmoji, '☕');
      expect(meal.userNote, 'Pão francês + Ovos');
      expect(meal.planRef, 'exemplo@1');
      expect(meal.planSlotId, 'cafe');
      expect(meal.planVariantId, 'padrao');
      expect(meal.planFollowed, isTrue);

      await meal.components.load();
      expect(meal.components, hasLength(2));
      final compNames = meal.components.map((c) => c.name).toList();
      expect(compNames, containsAll(['Pão francês', 'Ovo']));
      final paoComp = meal.components.firstWhere(
        (c) => c.name == 'Pão francês',
      );
      expect(paoComp.normalizedTag, 'pao frances');
      expect(paoComp.estimatedMassG, 50);
      expect(paoComp.grupoAlimentar, 'graos_cereais');
      expect(paoComp.metodoPreparo, 'assado');

      // updateKcalPoint keeps min == max == newKcal for MealSource.plan
      await mealNotifier.updateKcalPoint(mealId, 350);
      final edited = (await db.isar.meals.get(mealId))!;
      expect(edited.kcalPoint, 350);
      expect(edited.kcalMin, 350);
      expect(edited.kcalMax, 350);
      expect(edited.proteinMin, edited.proteinPoint);
      expect(edited.proteinMax, edited.proteinPoint);

      // Undo via deleteMeal removes meal and all linked components
      await mealNotifier.deleteMeal(mealId);
      expect(await db.isar.meals.get(mealId), isNull);
      expect(await db.isar.mealComponents.count(), 0);
    },
  );

  test(
    'legacy Meal record without plan fields is readable with null plan fields',
    () async {
      final now = DateTime(2026, 12, 28, 12, 0);
      final legacy = Meal()
        ..capturedAt = now
        ..source = MealSource.manual
        ..status = MealStatus.done
        ..userNote = 'Almoço antigo'
        ..kcalPoint = 550
        ..createdAt = now
        ..updatedAt = now;

      await db.isar.writeTxn(() => db.isar.meals.put(legacy));
      final readBack = (await db.isar.meals.get(legacy.id))!;

      expect(readBack.userNote, 'Almoço antigo');
      expect(readBack.planRef, isNull);
      expect(readBack.planSlotId, isNull);
      expect(readBack.planVariantId, isNull);
      expect(readBack.planSelectionJson, isNull);
      expect(readBack.planFollowed, isNull);
    },
  );

  test(
    'createMeal sets barcode status to done and stores optional plan metadata',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final mealNotifier = container.read(mealQueueNotifierProvider.notifier);

      final eatenAt = DateTime(2026, 12, 28, 18, 20);
      final id = await mealNotifier.createMeal(
        source: MealSource.barcode,
        userNote: 'Barra proteica',
        kcalPoint: 210,
        proteinPoint: 15,
        carbPoint: 20,
        fatPoint: 8,
        capturedAt: eatenAt,
        planRef: 'exemplo@1',
        planSlotId: 'jantar',
        planFollowed: false,
      );

      final saved = (await db.isar.meals.get(id))!;
      expect(saved.status, MealStatus.done);
      expect(saved.capturedAt, eatenAt);
      expect(saved.planRef, 'exemplo@1');
      expect(saved.planSlotId, 'jantar');
      expect(saved.planFollowed, isFalse);
    },
  );

  test(
    'todayMealsProvider and mealsForDayProvider exclude 00:00:00 of next day',
    () async {
      final day = DateTime(2026, 12, 28);
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 14, 0)),
        ],
      );
      addTearDown(container.dispose);

      final mealTodayStart = Meal()
        ..capturedAt = DateTime(2026, 12, 28, 0, 0, 0)
        ..source = MealSource.manual
        ..status = MealStatus.done
        ..userNote = 'Meia-noite hoje'
        ..createdAt = day
        ..updatedAt = day;

      final mealNextDayMidnight = Meal()
        ..capturedAt = DateTime(2026, 12, 29, 0, 0, 0)
        ..source = MealSource.manual
        ..status = MealStatus.done
        ..userNote = 'Meia-noite amanhã'
        ..createdAt = day
        ..updatedAt = day;

      await db.isar.writeTxn(() async {
        await db.isar.meals.putAll([mealTodayStart, mealNextDayMidnight]);
      });

      final todayList = await container.read(todayMealsProvider.future);
      expect(todayList.map((m) => m.userNote), ['Meia-noite hoje']);

      final dayList = await container.read(mealsForDayProvider(day).future);
      expect(dayList.map((m) => m.userNote), ['Meia-noite hoje']);

      final nextDayList = await container.read(
        mealsForDayProvider(DateTime(2026, 12, 29)).future,
      );
      expect(nextDayList.map((m) => m.userNote), ['Meia-noite amanhã']);
    },
  );
}
