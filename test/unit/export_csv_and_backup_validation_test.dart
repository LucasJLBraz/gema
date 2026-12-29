import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/db/database.dart';
import 'package:gema/core/export/backup_service.dart';
import 'package:gema/core/export/data_export_service.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/weight/models/weight_entry.dart';

Map<String, dynamic> _emptyValidBackupMap() => {
  'format': gemaBackupFormat,
  'backup_version': gemaBackupVersion,
  'exported_at': DateTime(2026, 12, 28, 19, 30).toIso8601String(),
  'app_version': gemaAppVersion,
  'collections': {
    for (final name in supportedBackupCollectionNames) name: <dynamic>[],
  },
  'links': {'meal_components_to_meal': <dynamic>[]},
};

void main() {
  group('CSV RFC 4180 escaping & builders', () {
    test('escapeCsvField handles plain text, commas, quotes, LF and CRLF', () {
      expect(escapeCsvField('Arroz e feijao'), 'Arroz e feijao');
      expect(escapeCsvField('Arroz, feijão'), '"Arroz, feijão"');
      expect(
        escapeCsvField('Frango "grelhado" 150g'),
        '"Frango ""grelhado"" 150g"',
      );
      expect(escapeCsvField('Linha 1\nLinha 2'), '"Linha 1\nLinha 2"');
      expect(escapeCsvField('Linha 1\r\nLinha 2'), '"Linha 1\r\nLinha 2"');
      expect(
        escapeCsvField('Item "A", linha 1\r\nItem "B", linha 2'),
        '"Item ""A"", linha 1\r\nItem ""B"", linha 2"',
      );
    });

    test('buildMealsCsv leaves out unconfirmed plan suggestions', () {
      final now = DateTime(2026, 12, 28, 12);
      final suggestion = Meal()
        ..capturedAt = now
        ..source = MealSource.aiPhoto
        ..status = MealStatus.provisional
        ..planSelectionJson = '{}'
        ..createdAt = now
        ..updatedAt = now;

      expect(buildMealsCsv([suggestion]).trim().split('\n'), hasLength(1));
    });

    test(
      'buildMealsCsv escapes commas, quotes and newlines in notes properly',
      () {
        final dt = DateTime(2026, 12, 28, 12, 5);
        final meal = Meal()
          ..capturedAt = dt
          ..source = MealSource.plan
          ..status = MealStatus.done
          ..kcalPoint = 520
          ..proteinPoint = 42
          ..carbPoint = 55
          ..fatPoint = 14
          ..userNote = 'Prato "executivo", arroz\nfeijão\r\ne salada'
          ..createdAt = dt
          ..updatedAt = dt;

        final csv = buildMealsCsv([meal]);
        expect(
          csv,
          'data,hora,fonte,kcal,proteina_g,carb_g,gordura_g,nota\n'
          '2026-12-28,12:05,plan,520,42,55,14,"Prato ""executivo"", arroz\nfeijão\r\ne salada"\n',
        );
      },
    );

    test('buildWeightsCsv formats entries with optional bodyFatPct', () {
      final w1 = WeightEntry()
        ..measuredOn = DateTime(2026, 12, 27)
        ..weightKg = 81.4
        ..bodyFatPct = 17.5
        ..bodyFatWatchPct = 18.0
        ..bodyFatScalePct = 17.0;
      final w2 = WeightEntry()
        ..measuredOn = DateTime(2026, 12, 28)
        ..weightKg = 81.1;

      final csv = buildWeightsCsv([w1, w2]);
      expect(
        csv,
        'data,peso_kg,gordura_corporal_pct,'
        'gordura_relogio_pct,gordura_balanca_pct\n'
        '2026-12-27,81.4,17.5,18.0,17.0\n'
        '2026-12-28,81.1,,,\n',
      );
    });
  });

  group('Backup completeness & filename', () {
    test(
      'supportedBackupCollectionNames matches every schema in gemaSchemas',
      () {
        final schemaNames = gemaSchemas.map((s) => s.name).toSet();
        expect(supportedBackupCollectionNames, equals(schemaNames));
      },
    );

    test('buildBackupFileName follows gema_backup_<AAAAMMDD-HHmm>.json', () {
      expect(
        buildBackupFileName(DateTime(2026, 1, 5, 8, 7)),
        'gema_backup_20260105-0807.json',
      );
      expect(
        buildBackupFileName(DateTime(2026, 12, 28, 19, 45)),
        'gema_backup_20261228-1945.json',
      );
    });
  });

  group('parseAndValidateBackup', () {
    test('accepts valid empty backup and extracts preview', () {
      final map = _emptyValidBackupMap();
      final result = parseAndValidateBackup(jsonEncode(map));

      expect(result.isValid, isTrue);
      expect(result.errors, isEmpty);
      expect(result.backup!.preview.mealCount, 0);
      expect(result.backup!.preview.weightCount, 0);
      expect(result.backup!.preview.planCount, 0);
      expect(result.backup!.preview.exportedAt, DateTime(2026, 12, 28, 19, 30));
    });

    test('imports weight entries with and without device body fat', () {
      final map = _emptyValidBackupMap();
      (map['collections'] as Map<String, dynamic>)['WeightEntry'] = [
        {'id': 1, 'measuredOn': '2026-12-27T00:00:00.000', 'weightKg': 80},
        {
          'id': 2,
          'measuredOn': '2026-12-28T00:00:00.000',
          'weightKg': 80,
          'bodyFatPct': 21,
          'bodyFatWatchPct': 22,
          'bodyFatScalePct': 20,
        },
      ];

      final entries = parseAndValidateBackup(
        jsonEncode(map),
      ).backup!.weightEntries;

      expect(entries.first.bodyFatWatchPct, isNull);
      expect(entries.first.bodyFatScalePct, isNull);
      expect(entries.last.bodyFatWatchPct, 22);
      expect(entries.last.bodyFatScalePct, 20);
    });

    test('rejects backup_version > 1 asking to update the app', () {
      final map = _emptyValidBackupMap()..['backup_version'] = 2;
      final result = parseAndValidateBackup(jsonEncode(map));

      expect(result.isValid, isFalse);
      expect(result.backup, isNull);
      expect(
        result.errors.join('\n').toLowerCase(),
        contains('atualize o app'),
      );
    });

    test('rejects malformed JSON and wrong format', () {
      final badSyntax = parseAndValidateBackup('{nao-e-json');
      expect(badSyntax.isValid, isFalse);
      expect(badSyntax.errors, isNotEmpty);

      final wrongFormat = _emptyValidBackupMap()..['format'] = 'outro.formato';
      final resFormat = parseAndValidateBackup(jsonEncode(wrongFormat));
      expect(resFormat.isValid, isFalse);
      expect(resFormat.errors.join('\n'), contains('format'));
    });

    test('rejects broken links and invalid enum/date fields', () {
      final map = _emptyValidBackupMap();
      final collections = map['collections'] as Map<String, dynamic>;
      collections['Meal'] = [
        {
          'id': 1,
          'capturedAt': 'data-invalida',
          'userNote': 'Teste',
          'source': 'fonte_inexistente',
          'status': 'done',
          'kcalMin': 100,
          'kcalMax': 100,
          'kcalPoint': 100,
          'carbMin': 10,
          'carbMax': 10,
          'carbPoint': 10,
          'proteinMin': 10,
          'proteinMax': 10,
          'proteinPoint': 10,
          'fatMin': 5,
          'fatMax': 5,
          'fatPoint': 5,
          'retryCount': 0,
          'userEditedKcal': false,
          'createdAt': '2026-12-28T10:00:00.000',
          'updatedAt': '2026-12-28T10:00:00.000',
        },
      ];
      (map['links'] as Map<String, dynamic>)['meal_components_to_meal'] = [
        {'component_id': 999, 'meal_id': 888},
      ];

      final result = parseAndValidateBackup(jsonEncode(map));
      expect(result.isValid, isFalse);
      final joined = result.errors.join('\n');
      expect(joined, contains('capturedAt'));
      expect(joined, contains('source'));
      expect(joined, contains('MealComponent id 999'));
    });

    test('rejects missing collection and multiple active plans', () {
      final map = _emptyValidBackupMap();
      final collections = map['collections'] as Map<String, dynamic>;
      collections.remove('WaterLog');
      collections['MealPlan'] = [
        {
          'id': 1,
          'planId': 'plano-a',
          'revision': 1,
          'name': 'Plano A',
          'schemaVersion': 1,
          'sourceJson': '{}',
          'importedAt': '2026-12-28T08:00:00.000',
          'isActive': true,
        },
        {
          'id': 2,
          'planId': 'plano-b',
          'revision': 1,
          'name': 'Plano B',
          'schemaVersion': 1,
          'sourceJson': '{}',
          'importedAt': '2026-12-28T09:00:00.000',
          'isActive': true,
        },
      ];

      final result = parseAndValidateBackup(jsonEncode(map));
      expect(result.isValid, isFalse);
      final joined = result.errors.join('\n');
      expect(joined, contains('collections.WaterLog'));
      expect(joined, contains('mais de um plano marcado como ativo'));
    });

    test(
      'accepts legacy v1 backup missing ShoppingList and reminder keys as empty lists',
      () {
        final map = _emptyValidBackupMap();
        final collections = map['collections'] as Map<String, dynamic>;
        collections.remove('ShoppingList');
        collections.remove('PlanReminderSetting');
        collections.remove('WaterReminderSetting');

        final result = parseAndValidateBackup(jsonEncode(map));
        expect(result.isValid, isTrue);
        expect(result.backup!.shoppingLists, isEmpty);
        expect(result.backup!.planReminderSettings, isEmpty);
        expect(result.backup!.waterReminderSettings, isEmpty);
      },
    );

    test('validates PlanReminderSetting and WaterReminderSetting fields', () {
      final map = _emptyValidBackupMap();
      final collections = map['collections'] as Map<String, dynamic>;
      collections['PlanReminderSetting'] = [
        {'id': 1, 'slotId': '__global__', 'enabled': true, 'leadMinutes': -5},
        {'id': 2, 'slotId': 'cafe', 'enabled': true, 'leadMinutes': 0},
        {'id': 3, 'slotId': 'cafe', 'enabled': false, 'leadMinutes': 0},
      ];
      collections['WaterReminderSetting'] = [
        {
          'id': 1,
          'enabled': true,
          'intervalMinutes': 0,
          'startHour': 25,
          'startMinute': 0,
          'endHour': 21,
          'endMinute': 70,
          'dailyGoalMl': -100,
        },
      ];

      final result = parseAndValidateBackup(jsonEncode(map));
      expect(result.isValid, isFalse);
      final joined = result.errors.join('\n');
      expect(joined, contains('leadMinutes'));
      expect(joined, contains('slotId duplicado'));
      expect(joined, contains('intervalMinutes'));
      expect(joined, contains('startHour'));
      expect(joined, contains('endMinute'));
      expect(joined, contains('dailyGoalMl'));
    });

    test('reads the new reminder fields and accepts backups without them', () {
      Map<String, dynamic> water(Map<String, dynamic> extra) => {
        'id': 1,
        'enabled': true,
        'intervalMinutes': 120,
        'startHour': 9,
        'startMinute': 0,
        'endHour': 21,
        'endMinute': 0,
        'dailyGoalMl': 2500,
        ...extra,
      };
      BackupParseResult parse(
        Map<String, dynamic> plan,
        Map<String, dynamic> extra,
      ) {
        final map = _emptyValidBackupMap();
        final collections = map['collections'] as Map<String, dynamic>;
        collections['PlanReminderSetting'] = [
          {
            'id': 1,
            'slotId': 'cafe',
            'enabled': true,
            'leadMinutes': 0,
            ...plan,
          },
        ];
        collections['WaterReminderSetting'] = [water(extra)];
        return parseAndValidateBackup(jsonEncode(map));
      }

      final old = parse(const {}, const {}).backup!;
      expect(old.planReminderSettings.single.customTimeMinutes, isNull);
      expect(old.planReminderSettings.single.leadMinutesList, isNull);
      expect(old.waterReminderSettings.single.beforeMeals, isFalse);
      expect(old.waterReminderSettings.single.bottleMl, isNull);

      final full = parse(
        {
          'customTimeMinutes': 750,
          'leadMinutesList': [0, 30],
        },
        {
          'beforeMeals': true,
          'mealLeadMinutes': 45,
          'mealMl': 2137,
          'wakeMinutes': 420,
          'bottleMl': 2137,
        },
      ).backup!;
      expect(full.planReminderSettings.single.customTimeMinutes, 750);
      expect(full.planReminderSettings.single.leadMinutesList, [0, 30]);
      final setting = full.waterReminderSettings.single;
      expect(setting.beforeMeals, isTrue);
      expect(setting.mealLeadMinutes, 45);
      expect(setting.mealMl, 2137);
      expect(setting.wakeMinutes, 420);
      expect(setting.bottleMl, 2137);

      final bad = parse(
        {
          'customTimeMinutes': 1440,
          'leadMinutesList': [7],
        },
        {'mealMl': 0, 'wakeMinutes': -1, 'bottleMl': 3001},
      );
      expect(bad.isValid, isFalse);
      final joined = bad.errors.join('\n');
      for (final field in [
        'customTimeMinutes',
        'leadMinutesList',
        'mealMl',
        'wakeMinutes',
        'bottleMl',
      ]) {
        expect(joined, contains(field));
      }
    });

    test('validates ShoppingList embedded items fields', () {
      final map = _emptyValidBackupMap();
      (map['collections'] as Map<String, dynamic>)['ShoppingList'] = [
        {
          'id': 1,
          'createdAt': '2026-12-28T18:00:00.000',
          'startsOn': '2026-12-29T00:00:00.000',
          'days': 7,
          'planRef': 'exemplo@1',
          'configJson': '{}',
          'items': [
            {
              'foodId': 'pao',
              'name': 'Pão francês',
              'aisle': 'padaria',
              'grams': 350,
              'quantity': 7,
              'unit': 'unidade',
              'adLibitum': 'invalido',
              'checked': false,
            },
          ],
        },
      ];

      final result = parseAndValidateBackup(jsonEncode(map));
      expect(result.isValid, isFalse);
      expect(result.errors.join('\n'), contains('adLibitum'));
    });
  });
}
