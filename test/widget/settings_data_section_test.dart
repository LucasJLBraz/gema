import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';
import 'package:share_plus/share_plus.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/export/backup_service.dart';
import 'package:gema/core/export/data_export_service.dart';
import 'package:gema/features/goals/models/goal.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/reminders/models/reminder_settings.dart';
import 'package:gema/features/reminders/providers/reminder_provider.dart';
import 'package:gema/features/settings/settings_screen.dart';
import 'package:gema/features/weight/models/weight_entry.dart';

import '../helpers/isar_test_helper.dart';

void main() {
  late Directory isarDir;
  late Directory exportDir;

  setUpAll(() async {
    await ensureIsarCoreInitialized();
  });

  setUp(() async {
    isarDir = await openTestIsar(prefix: 'gema_settings_data_isar_');
    exportDir = await Directory.systemTemp.createTemp(
      'gema_settings_data_export_',
    );
  });

  tearDown(() async {
    await closeTestIsar(isarDir);
    if (await exportDir.exists()) {
      await exportDir.delete(recursive: true);
    }
  });

  List<Override> syncIsarOverrides() => [
    activeGoalProvider.overrideWith(
      (ref) async =>
          db.isar.goals.where().sortByEffectiveFromDesc().findFirstSync(),
    ),
    activePlanRecordProvider.overrideWith(
      (ref) => Stream.value(
        db.isar.mealPlans.filter().isActiveEqualTo(true).findFirstSync(),
      ),
    ),
    planReminderConfigProvider.overrideWith(
      (ref) => Stream.value(PlanReminderConfig.empty),
    ),
    waterReminderSettingProvider.overrideWith(
      (ref) => Stream.value(WaterReminderSetting()),
    ),
  ];

  /// Alternates between the real VM event loop (so Isar FFI ReceivePorts
  /// complete) and FakeAsync frames (so widget microtasks and setState run).
  Future<void> pumpUntil(
    WidgetTester tester,
    bool Function() condition, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('Condition not met within $timeout');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  Future<void> scrollToDataSection(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Settings DADOS section exports CSV and shows health-data warning before backup',
    (tester) async {
      final now = DateTime(2026, 12, 28, 14, 30);
      await tester.runAsync(() async {
        await db.isar.writeTxn(() async {
          await db.isar.meals.put(
            Meal()
              ..capturedAt = now
              ..source = MealSource.manual
              ..status = MealStatus.done
              ..kcalPoint = 410
              ..userNote = 'Arroz, "feijão"\ne ovo'
              ..createdAt = now
              ..updatedAt = now,
          );
          await db.isar.weightEntrys.put(
            WeightEntry()
              ..measuredOn = DateTime(2026, 12, 28)
              ..weightKg = 80.2,
          );
        });
      });

      final sharedCsvFiles = <XFile>[];
      final sharedBackupFiles = <XFile>[];

      final csvService = DataExportService(
        tempDirectoryProvider: () async => exportDir,
        clock: () => now,
        shareFiles: (files, _) async => sharedCsvFiles.addAll(files),
      );
      final backupService = BackupService(
        tempDirectoryProvider: () async => exportDir,
        clock: () => now,
        shareFiles: (files, _) async => sharedBackupFiles.addAll(files),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: syncIsarOverrides(),
          child: MaterialApp(
            home: SettingsScreen(
              dataExportService: csvService,
              backupService: backupService,
              apiKeyLoader: () async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await scrollToDataSection(tester, find.text('Restaurar backup'));

      expect(find.text('DADOS'), findsOneWidget);
      expect(find.text('Exportar CSV'), findsOneWidget);
      expect(find.text('Fazer backup'), findsOneWidget);
      expect(find.text('Restaurar backup'), findsOneWidget);

      // 1. Tap Exportar CSV
      await tester.tap(find.text('Exportar CSV'));
      await tester.pump();
      await pumpUntil(tester, () => sharedCsvFiles.length == 2);

      final mealsCsvContent = File(
        sharedCsvFiles.first.path,
      ).readAsStringSync();
      expect(mealsCsvContent, contains('"Arroz, ""feijão""\ne ovo"'));

      // 2. Tap Fazer backup -> shows warning dialog about health data, Gemini key, photos
      await tester.tap(find.text('Fazer backup'));
      await tester.pumpAndSettle();

      expect(find.textContaining('dados de saúde'), findsOneWidget);
      expect(find.textContaining('chave Gemini'), findsOneWidget);
      expect(find.textContaining('foto'), findsOneWidget);

      // Cancel does not export
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(sharedBackupFiles, isEmpty);

      // Confirm exports backup JSON
      await tester.tap(find.text('Fazer backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pump();
      await pumpUntil(tester, () => sharedBackupFiles.length == 1);

      expect(
        sharedBackupFiles.single.path.endsWith(
          'gema_backup_20261228-1430.json',
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'Settings Restaurar backup previews counts, supports backup-before, rejects future version, and restores',
    (tester) async {
      final now = DateTime(2026, 12, 28, 19, 30);

      // Generate a valid backup JSON containing 2 meals, 1 weight, 1 plan
      late final String validBackupJson;
      await tester.runAsync(() async {
        final planJson = File(
          'test/fixtures/meal_plan_sample.json',
        ).readAsStringSync();
        await db.isar.writeTxn(() async {
          await db.isar.meals.putAll([
            Meal()
              ..id = 1
              ..capturedAt = now
              ..source = MealSource.manual
              ..status = MealStatus.done
              ..kcalPoint = 350
              ..userNote = 'Refeição restaurada 1'
              ..createdAt = now
              ..updatedAt = now,
            Meal()
              ..id = 2
              ..capturedAt = now.add(const Duration(hours: 2))
              ..source = MealSource.manual
              ..status = MealStatus.done
              ..kcalPoint = 500
              ..userNote = 'Refeição restaurada 2'
              ..createdAt = now
              ..updatedAt = now,
          ]);
          await db.isar.weightEntrys.put(
            WeightEntry()
              ..id = 1
              ..measuredOn = DateTime(2026, 12, 28)
              ..weightKg = 77.5,
          );
          await db.isar.mealPlans.put(
            MealPlan()
              ..id = 1
              ..planId = 'exemplo'
              ..revision = 1
              ..name = 'Plano Restaurado'
              ..schemaVersion = 1
              ..sourceJson = planJson
              ..importedAt = now
              ..isActive = true,
          );
        });
        validBackupJson = await BackupService().buildBackupJson(now: now);

        // Reset DB to a different state before opening Settings
        await db.isar.writeTxn(() async {
          await db.isar.clear();
          await db.isar.meals.put(
            Meal()
              ..id = 99
              ..capturedAt = now
              ..source = MealSource.manual
              ..status = MealStatus.done
              ..kcalPoint = 111
              ..userNote = 'Antiga'
              ..createdAt = now
              ..updatedAt = now,
          );
        });
      });

      final futureVersionJson = jsonEncode({
        'format': gemaBackupFormat,
        'backup_version': 99,
        'exported_at': now.toIso8601String(),
        'app_version': '9.0.0+1',
        'collections': <String, dynamic>{},
        'links': <String, dynamic>{},
      });

      var nextPickedJson = futureVersionJson;
      var backupBeforeCalls = 0;

      final backupService = BackupService(
        tempDirectoryProvider: () async => exportDir,
        clock: () => now,
        shareFiles: (_, _) async => backupBeforeCalls++,
        fileExists: (_) => false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: syncIsarOverrides(),
          child: MaterialApp(
            home: SettingsScreen(
              backupService: backupService,
              pickBackupFile: () async => nextPickedJson,
              apiKeyLoader: () async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await scrollToDataSection(tester, find.text('Restaurar backup'));
      await tester.tap(find.text('Restaurar backup'));
      await tester.pumpAndSettle();

      // First try future version -> rejected with "Atualize o app", no Restaurar button
      await tester.tap(find.text('Escolher arquivo'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Atualize o app'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Restaurar'), findsNothing);

      // Now pick valid backup -> shows preview, warning, "Fazer backup antes", and "Restaurar"
      nextPickedJson = validBackupJson;
      await tester.tap(find.text('Escolher arquivo'));
      await tester.pumpAndSettle();

      expect(find.textContaining('28/12/2026'), findsOneWidget);
      expect(find.text('2 refeições'), findsOneWidget);
      expect(find.text('1 peso'), findsOneWidget);
      expect(find.text('1 plano'), findsOneWidget);
      expect(find.text('Isto substitui todos os dados atuais'), findsOneWidget);

      // Tap "Fazer backup antes"
      await tester.scrollUntilVisible(
        find.text('Fazer backup antes'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Fazer backup antes'), findsOneWidget);
      await tester.tap(find.text('Fazer backup antes'));
      await tester.pump();
      await pumpUntil(tester, () => backupBeforeCalls == 1);

      expect(
        find.text('Backup dos dados atuais gerado com sucesso.'),
        findsOneWidget,
      );

      // Tap "Restaurar"
      final restoreBtn = find.widgetWithText(ElevatedButton, 'Restaurar');
      await tester.scrollUntilVisible(
        restoreBtn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(restoreBtn);
      await tester.pumpAndSettle();
      expect(restoreBtn, findsOneWidget);
      await tester.tap(restoreBtn);
      await tester.pump();
      await pumpUntil(
        tester,
        () => find.text('Backup restaurado com sucesso.').evaluate().isNotEmpty,
      );

      // Plan settings card refreshed via invalidated activePlanRecordProvider
      await tester.scrollUntilVisible(
        find.text('Plano Restaurado'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Plano Restaurado'), findsOneWidget);

      // Verify Isar now has the restored data and not the old record
      final mealsAfter = await tester.runAsync<List<Meal>>(() async {
        final list = await db.isar.meals.where().findAll();
        list.sort((a, b) => a.id.compareTo(b.id));
        return list;
      });
      expect(mealsAfter!.map((m) => m.id).toList(), [1, 2]);
      expect(mealsAfter.map((m) => m.userNote).toList(), [
        'Refeição restaurada 1',
        'Refeição restaurada 2',
      ]);
    },
  );
}
