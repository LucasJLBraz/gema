import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:share_plus/share_plus.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/export/backup_service.dart';
import 'package:gema/core/gemini/gemini_service.dart';
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/gamification/models/xp_event.dart';
import 'package:gema/features/gamification/providers/xp_provider.dart';
import 'package:gema/features/goals/models/goal.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/services/queue_processor.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/models/shopping_list.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/plan/providers/shopping_list_provider.dart';
import 'package:gema/features/products/models/product.dart';
import 'package:gema/features/reminders/models/reminder_settings.dart';
import 'package:gema/features/reminders/providers/reminder_provider.dart';
import 'package:gema/features/summary/models/daily_summary.dart';
import 'package:gema/features/water/models/water_log.dart';
import 'package:gema/features/water/providers/water_provider.dart';
import 'package:gema/features/weight/models/weight_entry.dart';
import 'package:gema/features/weight/providers/weight_provider.dart';

import '../helpers/isar_test_helper.dart';

Future<void> _seedAllNineCollections(Isar isar) async {
  final samplePlanJson = File(
    'test/fixtures/meal_plan_sample.json',
  ).readAsStringSync();

  final mealPlan1 = MealPlan()
    ..id = 101
    ..planId = 'exemplo'
    ..revision = 1
    ..name = 'Plano v1'
    ..schemaVersion = 1
    ..sourceJson = samplePlanJson
    ..importedAt = DateTime(2026, 12, 20, 9, 0)
    ..isActive = false;

  final mealPlan2 = MealPlan()
    ..id = 102
    ..planId = 'exemplo'
    ..revision = 2
    ..name = 'Plano v2'
    ..schemaVersion = 1
    ..sourceJson = samplePlanJson
    ..importedAt = DateTime(2026, 12, 28, 7, 30)
    ..isActive = true;

  final meal1 = Meal()
    ..id = 10
    ..capturedAt = DateTime(2026, 12, 28, 8, 15)
    ..photoPath = '/existing/cafe.jpg'
    ..photoDeletedAt = DateTime(2026, 12, 29, 0, 0)
    ..userNote = 'Pão francês + Ovos'
    ..source = MealSource.plan
    ..status = MealStatus.done
    ..kcalMin = 280
    ..kcalMax = 320
    ..kcalPoint = 296
    ..carbMin = 28
    ..carbMax = 34
    ..carbPoint = 30
    ..proteinMin = 15
    ..proteinMax = 20
    ..proteinPoint = 17
    ..fatMin = 10
    ..fatMax = 14
    ..fatPoint = 12
    ..aiConfidence = 'high'
    ..aiRawJson = '{"ok":true}'
    ..aiEmoji = '☕'
    ..retryCount = 1
    ..userEditedKcal = true
    ..planRef = 'exemplo@2'
    ..planSlotId = 'cafe'
    ..planVariantId = 'padrao'
    ..planSelectionJson = '{"carbo":["pao"],"proteina":["ovos"]}'
    ..planFollowed = true
    ..planDetailJson =
        '{"portions":{"carbo":{"level":"more","basis":"stated"}}}'
    ..createdAt = DateTime(2026, 12, 28, 8, 15)
    ..updatedAt = DateTime(2026, 12, 28, 8, 20);

  final comp1 = MealComponent()
    ..id = 201
    ..name = 'Pão francês'
    ..normalizedTag = 'pao frances'
    ..kcalPoint = 150
    ..grupoAlimentar = 'graos_cereais'
    ..metodoPreparo = 'assado'
    ..estimatedMassG = 50;

  final comp2 = MealComponent()
    ..id = 202
    ..name = 'Ovo'
    ..normalizedTag = 'ovo'
    ..kcalPoint = 146
    ..grupoAlimentar = 'proteina_animal'
    ..metodoPreparo = 'cozido'
    ..estimatedMassG = 100;

  final weight = WeightEntry()
    ..id = 301
    ..measuredOn = DateTime(2026, 12, 28)
    ..weightKg = 78.6
    ..bodyFatPct = 16.2
    ..bodyFatWatchPct = 17.0
    ..bodyFatScalePct = 15.4
    ..note = 'Em jejum';

  final goal = Goal()
    ..id = 401
    ..effectiveFrom = DateTime(2026, 12, 1, 7, 0)
    ..goalType = GoalType.cut
    ..targetWeight = 75.0
    ..targetDate = DateTime(2027, 3, 1)
    ..priorActivityFactor = 1.55
    ..bmr = 1750.5
    ..tdee = 2713.25
    ..kcalTarget = 2200
    ..proteinTargetG = 165
    ..carbTargetG = 220
    ..fatTargetG = 73
    ..heightCm = 178.0
    ..weightKg = 79.0
    ..ageYears = 27
    ..isMale = true
    ..bodyFatPct = 16.5;

  final summary = DailySummary()
    ..id = 501
    ..day = DateTime(2026, 12, 28)
    ..totalKcal = 1950
    ..totalProtein = 160
    ..totalCarb = 190
    ..totalFat = 62
    ..totalWaterMl = 2500
    ..kcalTarget = 2200
    ..deficit = 250
    ..mealsLogged = 4
    ..xpEarned = 170
    ..isCheat = false;

  final xp = XpEvent()
    ..id = 601
    ..day = DateTime(2026, 12, 28)
    ..eventType = XpEventType.waterGoal
    ..xpAmount = 20
    ..createdAt = DateTime(2026, 12, 28, 17, 0);

  final product = Product()
    ..id = 701
    ..barcode = '7891000100103'
    ..name = 'Iogurte Natural'
    ..brand = 'Marca X'
    ..kcal100g = 62.5
    ..protein100g = 4.2
    ..carb100g = 5.1
    ..fat100g = 3.0
    ..lastScannedAt = DateTime(2026, 12, 27, 15, 30);

  final water = WaterLog()
    ..id = 801
    ..day = DateTime(2026, 12, 28)
    ..ml = 500
    ..loggedAt = DateTime(2026, 12, 28, 10, 0);

  final shoppingList = ShoppingList()
    ..id = 901
    ..createdAt = DateTime(2026, 12, 28, 18, 0)
    ..startsOn = DateTime(2026, 12, 29)
    ..days = 7
    ..planRef = 'exemplo@2'
    ..configJson = '{"days":7}'
    ..items = [
      ShoppingItem()
        ..foodId = 'frango'
        ..name = 'Frango'
        ..aisle = 'acougue'
        ..grams = 1300
        ..adLibitum = false
        ..checked = true,
      ShoppingItem()
        ..foodId = 'salada'
        ..name = 'Folhas'
        ..aisle = 'hortifruti'
        ..adLibitum = true
        ..checked = false,
      ShoppingItem()
        ..foodId = null
        ..name = 'Azeite'
        ..aisle = 'mercearia'
        ..quantity = 1
        ..unit = 'garrafa'
        ..adLibitum = false
        ..checked = false,
    ];

  final planReminderGlobal = PlanReminderSetting()
    ..id = 1001
    ..slotId = planReminderGlobalSlotId
    ..enabled = true
    ..leadMinutes = 15;

  final planReminderSlot = PlanReminderSetting()
    ..id = 1002
    ..slotId = 'jantar'
    ..enabled = false
    ..leadMinutes = 0;

  final waterReminder = WaterReminderSetting()
    ..id = 1
    ..enabled = true
    ..intervalMinutes = 60
    ..startHour = 8
    ..startMinute = 30
    ..endHour = 20
    ..endMinute = 45
    ..dailyGoalMl = 2800;

  await isar.writeTxn(() async {
    await isar.mealPlans.putAll([mealPlan1, mealPlan2]);
    await isar.meals.put(meal1);
    await isar.mealComponents.putAll([comp1, comp2]);
    comp1.meal.value = meal1;
    comp2.meal.value = meal1;
    await comp1.meal.save();
    await comp2.meal.save();
    await isar.weightEntrys.put(weight);
    await isar.goals.put(goal);
    await isar.dailySummarys.put(summary);
    await isar.xpEvents.put(xp);
    await isar.products.put(product);
    await isar.waterLogs.put(water);
    await isar.shoppingLists.put(shoppingList);
    await isar.planReminderSettings.putAll([
      planReminderGlobal,
      planReminderSlot,
    ]);
    await isar.waterReminderSettings.put(waterReminder);
  });
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    await ensureIsarCoreInitialized();
  });

  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_backup_isar_test_');
  });

  tearDown(() async {
    await closeTestIsar(tempDir);
  });

  test(
    'backup payload covers every collection and property declared in gemaSchemas and never contains Gemini key',
    () async {
      await _seedAllNineCollections(db.isar);
      final service = BackupService();
      final jsonStr = await service.buildBackupJson(
        now: DateTime(2026, 12, 28, 19, 30),
      );
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;

      expect(decoded['format'], gemaBackupFormat);
      expect(decoded['backup_version'], gemaBackupVersion);
      expect(decoded['app_version'], gemaAppVersion);

      final collections = decoded['collections'] as Map<String, dynamic>;
      final schemaNames = db.gemaSchemas.map((s) => s.name).toSet();
      expect(collections.keys.toSet(), equals(schemaNames));

      // Verify every single property of every collection schema is serialized
      for (final schema in db.gemaSchemas) {
        final rows = collections[schema.name] as List<dynamic>;
        expect(rows, isNotEmpty, reason: '${schema.name} should be seeded');
        final first = rows.first as Map<String, dynamic>;
        expect(first.containsKey('id'), isTrue);
        for (final propName in schema.properties.keys) {
          // Transient queue state: a restored meal owes no second analysis.
          if (schema.name == 'Meal' && propName == 'planRefining') continue;
          expect(
            first.containsKey(propName),
            isTrue,
            reason:
                '${schema.name}.$propName is missing from backup serialization',
          );
        }
      }

      // Gemini API key must never appear anywhere in backup JSON
      expect(jsonStr, isNot(contains('gemini_api_key')));
      expect(jsonStr, isNot(contains('AIza')));
      expect(jsonStr, isNot(contains('apiKey')));
    },
  );

  test(
    'full round-trip across all 9 collections and MealComponent -> Meal links preserves every field and id',
    () async {
      await _seedAllNineCollections(db.isar);

      final exportDir = await Directory.systemTemp.createTemp(
        'gema_backup_export_',
      );
      addTearDown(() async {
        if (await exportDir.exists()) await exportDir.delete(recursive: true);
      });

      final sharedPaths = <String>[];
      final service = BackupService(
        tempDirectoryProvider: () async => exportDir,
        shareFiles: (List<XFile> files, String subject) async {
          sharedPaths.addAll(files.map((f) => f.path));
        },
        clock: () => DateTime(2026, 12, 28, 19, 45),
      );

      final exportedFile = await service.exportBackup();
      expect(
        exportedFile.path.endsWith('gema_backup_20261228-1945.json'),
        isTrue,
      );
      expect(sharedPaths, [exportedFile.path]);

      final rawJson = exportedFile.readAsStringSync();
      final parsed = parseAndValidateBackup(rawJson);
      expect(parsed.isValid, isTrue);
      expect(parsed.backup!.preview.mealCount, 1);
      expect(parsed.backup!.preview.weightCount, 1);
      expect(parsed.backup!.preview.planCount, 2);

      // Wipe and put unrelated data to make sure restore truly replaces DB
      await db.isar.writeTxn(() async {
        await db.isar.clear();
        await db.isar.waterLogs.put(
          WaterLog()
            ..id = 9999
            ..day = DateTime(2026, 1, 1)
            ..ml = 100
            ..loggedAt = DateTime(2026, 1, 1, 12, 0),
        );
      });

      final restoreResult = await restoreBackup(
        parsed.backup!,
        fileExists: (p) => p == '/existing/cafe.jpg',
      );
      expect(restoreResult.clearedPhotoCount, 0);

      // Old record gone
      expect(await db.isar.waterLogs.get(9999), isNull);

      // Meal + all 30 fields including plan fields & min/max
      final meal = (await db.isar.meals.get(10))!;
      expect(meal.capturedAt, DateTime(2026, 12, 28, 8, 15));
      expect(meal.photoPath, '/existing/cafe.jpg');
      expect(meal.photoDeletedAt, DateTime(2026, 12, 29, 0, 0));
      expect(meal.userNote, 'Pão francês + Ovos');
      expect(meal.source, MealSource.plan);
      expect(meal.status, MealStatus.done);
      expect(meal.kcalMin, 280);
      expect(meal.kcalMax, 320);
      expect(meal.kcalPoint, 296);
      expect(meal.carbMin, 28);
      expect(meal.carbMax, 34);
      expect(meal.carbPoint, 30);
      expect(meal.proteinMin, 15);
      expect(meal.proteinMax, 20);
      expect(meal.proteinPoint, 17);
      expect(meal.fatMin, 10);
      expect(meal.fatMax, 14);
      expect(meal.fatPoint, 12);
      expect(meal.aiConfidence, 'high');
      expect(meal.aiRawJson, '{"ok":true}');
      expect(meal.aiEmoji, '☕');
      expect(meal.retryCount, 1);
      expect(meal.userEditedKcal, isTrue);
      expect(meal.planRef, 'exemplo@2');
      expect(meal.planSlotId, 'cafe');
      expect(meal.planVariantId, 'padrao');
      expect(meal.planSelectionJson, '{"carbo":["pao"],"proteina":["ovos"]}');
      expect(meal.planFollowed, isTrue);
      expect(
        meal.planDetailJson,
        '{"portions":{"carbo":{"level":"more","basis":"stated"}}}',
      );
      expect(meal.createdAt, DateTime(2026, 12, 28, 8, 15));
      expect(meal.updatedAt, DateTime(2026, 12, 28, 8, 20));

      // Links in both directions
      await meal.components.load();
      expect(meal.components.map((c) => c.id).toSet(), {201, 202});

      final comp1 = (await db.isar.mealComponents.get(201))!;
      expect(comp1.name, 'Pão francês');
      expect(comp1.normalizedTag, 'pao frances');
      expect(comp1.kcalPoint, 150);
      expect(comp1.grupoAlimentar, 'graos_cereais');
      expect(comp1.metodoPreparo, 'assado');
      expect(comp1.estimatedMassG, 50);
      await comp1.meal.load();
      expect(comp1.meal.value?.id, 10);

      // Remaining 7 collections
      final weight = (await db.isar.weightEntrys.get(301))!;
      expect(weight.measuredOn, DateTime(2026, 12, 28));
      expect(weight.weightKg, 78.6);
      expect(weight.bodyFatPct, 16.2);
      expect(weight.bodyFatWatchPct, 17.0);
      expect(weight.bodyFatScalePct, 15.4);
      expect(weight.note, 'Em jejum');

      final goal = (await db.isar.goals.get(401))!;
      expect(goal.effectiveFrom, DateTime(2026, 12, 1, 7, 0));
      expect(goal.goalType, GoalType.cut);
      expect(goal.targetWeight, 75.0);
      expect(goal.targetDate, DateTime(2027, 3, 1));
      expect(goal.priorActivityFactor, 1.55);
      expect(goal.bmr, 1750.5);
      expect(goal.tdee, 2713.25);
      expect(goal.kcalTarget, 2200);
      expect(goal.proteinTargetG, 165);
      expect(goal.carbTargetG, 220);
      expect(goal.fatTargetG, 73);
      expect(goal.heightCm, 178.0);
      expect(goal.weightKg, 79.0);
      expect(goal.ageYears, 27);
      expect(goal.isMale, isTrue);
      expect(goal.bodyFatPct, 16.5);

      final summary = (await db.isar.dailySummarys.get(501))!;
      expect(summary.day, DateTime(2026, 12, 28));
      expect(summary.totalKcal, 1950);
      expect(summary.totalProtein, 160);
      expect(summary.totalCarb, 190);
      expect(summary.totalFat, 62);
      expect(summary.totalWaterMl, 2500);
      expect(summary.kcalTarget, 2200);
      expect(summary.deficit, 250);
      expect(summary.mealsLogged, 4);
      expect(summary.xpEarned, 170);
      expect(summary.isCheat, isFalse);

      final xp = (await db.isar.xpEvents.get(601))!;
      expect(xp.day, DateTime(2026, 12, 28));
      expect(xp.eventType, XpEventType.waterGoal);
      expect(xp.xpAmount, 20);
      expect(xp.createdAt, DateTime(2026, 12, 28, 17, 0));

      final product = (await db.isar.products.get(701))!;
      expect(product.barcode, '7891000100103');
      expect(product.name, 'Iogurte Natural');
      expect(product.brand, 'Marca X');
      expect(product.kcal100g, 62.5);
      expect(product.protein100g, 4.2);
      expect(product.carb100g, 5.1);
      expect(product.fat100g, 3.0);
      expect(product.lastScannedAt, DateTime(2026, 12, 27, 15, 30));

      final water = (await db.isar.waterLogs.get(801))!;
      expect(water.day, DateTime(2026, 12, 28));
      expect(water.ml, 500);
      expect(water.loggedAt, DateTime(2026, 12, 28, 10, 0));

      final plans = (await db.isar.mealPlans.where().findAll())
        ..sort((a, b) => a.id.compareTo(b.id));
      expect(plans, hasLength(2));
      expect(plans[0].id, 101);
      expect(plans[0].isActive, isFalse);
      expect(plans[1].id, 102);
      expect(plans[1].revision, 2);
      expect(plans[1].isActive, isTrue);

      final restoredList = (await db.isar.shoppingLists.get(901))!;
      expect(restoredList.createdAt, DateTime(2026, 12, 28, 18, 0));
      expect(restoredList.startsOn, DateTime(2026, 12, 29));
      expect(restoredList.days, 7);
      expect(restoredList.planRef, 'exemplo@2');
      expect(restoredList.configJson, '{"days":7}');
      expect(restoredList.items, hasLength(3));
      expect(restoredList.items[0].foodId, 'frango');
      expect(restoredList.items[0].grams, 1300);
      expect(restoredList.items[0].checked, isTrue);
      expect(restoredList.items[1].adLibitum, isTrue);
      expect(restoredList.items[2].foodId, isNull);
      expect(restoredList.items[2].name, 'Azeite');
      expect(restoredList.items[2].quantity, 1);
      expect(restoredList.items[2].unit, 'garrafa');

      final restoredPlanReminders =
          (await db.isar.planReminderSettings.where().findAll())
            ..sort((a, b) => a.id.compareTo(b.id));
      expect(restoredPlanReminders, hasLength(2));
      expect(restoredPlanReminders[0].id, 1001);
      expect(restoredPlanReminders[0].slotId, planReminderGlobalSlotId);
      expect(restoredPlanReminders[0].enabled, isTrue);
      expect(restoredPlanReminders[0].leadMinutes, 15);
      expect(restoredPlanReminders[1].id, 1002);
      expect(restoredPlanReminders[1].slotId, 'jantar');
      expect(restoredPlanReminders[1].enabled, isFalse);

      final restoredWaterReminder = (await db.isar.waterReminderSettings.get(
        1,
      ))!;
      expect(restoredWaterReminder.enabled, isTrue);
      expect(restoredWaterReminder.intervalMinutes, 60);
      expect(restoredWaterReminder.startHour, 8);
      expect(restoredWaterReminder.startMinute, 30);
      expect(restoredWaterReminder.endHour, 20);
      expect(restoredWaterReminder.endMinute, 45);
      expect(restoredWaterReminder.dailyGoalMl, 2800);
    },
  );

  test(
    'restores legacy v1 backup JSON without ShoppingList or reminder keys cleanly',
    () async {
      await _seedAllNineCollections(db.isar);
      final rawJson = await BackupService().buildBackupJson();
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final collections = decoded['collections'] as Map<String, dynamic>;
      collections.remove('ShoppingList');
      collections.remove('PlanReminderSetting');
      collections.remove('WaterReminderSetting');

      final parsed = parseAndValidateBackup(jsonEncode(decoded));
      expect(parsed.isValid, isTrue);
      expect(parsed.backup!.shoppingLists, isEmpty);
      expect(parsed.backup!.planReminderSettings, isEmpty);
      expect(parsed.backup!.waterReminderSettings, isEmpty);

      await restoreBackup(parsed.backup!, fileExists: (_) => true);
      expect(await db.isar.shoppingLists.count(), 0);
      expect(await db.isar.planReminderSettings.count(), 0);
      expect(await db.isar.waterReminderSettings.count(), 0);
      expect(await db.isar.meals.count(), 1);
    },
  );

  test(
    'corrupted file, broken link, or writeTxn failure leaves current data intact',
    () async {
      await _seedAllNineCollections(db.isar);

      final corrupted = parseAndValidateBackup('{corrompido');
      expect(corrupted.isValid, isFalse);

      final validJson = await BackupService().buildBackupJson();
      final brokenMap = jsonDecode(validJson) as Map<String, dynamic>;
      (brokenMap['links']
          as Map<String, dynamic>)['meal_components_to_meal'] = [
        {'component_id': 201, 'meal_id': 99999},
      ];
      final brokenResult = parseAndValidateBackup(jsonEncode(brokenMap));
      expect(brokenResult.isValid, isFalse);

      // Even if a broken link somehow reached restoreBackup, writeTxn rolls back atomically
      final tampered = ParsedBackup(
        backupVersion: 1,
        exportedAt: DateTime(2026, 12, 28),
        appVersion: gemaAppVersion,
        meals: const [],
        mealComponents: const [],
        weightEntries: const [],
        goals: const [],
        dailySummaries: const [],
        xpEvents: const [],
        products: const [],
        waterLogs: const [],
        mealPlans: const [],
        mealComponentLinks: const [
          MealComponentLink(componentId: 1, mealId: 2),
        ],
      );
      await expectLater(restoreBackup(tampered), throwsA(isA<StateError>()));

      // All original records must still be present
      expect(await db.isar.meals.count(), 1);
      expect(await db.isar.mealComponents.count(), 2);
      expect(await db.isar.weightEntrys.count(), 1);
      expect(await db.isar.goals.count(), 1);
      expect(await db.isar.mealPlans.count(), 2);
    },
  );

  test(
    'restore sanitizes missing photoPath and normalizes queued/processing statuses',
    () async {
      final now = DateTime(2026, 12, 28, 12, 0);
      Meal makeMeal({
        required int id,
        required MealStatus status,
        String? photoPath,
        String userNote = '',
      }) => Meal()
        ..id = id
        ..capturedAt = now
        ..photoPath = photoPath
        ..userNote = userNote
        ..source = MealSource.aiPhoto
        ..status = status
        ..createdAt = now
        ..updatedAt = now;

      final backup = ParsedBackup(
        backupVersion: 1,
        exportedAt: now,
        appVersion: gemaAppVersion,
        meals: [
          // 1: done with missing photo -> photoPath cleared, stays done
          makeMeal(
            id: 1,
            status: MealStatus.done,
            photoPath: '/missing/1.jpg',
            userNote: 'Prato',
          ),
          // 2: queued with missing photo and empty note -> error
          makeMeal(
            id: 2,
            status: MealStatus.queued,
            photoPath: '/missing/2.jpg',
            userNote: '',
          ),
          // 3: processing with missing photo and empty note -> error
          makeMeal(
            id: 3,
            status: MealStatus.processing,
            photoPath: '/missing/3.jpg',
            userNote: '',
          ),
          // 4: processing with missing photo but has note -> queued
          makeMeal(
            id: 4,
            status: MealStatus.processing,
            photoPath: '/missing/4.jpg',
            userNote: 'Frango com arroz',
          ),
          // 5: processing with existing photo and empty note -> queued, keeps photoPath
          makeMeal(
            id: 5,
            status: MealStatus.processing,
            photoPath: '/present/5.jpg',
            userNote: '',
          ),
        ],
        mealComponents: const [],
        weightEntries: const [],
        goals: const [],
        dailySummaries: const [],
        xpEvents: const [],
        products: const [],
        waterLogs: const [],
        mealPlans: const [],
        mealComponentLinks: const [],
      );

      final result = await restoreBackup(
        backup,
        fileExists: (p) => p == '/present/5.jpg',
      );

      expect(result.clearedPhotoCount, 4);
      expect(result.erroredMealsCount, 2);
      expect(result.requeuedMealsCount, 2);

      final m1 = (await db.isar.meals.get(1))!;
      expect(m1.photoPath, isNull);
      expect(m1.status, MealStatus.done);

      final m2 = (await db.isar.meals.get(2))!;
      expect(m2.photoPath, isNull);
      expect(m2.status, MealStatus.error);

      final m3 = (await db.isar.meals.get(3))!;
      expect(m3.photoPath, isNull);
      expect(m3.status, MealStatus.error);

      final m4 = (await db.isar.meals.get(4))!;
      expect(m4.photoPath, isNull);
      expect(m4.status, MealStatus.queued);

      final m5 = (await db.isar.meals.get(5))!;
      expect(m5.photoPath, '/present/5.jpg');
      expect(m5.status, MealStatus.queued);
    },
  );

  test(
    'QueueProcessor pauseAndDrain discards in-flight HTTP response and resume restarts queue',
    () async {
      final firstCallStarted = Completer<void>();
      final firstCallGate = Completer<GeminiResult>();
      final secondCallDone = Completer<void>();
      var callCount = 0;

      final processor = QueueProcessor.forTest(
        isarProvider: () => db.isar,
        apiKeyLoader: () async => 'test-key',
        interCallDelay: Duration.zero,
        mealEstimator:
            ({
              required String? apiKey,
              required String? photoPath,
              List<String> photoPaths = const [],
              required String userNote,
              required int retryCount,
            }) async {
              callCount++;
              if (callCount == 1) {
                firstCallStarted.complete();
                return firstCallGate.future;
              }
              const res = GeminiResult(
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
                mealName: 'Processada após resume',
                mealSummary: 'Resumo',
                mealEmoji: '🍽️',
                assumptions: [],
                scaleReferenceFound: false,
                components: [],
                rawJson: '{}',
              );
              if (!secondCallDone.isCompleted) secondCallDone.complete();
              return res;
            },
      );
      addTearDown(processor.stop);

      final now = DateTime(2026, 12, 28, 13, 0);
      await db.isar.writeTxn(() async {
        await db.isar.meals.put(
          Meal()
            ..id = 1
            ..capturedAt = now
            ..source = MealSource.aiPhoto
            ..status = MealStatus.queued
            ..userNote = 'Refeição pré-restore'
            ..createdAt = now
            ..updatedAt = now,
        );
      });

      processor.start();
      await firstCallStarted.future;

      // Pause while Gemini request #1 is in flight
      final drainFuture = processor.pauseAndDrain();
      expect(processor.isPaused, isTrue);

      // Release delayed response while paused
      firstCallGate.complete(
        const GeminiResult(
          kcalMin: 900,
          kcalMax: 999,
          kcalPoint: 950,
          proteinMin: 50,
          proteinMax: 60,
          proteinPoint: 55,
          carbMin: 80,
          carbMax: 90,
          carbPoint: 85,
          fatMin: 20,
          fatMax: 30,
          fatPoint: 25,
          aiConfidence: 'high',
          mealName: 'NÃO DEVE SOBRESCREVER',
          mealSummary: 'Resumo',
          mealEmoji: '🍔',
          assumptions: [],
          scaleReferenceFound: false,
          components: [],
          rawJson: '{}',
        ),
      );

      await drainFuture;
      expect(processor.isRunning, isFalse);

      // Meal #1 must NOT have been overwritten by the discarded response
      final meal1AfterDrain = (await db.isar.meals.get(1))!;
      expect(meal1AfterDrain.status, isNot(MealStatus.done));
      expect(meal1AfterDrain.userNote, 'Refeição pré-restore');
      expect(meal1AfterDrain.kcalPoint, 0);

      // Simulate restored database containing a queued meal while paused
      await db.isar.writeTxn(() async {
        await db.isar.clear();
        await db.isar.meals.put(
          Meal()
            ..id = 2
            ..capturedAt = now
            ..source = MealSource.aiPhoto
            ..status = MealStatus.queued
            ..userNote = 'Refeição restaurada'
            ..createdAt = now
            ..updatedAt = now,
        );
      });

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(callCount, 1); // still paused — must not start processing

      // Resume -> picks up meal #2 and finishes it
      processor.resume();
      await secondCallDone.future;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final meal2AfterResume = (await db.isar.meals.get(2))!;
      expect(meal2AfterResume.status, MealStatus.done);
      expect(meal2AfterResume.kcalPoint, 450);
      expect(meal2AfterResume.userNote, 'Processada após resume');
    },
  );

  test(
    'invalidateAllAppProvidersInContainer refreshes cached provider values after restore',
    () async {
      final fixedDay = DateTime(2026, 12, 28, 12, 0);
      final container = ProviderContainer(
        overrides: [clockProvider.overrideWithValue(() => fixedDay)],
      );
      addTearDown(container.dispose);

      // Read initial empty state
      expect(await container.read(activeGoalProvider.future), isNull);
      expect(await container.read(weightHistoryProvider.future), isEmpty);
      expect(await container.read(totalXpProvider.future), 0);
      expect(await container.read(todayWaterMlProvider.future), 0);
      expect(await container.read(activePlanRecordProvider.future), isNull);

      // Build backup from seeded DB, then clear & restore
      await _seedAllNineCollections(db.isar);
      final raw = await BackupService().buildBackupJson();
      final parsed = parseAndValidateBackup(raw).backup!;

      await restoreBackup(parsed, fileExists: (_) => true);
      invalidateAllAppProvidersInContainer(container);

      expect((await container.read(activeGoalProvider.future))?.id, 401);
      expect(await container.read(weightHistoryProvider.future), hasLength(1));
      expect(await container.read(totalXpProvider.future), 20);
      expect(await container.read(todayWaterMlProvider.future), 500);
      expect((await container.read(activePlanRecordProvider.future))?.id, 102);
      expect(
        (await container.read(latestShoppingListProvider.future))?.id,
        901,
      );
      final restoredPlanConfig = await container.read(
        planReminderConfigProvider.future,
      );
      expect(restoredPlanConfig.masterEnabled, isTrue);
      expect(restoredPlanConfig.leadMinutes, 15);
      expect(restoredPlanConfig.isSlotEnabled('jantar'), isFalse);

      final restoredWater = await container.read(
        waterReminderSettingProvider.future,
      );
      expect(restoredWater.enabled, isTrue);
      expect(restoredWater.intervalMinutes, 60);
    },
  );
}
