import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/gamification/models/xp_event.dart';
import '../../features/gamification/providers/xp_provider.dart';
import '../../features/goals/models/goal.dart';
import '../../features/goals/providers/goal_provider.dart';
import '../../features/meals/models/meal.dart';
import '../../features/meals/providers/meal_provider.dart';
import '../../features/meals/providers/recurring_meal_suggestions_provider.dart';
import '../../features/meals/services/queue_processor.dart';
import '../../features/plan/models/meal_plan.dart';
import '../../features/plan/models/shopping_list.dart';
import '../../features/plan/providers/plan_provider.dart';
import '../../features/plan/providers/shopping_list_provider.dart';
import '../../features/products/models/product.dart';
import '../../features/reminders/logic/reminder_scheduler_logic.dart';
import '../../features/reminders/models/reminder_settings.dart';
import '../../features/reminders/providers/reminder_provider.dart';
import '../../features/summary/models/daily_summary.dart';
import '../../features/water/models/water_log.dart';
import '../../features/water/providers/water_provider.dart';
import '../../features/weight/models/weight_entry.dart';
import '../../features/weight/providers/weight_provider.dart';
import '../db/database.dart';
import '../notifications/notification_service.dart';

/// Aligned with `version` in `pubspec.yaml`.
const String gemaAppVersion = '1.3.0+4';

const String gemaBackupFormat = 'gema.backup';
const int gemaBackupVersion = 1;
const int maxBackupJsonBytes = 50 * 1024 * 1024;

/// Exact Isar collection names covered by backup and restore.
///
/// Kept in sync with `gemaSchemas` (`lib/core/db/database.dart`) and verified
/// automatically by the backup completeness test.
const Set<String> supportedBackupCollectionNames = {
  'Meal',
  'MealComponent',
  'WeightEntry',
  'Goal',
  'DailySummary',
  'XpEvent',
  'Product',
  'WaterLog',
  'MealPlan',
  'ShoppingList',
  'PlanReminderSetting',
  'WaterReminderSetting',
};

/// Collections added after backup_version 1 initial release; absent keys in
/// older v1 backups are treated as empty lists for backwards compatibility.
const Set<String> _optionalLegacyV1Collections = {
  'ShoppingList',
  'PlanReminderSetting',
  'WaterReminderSetting',
};

const String _mealComponentsLinkKey = 'meal_components_to_meal';

class MealComponentLink {
  const MealComponentLink({required this.componentId, required this.mealId});

  final int componentId;
  final int mealId;
}

class BackupPreview {
  const BackupPreview({
    required this.exportedAt,
    required this.appVersion,
    required this.mealCount,
    required this.weightCount,
    required this.planCount,
  });

  final DateTime exportedAt;
  final String appVersion;
  final int mealCount;
  final int weightCount;
  final int planCount;
}

class ParsedBackup {
  const ParsedBackup({
    required this.backupVersion,
    required this.exportedAt,
    required this.appVersion,
    required this.meals,
    required this.mealComponents,
    required this.weightEntries,
    required this.goals,
    required this.dailySummaries,
    required this.xpEvents,
    required this.products,
    required this.waterLogs,
    required this.mealPlans,
    this.shoppingLists = const [],
    this.planReminderSettings = const [],
    this.waterReminderSettings = const [],
    required this.mealComponentLinks,
  });

  final int backupVersion;
  final DateTime exportedAt;
  final String appVersion;
  final List<Meal> meals;
  final List<MealComponent> mealComponents;
  final List<WeightEntry> weightEntries;
  final List<Goal> goals;
  final List<DailySummary> dailySummaries;
  final List<XpEvent> xpEvents;
  final List<Product> products;
  final List<WaterLog> waterLogs;
  final List<MealPlan> mealPlans;
  final List<ShoppingList> shoppingLists;
  final List<PlanReminderSetting> planReminderSettings;
  final List<WaterReminderSetting> waterReminderSettings;
  final List<MealComponentLink> mealComponentLinks;

  BackupPreview get preview => BackupPreview(
    exportedAt: exportedAt,
    appVersion: appVersion,
    mealCount: meals.length,
    weightCount: weightEntries.length,
    planCount: mealPlans.length,
  );
}

class BackupParseResult {
  const BackupParseResult({this.backup, this.errors = const []});

  final ParsedBackup? backup;
  final List<String> errors;

  bool get isValid => backup != null && errors.isEmpty;
}

class RestoreResult {
  const RestoreResult({
    required this.preview,
    required this.clearedPhotoCount,
    required this.erroredMealsCount,
    required this.requeuedMealsCount,
  });

  final BackupPreview preview;
  final int clearedPhotoCount;
  final int erroredMealsCount;
  final int requeuedMealsCount;
}

/// Builds the canonical backup filename `gema_backup_<AAAAMMDD-HHmm>.json`.
String buildBackupFileName(DateTime now) {
  String pad2(int n) => n.toString().padLeft(2, '0');
  final tag =
      '${now.year}${pad2(now.month)}${pad2(now.day)}-${pad2(now.hour)}${pad2(now.minute)}';
  return 'gema_backup_$tag.json';
}

/// Invalidates all database-backed Riverpod providers after a backup restore.
void invalidateAllAppProviders(WidgetRef ref) {
  _invalidateAll(ref.invalidate);
}

/// Container overload of [invalidateAllAppProviders] for headless/test callers.
void invalidateAllAppProvidersInContainer(ProviderContainer container) {
  _invalidateAll(container.invalidate);
}

void _invalidateAll(void Function(ProviderOrFamily provider) invalidate) {
  invalidate(activeGoalProvider);
  invalidate(goalNotifierProvider);
  invalidate(weightHistoryProvider);
  invalidate(smoothedWeightsProvider);
  invalidate(weightNotifierProvider);
  invalidate(totalXpProvider);
  invalidate(xpLevelProvider);
  invalidate(xpNotifierProvider);
  invalidate(todayWaterMlProvider);
  invalidate(mealQueueNotifierProvider);
  invalidate(todayMealsProvider);
  invalidate(mealsForDayProvider);
  invalidate(mealByIdProvider);
  invalidate(recurringMealSuggestionsProvider);
  invalidate(activePlanRecordProvider);
  invalidate(activePlanBaseDocProvider);
  invalidate(activePlanDocProvider);
  invalidate(planHistoryProvider);
  invalidate(planHistoricalMealsProvider);
  invalidate(todayPlanSlotsProvider);
  invalidate(homeHighlightSlotProvider);
  invalidate(planNotifierProvider);
  invalidate(latestShoppingListProvider);
  invalidate(shoppingListNotifierProvider);
  invalidate(planReminderConfigProvider);
  invalidate(waterReminderSettingProvider);
  invalidate(reminderSettingsNotifierProvider);
}

/// Parses and validates a complete backup JSON string before touching Isar.
///
/// Accumulates descriptive Portuguese errors when invalid.
BackupParseResult parseAndValidateBackup(String rawJson) {
  if (utf8.encode(rawJson).length > maxBackupJsonBytes) {
    return const BackupParseResult(
      errors: [
        'O arquivo de backup excede o limite de 50 MB suportado pelo app.',
      ],
    );
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(rawJson);
  } on FormatException {
    return const BackupParseResult(
      errors: ['Arquivo não é um JSON válido. Verifique se está íntegro.'],
    );
  }

  if (decoded is! Map<String, dynamic>) {
    return const BackupParseResult(
      errors: ['O arquivo de backup deve conter um objeto JSON na raiz.'],
    );
  }

  final errors = <String>[];

  // 1. Format
  final format = decoded['format'];
  final validFormat = format == gemaBackupFormat;
  if (!validFormat) {
    errors.add(
      'format: formato inválido (esperado "$gemaBackupFormat", recebido "$format").',
    );
  }

  // 2. Version
  final version = decoded['backup_version'];
  if (version is! int) {
    errors.add('backup_version: deve ser um número inteiro.');
  } else if (version > gemaBackupVersion) {
    final msg =
        'Este backup usa a versão $version, mas esta versão do app suporta até a versão $gemaBackupVersion. Atualize o app para restaurar este arquivo.';
    if (validFormat) {
      return BackupParseResult(errors: [msg]);
    }
    errors.add('backup_version: $msg');
  } else if (version < 1) {
    errors.add('backup_version: deve ser maior ou igual a 1.');
  }

  // 3. Exported timestamp & app version
  final exportedAt = _readRequiredDate(decoded, 'exported_at', '', errors);
  final appVersion = _readRequiredString(decoded, 'app_version', '', errors);

  // 4. Collections
  final collectionsRaw = decoded['collections'];
  if (collectionsRaw is! Map<String, dynamic>) {
    errors.add('collections: deve ser um objeto com as coleções do backup.');
    return BackupParseResult(errors: errors);
  }

  for (final name in supportedBackupCollectionNames) {
    if (!collectionsRaw.containsKey(name)) {
      if (!_optionalLegacyV1Collections.contains(name)) {
        errors.add('collections.$name: coleção obrigatória ausente.');
      }
    } else if (collectionsRaw[name] is! List) {
      errors.add('collections.$name: deve ser uma lista.');
    }
  }

  final meals = <Meal>[];
  final mealIds = <int>{};
  final rawMeals = collectionsRaw['Meal'];
  if (rawMeals is List) {
    for (var i = 0; i < rawMeals.length; i++) {
      final path = 'collections.Meal[$i]';
      final item = rawMeals[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final meal = _parseMeal(item, path, errors);
      if (meal != null) {
        if (!mealIds.add(meal.id)) {
          errors.add('$path.id: id duplicado (${meal.id}).');
        } else {
          meals.add(meal);
        }
      }
    }
  }

  final components = <MealComponent>[];
  final componentIds = <int>{};
  final rawComponents = collectionsRaw['MealComponent'];
  if (rawComponents is List) {
    for (var i = 0; i < rawComponents.length; i++) {
      final path = 'collections.MealComponent[$i]';
      final item = rawComponents[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final comp = _parseMealComponent(item, path, errors);
      if (comp != null) {
        if (!componentIds.add(comp.id)) {
          errors.add('$path.id: id duplicado (${comp.id}).');
        } else {
          components.add(comp);
        }
      }
    }
  }

  final weights = <WeightEntry>[];
  final weightIds = <int>{};
  final weightDates = <int>{};
  final rawWeights = collectionsRaw['WeightEntry'];
  if (rawWeights is List) {
    for (var i = 0; i < rawWeights.length; i++) {
      final path = 'collections.WeightEntry[$i]';
      final item = rawWeights[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final entry = _parseWeightEntry(item, path, errors);
      if (entry != null) {
        if (!weightIds.add(entry.id)) {
          errors.add('$path.id: id duplicado (${entry.id}).');
        }
        if (!weightDates.add(entry.measuredOn.microsecondsSinceEpoch)) {
          errors.add(
            '$path.measuredOn: data duplicada (${entry.measuredOn.toIso8601String()}).',
          );
        }
        weights.add(entry);
      }
    }
  }

  final goals = <Goal>[];
  final goalIds = <int>{};
  final rawGoals = collectionsRaw['Goal'];
  if (rawGoals is List) {
    for (var i = 0; i < rawGoals.length; i++) {
      final path = 'collections.Goal[$i]';
      final item = rawGoals[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final goal = _parseGoal(item, path, errors);
      if (goal != null) {
        if (!goalIds.add(goal.id)) {
          errors.add('$path.id: id duplicado (${goal.id}).');
        } else {
          goals.add(goal);
        }
      }
    }
  }

  final summaries = <DailySummary>[];
  final summaryIds = <int>{};
  final summaryDays = <int>{};
  final rawSummaries = collectionsRaw['DailySummary'];
  if (rawSummaries is List) {
    for (var i = 0; i < rawSummaries.length; i++) {
      final path = 'collections.DailySummary[$i]';
      final item = rawSummaries[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final summary = _parseDailySummary(item, path, errors);
      if (summary != null) {
        if (!summaryIds.add(summary.id)) {
          errors.add('$path.id: id duplicado (${summary.id}).');
        }
        if (!summaryDays.add(summary.day.microsecondsSinceEpoch)) {
          errors.add(
            '$path.day: dia duplicado (${summary.day.toIso8601String()}).',
          );
        }
        summaries.add(summary);
      }
    }
  }

  final xpEvents = <XpEvent>[];
  final xpIds = <int>{};
  final rawXp = collectionsRaw['XpEvent'];
  if (rawXp is List) {
    for (var i = 0; i < rawXp.length; i++) {
      final path = 'collections.XpEvent[$i]';
      final item = rawXp[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final xp = _parseXpEvent(item, path, errors);
      if (xp != null) {
        if (!xpIds.add(xp.id)) {
          errors.add('$path.id: id duplicado (${xp.id}).');
        } else {
          xpEvents.add(xp);
        }
      }
    }
  }

  final products = <Product>[];
  final productIds = <int>{};
  final productBarcodes = <String>{};
  final rawProducts = collectionsRaw['Product'];
  if (rawProducts is List) {
    for (var i = 0; i < rawProducts.length; i++) {
      final path = 'collections.Product[$i]';
      final item = rawProducts[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final product = _parseProduct(item, path, errors);
      if (product != null) {
        if (!productIds.add(product.id)) {
          errors.add('$path.id: id duplicado (${product.id}).');
        }
        if (!productBarcodes.add(product.barcode)) {
          errors.add(
            '$path.barcode: código de barras duplicado ("${product.barcode}").',
          );
        }
        products.add(product);
      }
    }
  }

  final waterLogs = <WaterLog>[];
  final waterIds = <int>{};
  final rawWater = collectionsRaw['WaterLog'];
  if (rawWater is List) {
    for (var i = 0; i < rawWater.length; i++) {
      final path = 'collections.WaterLog[$i]';
      final item = rawWater[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final water = _parseWaterLog(item, path, errors);
      if (water != null) {
        if (!waterIds.add(water.id)) {
          errors.add('$path.id: id duplicado (${water.id}).');
        } else {
          waterLogs.add(water);
        }
      }
    }
  }

  final mealPlans = <MealPlan>[];
  final planIds = <int>{};
  final planCompositeKeys = <String>{};
  var activePlansCount = 0;
  final rawPlans = collectionsRaw['MealPlan'];
  if (rawPlans is List) {
    for (var i = 0; i < rawPlans.length; i++) {
      final path = 'collections.MealPlan[$i]';
      final item = rawPlans[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final plan = _parseMealPlan(item, path, errors);
      if (plan != null) {
        if (!planIds.add(plan.id)) {
          errors.add('$path.id: id duplicado (${plan.id}).');
        }
        final compositeKey = '${plan.planId}@${plan.revision}';
        if (!planCompositeKeys.add(compositeKey)) {
          errors.add('$path: plano duplicado ("$compositeKey").');
        }
        if (plan.isActive) activePlansCount++;
        mealPlans.add(plan);
      }
    }
  }
  if (activePlansCount > 1) {
    errors.add(
      'collections.MealPlan: mais de um plano marcado como ativo ($activePlansCount).',
    );
  }

  final shoppingLists = <ShoppingList>[];
  final shoppingListIds = <int>{};
  final rawShoppingLists = collectionsRaw['ShoppingList'];
  if (rawShoppingLists is List) {
    for (var i = 0; i < rawShoppingLists.length; i++) {
      final path = 'collections.ShoppingList[$i]';
      final item = rawShoppingLists[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final list = _parseShoppingList(item, path, errors);
      if (list != null) {
        if (!shoppingListIds.add(list.id)) {
          errors.add('$path.id: id duplicado (${list.id}).');
        } else {
          shoppingLists.add(list);
        }
      }
    }
  }

  final planReminderSettings = <PlanReminderSetting>[];
  final planReminderIds = <int>{};
  final planReminderSlotIds = <String>{};
  final rawPlanReminders = collectionsRaw['PlanReminderSetting'];
  if (rawPlanReminders is List) {
    for (var i = 0; i < rawPlanReminders.length; i++) {
      final path = 'collections.PlanReminderSetting[$i]';
      final item = rawPlanReminders[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final setting = _parsePlanReminderSetting(item, path, errors);
      if (setting != null) {
        if (!planReminderIds.add(setting.id)) {
          errors.add('$path.id: id duplicado (${setting.id}).');
        }
        if (!planReminderSlotIds.add(setting.slotId)) {
          errors.add('$path.slotId: slotId duplicado ("${setting.slotId}").');
        }
        planReminderSettings.add(setting);
      }
    }
  }

  final waterReminderSettings = <WaterReminderSetting>[];
  final waterReminderIds = <int>{};
  final rawWaterReminders = collectionsRaw['WaterReminderSetting'];
  if (rawWaterReminders is List) {
    for (var i = 0; i < rawWaterReminders.length; i++) {
      final path = 'collections.WaterReminderSetting[$i]';
      final item = rawWaterReminders[i];
      if (item is! Map<String, dynamic>) {
        errors.add('$path: deve ser um objeto.');
        continue;
      }
      final setting = _parseWaterReminderSetting(item, path, errors);
      if (setting != null) {
        if (!waterReminderIds.add(setting.id)) {
          errors.add('$path.id: id duplicado (${setting.id}).');
        } else {
          waterReminderSettings.add(setting);
        }
      }
    }
  }

  // 5. Links
  final componentLinks = <MealComponentLink>[];
  final linkedComponentIds = <int>{};
  final linksRaw = decoded['links'];
  if (linksRaw is! Map<String, dynamic>) {
    errors.add('links: deve ser um objeto com os vínculos do backup.');
  } else {
    final compLinksRaw = linksRaw[_mealComponentsLinkKey];
    if (compLinksRaw is! List) {
      errors.add('links.$_mealComponentsLinkKey: deve ser uma lista.');
    } else {
      for (var i = 0; i < compLinksRaw.length; i++) {
        final path = 'links.$_mealComponentsLinkKey[$i]';
        final item = compLinksRaw[i];
        if (item is! Map<String, dynamic>) {
          errors.add('$path: deve ser um objeto.');
          continue;
        }
        final compId = item['component_id'];
        final mealId = item['meal_id'];
        if (compId is! int) {
          errors.add('$path.component_id: deve ser um inteiro.');
          continue;
        }
        if (mealId is! int) {
          errors.add('$path.meal_id: deve ser um inteiro.');
          continue;
        }
        if (!componentIds.contains(compId)) {
          errors.add('$path: MealComponent id $compId não existe no backup.');
          continue;
        }
        if (!mealIds.contains(mealId)) {
          errors.add('$path: Meal id $mealId não existe no backup.');
          continue;
        }
        if (!linkedComponentIds.add(compId)) {
          errors.add(
            '$path: MealComponent id $compId vinculado a mais de uma refeição.',
          );
          continue;
        }
        componentLinks.add(
          MealComponentLink(componentId: compId, mealId: mealId),
        );
      }
    }
  }

  if (errors.isNotEmpty ||
      version is! int ||
      exportedAt == null ||
      appVersion == null) {
    return BackupParseResult(errors: errors);
  }

  return BackupParseResult(
    backup: ParsedBackup(
      backupVersion: version,
      exportedAt: exportedAt,
      appVersion: appVersion,
      meals: meals,
      mealComponents: components,
      weightEntries: weights,
      goals: goals,
      dailySummaries: summaries,
      xpEvents: xpEvents,
      products: products,
      waterLogs: waterLogs,
      mealPlans: mealPlans,
      shoppingLists: shoppingLists,
      planReminderSettings: planReminderSettings,
      waterReminderSettings: waterReminderSettings,
      mealComponentLinks: componentLinks,
    ),
  );
}

/// Atomically restores [backup] into Isar, pausing [QueueProcessor] around
/// the transaction and sanitizing missing photo paths and pending statuses.
Future<RestoreResult> restoreBackup(
  ParsedBackup backup, {
  Isar? targetIsar,
  QueueProcessor? queueProcessor,
  NotificationService? notificationService,
  bool Function(String path)? fileExists,
}) async {
  final db = targetIsar ?? isar;
  final qp = queueProcessor ?? QueueProcessor.instance;
  final notifications = notificationService ?? NotificationService.instance;
  final existsCheck = fileExists ?? (String path) => File(path).existsSync();

  var clearedPhotoCount = 0;
  var erroredMealsCount = 0;
  var requeuedMealsCount = 0;

  // Clone Meal objects so sanitizing never mutates the caller's ParsedBackup.
  final mealsToWrite = <Meal>[];
  for (final original in backup.meals) {
    final meal = _cloneMeal(original);

    final rawPaths = meal.allPhotoPaths;
    final survivingPaths = <String>[];
    var hadMissingPhoto = false;
    for (final p in rawPaths) {
      if (p.isEmpty) continue;
      if (existsCheck(p)) {
        survivingPaths.add(p);
      } else {
        hadMissingPhoto = true;
      }
    }
    if (hadMissingPhoto) {
      clearedPhotoCount++;
    }
    meal.photoPaths = survivingPaths;
    meal.photoPath = survivingPaths.isNotEmpty ? survivingPaths.first : null;

    if (meal.status == MealStatus.queued ||
        meal.status == MealStatus.processing) {
      if (meal.allPhotoPaths.isEmpty && meal.userNote.isEmpty) {
        meal.status = MealStatus.error;
        erroredMealsCount++;
      } else if (meal.status == MealStatus.processing) {
        meal.status = MealStatus.queued;
        requeuedMealsCount++;
      }
    }
    mealsToWrite.add(meal);
  }

  final componentsToWrite = backup.mealComponents
      .map(_cloneMealComponent)
      .toList();
  final shoppingListsToWrite = backup.shoppingLists
      .map(_cloneShoppingList)
      .toList();
  final planRemindersToWrite = backup.planReminderSettings
      .map(_clonePlanReminderSetting)
      .toList();
  final waterRemindersToWrite = backup.waterReminderSettings
      .map(_cloneWaterReminderSetting)
      .toList();

  final mealById = <int, Meal>{for (final m in mealsToWrite) m.id: m};
  final compById = <int, MealComponent>{
    for (final c in componentsToWrite) c.id: c,
  };

  await qp.pauseAndDrain();
  try {
    await db.writeTxn(() async {
      await db.clear();

      if (mealsToWrite.isNotEmpty) {
        await db.meals.putAll(mealsToWrite);
      }
      if (componentsToWrite.isNotEmpty) {
        await db.mealComponents.putAll(componentsToWrite);
      }
      if (backup.weightEntries.isNotEmpty) {
        await db.weightEntrys.putAll(backup.weightEntries);
      }
      if (backup.goals.isNotEmpty) {
        await db.goals.putAll(backup.goals);
      }
      if (backup.dailySummaries.isNotEmpty) {
        await db.dailySummarys.putAll(backup.dailySummaries);
      }
      if (backup.xpEvents.isNotEmpty) {
        await db.xpEvents.putAll(backup.xpEvents);
      }
      if (backup.products.isNotEmpty) {
        await db.products.putAll(backup.products);
      }
      if (backup.waterLogs.isNotEmpty) {
        await db.waterLogs.putAll(backup.waterLogs);
      }
      if (backup.mealPlans.isNotEmpty) {
        await db.mealPlans.putAll(backup.mealPlans);
      }
      if (shoppingListsToWrite.isNotEmpty) {
        await db.shoppingLists.putAll(shoppingListsToWrite);
      }
      if (planRemindersToWrite.isNotEmpty) {
        await db.planReminderSettings.putAll(planRemindersToWrite);
      }
      if (waterRemindersToWrite.isNotEmpty) {
        await db.waterReminderSettings.putAll(waterRemindersToWrite);
      }

      for (final link in backup.mealComponentLinks) {
        final comp = compById[link.componentId];
        final meal = mealById[link.mealId];
        if (comp == null || meal == null) {
          throw StateError(
            'Vínculo inválido: MealComponent ${link.componentId} → Meal ${link.mealId}',
          );
        }
        comp.meal.value = meal;
        await comp.meal.save();
      }
    });
  } finally {
    qp.resume();
  }

  await notifications.syncAllRemindersSafe(targetIsar: db);

  return RestoreResult(
    preview: backup.preview,
    clearedPhotoCount: clearedPhotoCount,
    erroredMealsCount: erroredMealsCount,
    requeuedMealsCount: requeuedMealsCount,
  );
}

class BackupService {
  BackupService({
    Future<Directory> Function()? tempDirectoryProvider,
    Future<void> Function(List<XFile> files, String subject)? shareFiles,
    DateTime Function()? clock,
    this.queueProcessor,
    this.notificationService,
    this.fileExists,
  }) : _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
       _shareFiles = shareFiles ?? _defaultShareFiles,
       _clock = clock ?? DateTime.now;

  final Future<Directory> Function() _tempDirectoryProvider;
  final Future<void> Function(List<XFile> files, String subject) _shareFiles;
  final DateTime Function() _clock;
  final QueueProcessor? queueProcessor;
  final NotificationService? notificationService;
  final bool Function(String path)? fileExists;

  static Future<void> _defaultShareFiles(
    List<XFile> files,
    String subject,
  ) async {
    await SharePlus.instance.share(ShareParams(files: files, subject: subject));
  }

  /// Builds the full backup envelope map directly from Isar (never reading
  /// secure storage / Gemini API key or photo files).
  Future<Map<String, dynamic>> buildBackupMap({
    DateTime? now,
    Isar? targetIsar,
  }) async {
    final db = targetIsar ?? isar;
    final exportedAt = now ?? _clock();

    final meals = (await db.meals.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final components = (await db.mealComponents.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final weights = (await db.weightEntrys.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final goals = (await db.goals.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final summaries = (await db.dailySummarys.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final xpEvents = (await db.xpEvents.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final products = (await db.products.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final waterLogs = (await db.waterLogs.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final mealPlans = (await db.mealPlans.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final shoppingLists = (await db.shoppingLists.where().findAll())
      ..sort((a, b) => a.id.compareTo(b.id));
    final planReminderSettings =
        (await db.planReminderSettings.where().findAll())
          ..sort((a, b) => a.id.compareTo(b.id));
    final waterReminderSettings =
        (await db.waterReminderSettings.where().findAll())
          ..sort((a, b) => a.id.compareTo(b.id));

    final componentLinks = <Map<String, int>>[];
    for (final comp in components) {
      await comp.meal.load();
      final linkedMeal = comp.meal.value;
      if (linkedMeal != null) {
        componentLinks.add({'component_id': comp.id, 'meal_id': linkedMeal.id});
      }
    }

    return {
      'format': gemaBackupFormat,
      'backup_version': gemaBackupVersion,
      'exported_at': exportedAt.toIso8601String(),
      'app_version': gemaAppVersion,
      'collections': {
        'Meal': meals.map(_mealToMap).toList(),
        'MealComponent': components.map(_mealComponentToMap).toList(),
        'WeightEntry': weights.map(_weightEntryToMap).toList(),
        'Goal': goals.map(_goalToMap).toList(),
        'DailySummary': summaries.map(_dailySummaryToMap).toList(),
        'XpEvent': xpEvents.map(_xpEventToMap).toList(),
        'Product': products.map(_productToMap).toList(),
        'WaterLog': waterLogs.map(_waterLogToMap).toList(),
        'MealPlan': mealPlans.map(_mealPlanToMap).toList(),
        'ShoppingList': shoppingLists.map(_shoppingListToMap).toList(),
        'PlanReminderSetting': planReminderSettings
            .map(_planReminderSettingToMap)
            .toList(),
        'WaterReminderSetting': waterReminderSettings
            .map(_waterReminderSettingToMap)
            .toList(),
      },
      'links': {_mealComponentsLinkKey: componentLinks},
    };
  }

  /// Serializes the full Isar database to a formatted backup JSON string.
  Future<String> buildBackupJson({DateTime? now, Isar? targetIsar}) async {
    final map = await buildBackupMap(now: now, targetIsar: targetIsar);
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Writes `gema_backup_<AAAAMMDD-HHmm>.json` to a temporary file and shares
  /// it via `share_plus`.
  Future<File> exportBackup({DateTime? now, Isar? targetIsar}) async {
    final timestamp = now ?? _clock();
    final json = await buildBackupJson(now: timestamp, targetIsar: targetIsar);
    final dir = await _tempDirectoryProvider();
    final fileName = buildBackupFileName(timestamp);
    final file = File('${dir.path}/$fileName')..writeAsStringSync(json);

    await _shareFiles([XFile(file.path)], 'GEMA — Backup ($fileName)');
    return file;
  }

  Future<RestoreResult> restore(
    ParsedBackup backup, {
    Isar? targetIsar,
    QueueProcessor? queueProcessor,
    NotificationService? notificationService,
    bool Function(String path)? fileExists,
  }) {
    return restoreBackup(
      backup,
      targetIsar: targetIsar,
      queueProcessor: queueProcessor ?? this.queueProcessor,
      notificationService: notificationService ?? this.notificationService,
      fileExists: fileExists ?? this.fileExists,
    );
  }
}

// ── Explicit per-collection serializers ──────────────────────────────────────

Map<String, dynamic> _mealToMap(Meal m) => {
  'id': m.id,
  'capturedAt': m.capturedAt.toIso8601String(),
  'photoPath': m.photoPath,
  'photoPaths': m.photoPaths,
  'photoDeletedAt': m.photoDeletedAt?.toIso8601String(),
  'userNote': m.userNote,
  'source': m.source.name,
  'status': m.status.name,
  'kcalMin': m.kcalMin,
  'kcalMax': m.kcalMax,
  'kcalPoint': m.kcalPoint,
  'carbMin': m.carbMin,
  'carbMax': m.carbMax,
  'carbPoint': m.carbPoint,
  'proteinMin': m.proteinMin,
  'proteinMax': m.proteinMax,
  'proteinPoint': m.proteinPoint,
  'fatMin': m.fatMin,
  'fatMax': m.fatMax,
  'fatPoint': m.fatPoint,
  'aiConfidence': m.aiConfidence,
  'aiRawJson': m.aiRawJson,
  'aiEmoji': m.aiEmoji,
  'retryCount': m.retryCount,
  'userEditedKcal': m.userEditedKcal,
  'planRef': m.planRef,
  'planSlotId': m.planSlotId,
  'planVariantId': m.planVariantId,
  'planSelectionJson': m.planSelectionJson,
  'planFollowed': m.planFollowed,
  'planDetailJson': m.planDetailJson,
  'createdAt': m.createdAt.toIso8601String(),
  'updatedAt': m.updatedAt.toIso8601String(),
};

Map<String, dynamic> _mealComponentToMap(MealComponent c) => {
  'id': c.id,
  'name': c.name,
  'normalizedTag': c.normalizedTag,
  'kcalPoint': c.kcalPoint,
  'proteinPoint': c.proteinPoint,
  'carbPoint': c.carbPoint,
  'fatPoint': c.fatPoint,
  'grupoAlimentar': c.grupoAlimentar,
  'metodoPreparo': c.metodoPreparo,
  'estimatedMassG': c.estimatedMassG,
};

Map<String, dynamic> _weightEntryToMap(WeightEntry w) => {
  'id': w.id,
  'measuredOn': w.measuredOn.toIso8601String(),
  'weightKg': w.weightKg,
  'bodyFatPct': w.bodyFatPct,
  'bodyFatWatchPct': w.bodyFatWatchPct,
  'bodyFatScalePct': w.bodyFatScalePct,
  'note': w.note,
};

Map<String, dynamic> _goalToMap(Goal g) => {
  'id': g.id,
  'effectiveFrom': g.effectiveFrom.toIso8601String(),
  'goalType': g.goalType.name,
  'targetWeight': g.targetWeight,
  'targetDate': g.targetDate?.toIso8601String(),
  'priorActivityFactor': g.priorActivityFactor,
  'bmr': g.bmr,
  'tdee': g.tdee,
  'kcalTarget': g.kcalTarget,
  'proteinTargetG': g.proteinTargetG,
  'carbTargetG': g.carbTargetG,
  'fatTargetG': g.fatTargetG,
  'heightCm': g.heightCm,
  'weightKg': g.weightKg,
  'ageYears': g.ageYears,
  'isMale': g.isMale,
  'bodyFatPct': g.bodyFatPct,
};

Map<String, dynamic> _dailySummaryToMap(DailySummary s) => {
  'id': s.id,
  'day': s.day.toIso8601String(),
  'totalKcal': s.totalKcal,
  'totalProtein': s.totalProtein,
  'totalCarb': s.totalCarb,
  'totalFat': s.totalFat,
  'totalWaterMl': s.totalWaterMl,
  'kcalTarget': s.kcalTarget,
  'deficit': s.deficit,
  'mealsLogged': s.mealsLogged,
  'xpEarned': s.xpEarned,
  'isCheat': s.isCheat,
};

Map<String, dynamic> _xpEventToMap(XpEvent e) => {
  'id': e.id,
  'day': e.day.toIso8601String(),
  'eventType': e.eventType.name,
  'xpAmount': e.xpAmount,
  'createdAt': e.createdAt.toIso8601String(),
};

Map<String, dynamic> _productToMap(Product p) => {
  'id': p.id,
  'barcode': p.barcode,
  'name': p.name,
  'brand': p.brand,
  'kcal100g': p.kcal100g,
  'protein100g': p.protein100g,
  'carb100g': p.carb100g,
  'fat100g': p.fat100g,
  'lastScannedAt': p.lastScannedAt.toIso8601String(),
};

Map<String, dynamic> _waterLogToMap(WaterLog w) => {
  'id': w.id,
  'day': w.day.toIso8601String(),
  'ml': w.ml,
  'loggedAt': w.loggedAt.toIso8601String(),
};

Map<String, dynamic> _mealPlanToMap(MealPlan p) => {
  'id': p.id,
  'planId': p.planId,
  'revision': p.revision,
  'name': p.name,
  'schemaVersion': p.schemaVersion,
  'sourceJson': p.sourceJson,
  'importedAt': p.importedAt.toIso8601String(),
  'isActive': p.isActive,
};

Map<String, dynamic> _shoppingListToMap(ShoppingList s) => {
  'id': s.id,
  'createdAt': s.createdAt.toIso8601String(),
  'startsOn': s.startsOn.toIso8601String(),
  'days': s.days,
  'planRef': s.planRef,
  'configJson': s.configJson,
  'items': s.items.map(_shoppingItemToMap).toList(),
};

Map<String, dynamic> _shoppingItemToMap(ShoppingItem item) => {
  'foodId': item.foodId,
  'name': item.name,
  'aisle': item.aisle,
  'grams': item.grams,
  'quantity': item.quantity,
  'unit': item.unit,
  'adLibitum': item.adLibitum,
  'checked': item.checked,
};

Map<String, dynamic> _planReminderSettingToMap(PlanReminderSetting s) => {
  'id': s.id,
  'slotId': s.slotId,
  'enabled': s.enabled,
  'leadMinutes': s.leadMinutes,
  'leadMinutesList': s.leadMinutesList,
  'customTimeMinutes': s.customTimeMinutes,
};

Map<String, dynamic> _waterReminderSettingToMap(WaterReminderSetting s) => {
  'id': s.id,
  'enabled': s.enabled,
  'intervalMinutes': s.intervalMinutes,
  'startHour': s.startHour,
  'startMinute': s.startMinute,
  'endHour': s.endHour,
  'endMinute': s.endMinute,
  'dailyGoalMl': s.dailyGoalMl,
  'beforeMeals': s.beforeMeals,
  'mealLeadMinutes': s.mealLeadMinutes,
  'mealMl': s.mealMl,
  'wakeMinutes': s.wakeMinutes,
  'bottleMl': s.bottleMl,
};

// ── Explicit per-collection parsers & validators ─────────────────────────────

Meal? _parseMeal(Map<String, dynamic> m, String path, List<String> errors) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final capturedAt = _readRequiredDate(m, 'capturedAt', path, errors);
  final photoPath = _readOptionalString(m, 'photoPath', path, errors);
  final photoPaths = _readOptionalStringList(m, 'photoPaths', path, errors);
  final photoDeletedAt = _readOptionalDate(m, 'photoDeletedAt', path, errors);
  final userNote = _readRequiredString(
    m,
    'userNote',
    path,
    errors,
    allowEmpty: true,
  );
  final source = _readRequiredEnum(
    m,
    'source',
    MealSource.values,
    path,
    errors,
  );
  final status = _readRequiredEnum(
    m,
    'status',
    MealStatus.values,
    path,
    errors,
  );
  final kcalMin = _readRequiredInt(m, 'kcalMin', path, errors);
  final kcalMax = _readRequiredInt(m, 'kcalMax', path, errors);
  final kcalPoint = _readRequiredInt(m, 'kcalPoint', path, errors);
  final carbMin = _readRequiredInt(m, 'carbMin', path, errors);
  final carbMax = _readRequiredInt(m, 'carbMax', path, errors);
  final carbPoint = _readRequiredInt(m, 'carbPoint', path, errors);
  final proteinMin = _readRequiredInt(m, 'proteinMin', path, errors);
  final proteinMax = _readRequiredInt(m, 'proteinMax', path, errors);
  final proteinPoint = _readRequiredInt(m, 'proteinPoint', path, errors);
  final fatMin = _readRequiredInt(m, 'fatMin', path, errors);
  final fatMax = _readRequiredInt(m, 'fatMax', path, errors);
  final fatPoint = _readRequiredInt(m, 'fatPoint', path, errors);
  final aiConfidence = _readOptionalString(m, 'aiConfidence', path, errors);
  final aiRawJson = _readOptionalString(m, 'aiRawJson', path, errors);
  final aiEmoji = _readOptionalString(m, 'aiEmoji', path, errors);
  final retryCount = _readRequiredInt(m, 'retryCount', path, errors);
  final userEditedKcal = _readRequiredBool(m, 'userEditedKcal', path, errors);
  final planRef = _readOptionalString(m, 'planRef', path, errors);
  final planSlotId = _readOptionalString(m, 'planSlotId', path, errors);
  final planVariantId = _readOptionalString(m, 'planVariantId', path, errors);
  final planSelectionJson = _readOptionalString(
    m,
    'planSelectionJson',
    path,
    errors,
  );
  final planFollowed = _readOptionalBool(m, 'planFollowed', path, errors);
  final planDetailJson = _readOptionalString(m, 'planDetailJson', path, errors);
  final createdAt = _readRequiredDate(m, 'createdAt', path, errors);
  final updatedAt = _readRequiredDate(m, 'updatedAt', path, errors);

  if (errors.length > startErrors) return null;

  return Meal()
    ..id = id!
    ..capturedAt = capturedAt!
    ..photoPath = photoPath
    ..photoPaths = photoPaths
    ..photoDeletedAt = photoDeletedAt
    ..userNote = userNote!
    ..source = source!
    ..status = status!
    ..kcalMin = kcalMin!
    ..kcalMax = kcalMax!
    ..kcalPoint = kcalPoint!
    ..carbMin = carbMin!
    ..carbMax = carbMax!
    ..carbPoint = carbPoint!
    ..proteinMin = proteinMin!
    ..proteinMax = proteinMax!
    ..proteinPoint = proteinPoint!
    ..fatMin = fatMin!
    ..fatMax = fatMax!
    ..fatPoint = fatPoint!
    ..aiConfidence = aiConfidence
    ..aiRawJson = aiRawJson
    ..aiEmoji = aiEmoji
    ..retryCount = retryCount!
    ..userEditedKcal = userEditedKcal!
    ..planRef = planRef
    ..planSlotId = planSlotId
    ..planVariantId = planVariantId
    ..planSelectionJson = planSelectionJson
    ..planFollowed = planFollowed
    ..planDetailJson = planDetailJson
    ..createdAt = createdAt!
    ..updatedAt = updatedAt!;
}

MealComponent? _parseMealComponent(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final name = _readRequiredString(m, 'name', path, errors, allowEmpty: true);
  final normalizedTag = _readRequiredString(
    m,
    'normalizedTag',
    path,
    errors,
    allowEmpty: true,
  );
  final kcalPoint = _readRequiredInt(m, 'kcalPoint', path, errors);
  final proteinPoint = _readOptionalInt(m, 'proteinPoint', path, errors);
  final carbPoint = _readOptionalInt(m, 'carbPoint', path, errors);
  final fatPoint = _readOptionalInt(m, 'fatPoint', path, errors);
  final grupoAlimentar = _readRequiredString(
    m,
    'grupoAlimentar',
    path,
    errors,
    allowEmpty: true,
  );
  final metodoPreparo = _readRequiredString(
    m,
    'metodoPreparo',
    path,
    errors,
    allowEmpty: true,
  );
  final estimatedMassG = _readOptionalInt(m, 'estimatedMassG', path, errors);

  if (errors.length > startErrors) return null;

  return MealComponent()
    ..id = id!
    ..name = name!
    ..normalizedTag = normalizedTag!
    ..kcalPoint = kcalPoint!
    ..proteinPoint = proteinPoint
    ..carbPoint = carbPoint
    ..fatPoint = fatPoint
    ..grupoAlimentar = grupoAlimentar!
    ..metodoPreparo = metodoPreparo!
    ..estimatedMassG = estimatedMassG;
}

WeightEntry? _parseWeightEntry(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final measuredOn = _readRequiredDate(m, 'measuredOn', path, errors);
  final weightKg = _readRequiredDouble(m, 'weightKg', path, errors);
  final bodyFatPct = _readOptionalDouble(m, 'bodyFatPct', path, errors);
  final bodyFatWatchPct = _readOptionalDouble(
    m,
    'bodyFatWatchPct',
    path,
    errors,
  );
  final bodyFatScalePct = _readOptionalDouble(
    m,
    'bodyFatScalePct',
    path,
    errors,
  );
  final note = _readOptionalString(m, 'note', path, errors);

  if (errors.length > startErrors) return null;

  return WeightEntry()
    ..id = id!
    ..measuredOn = measuredOn!
    ..weightKg = weightKg!
    ..bodyFatPct = bodyFatPct
    ..bodyFatWatchPct = bodyFatWatchPct
    ..bodyFatScalePct = bodyFatScalePct
    ..note = note;
}

Goal? _parseGoal(Map<String, dynamic> m, String path, List<String> errors) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final effectiveFrom = _readRequiredDate(m, 'effectiveFrom', path, errors);
  final goalType = _readRequiredEnum(
    m,
    'goalType',
    GoalType.values,
    path,
    errors,
  );
  final targetWeight = _readOptionalDouble(m, 'targetWeight', path, errors);
  final targetDate = _readOptionalDate(m, 'targetDate', path, errors);
  final priorActivityFactor = _readOptionalDouble(
    m,
    'priorActivityFactor',
    path,
    errors,
  );
  final bmr = _readRequiredDouble(m, 'bmr', path, errors);
  final tdee = _readRequiredDouble(m, 'tdee', path, errors);
  final kcalTarget = _readRequiredInt(m, 'kcalTarget', path, errors);
  final proteinTargetG = _readRequiredInt(m, 'proteinTargetG', path, errors);
  final carbTargetG = _readRequiredInt(m, 'carbTargetG', path, errors);
  final fatTargetG = _readRequiredInt(m, 'fatTargetG', path, errors);
  final heightCm = _readRequiredDouble(m, 'heightCm', path, errors);
  final weightKg = _readRequiredDouble(m, 'weightKg', path, errors);
  final ageYears = _readRequiredInt(m, 'ageYears', path, errors);
  final isMale = _readRequiredBool(m, 'isMale', path, errors);
  final bodyFatPct = _readOptionalDouble(m, 'bodyFatPct', path, errors);

  if (errors.length > startErrors) return null;

  return Goal()
    ..id = id!
    ..effectiveFrom = effectiveFrom!
    ..goalType = goalType!
    ..targetWeight = targetWeight
    ..targetDate = targetDate
    ..priorActivityFactor = priorActivityFactor
    ..bmr = bmr!
    ..tdee = tdee!
    ..kcalTarget = kcalTarget!
    ..proteinTargetG = proteinTargetG!
    ..carbTargetG = carbTargetG!
    ..fatTargetG = fatTargetG!
    ..heightCm = heightCm!
    ..weightKg = weightKg!
    ..ageYears = ageYears!
    ..isMale = isMale!
    ..bodyFatPct = bodyFatPct;
}

DailySummary? _parseDailySummary(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final day = _readRequiredDate(m, 'day', path, errors);
  final totalKcal = _readRequiredInt(m, 'totalKcal', path, errors);
  final totalProtein = _readRequiredInt(m, 'totalProtein', path, errors);
  final totalCarb = _readRequiredInt(m, 'totalCarb', path, errors);
  final totalFat = _readRequiredInt(m, 'totalFat', path, errors);
  final totalWaterMl = _readRequiredInt(m, 'totalWaterMl', path, errors);
  final kcalTarget = _readRequiredInt(m, 'kcalTarget', path, errors);
  final deficit = _readRequiredInt(m, 'deficit', path, errors);
  final mealsLogged = _readRequiredInt(m, 'mealsLogged', path, errors);
  final xpEarned = _readRequiredInt(m, 'xpEarned', path, errors);
  final isCheat = _readRequiredBool(m, 'isCheat', path, errors);

  if (errors.length > startErrors) return null;

  return DailySummary()
    ..id = id!
    ..day = day!
    ..totalKcal = totalKcal!
    ..totalProtein = totalProtein!
    ..totalCarb = totalCarb!
    ..totalFat = totalFat!
    ..totalWaterMl = totalWaterMl!
    ..kcalTarget = kcalTarget!
    ..deficit = deficit!
    ..mealsLogged = mealsLogged!
    ..xpEarned = xpEarned!
    ..isCheat = isCheat!;
}

XpEvent? _parseXpEvent(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final day = _readRequiredDate(m, 'day', path, errors);
  final eventType = _readRequiredEnum(
    m,
    'eventType',
    XpEventType.values,
    path,
    errors,
  );
  final xpAmount = _readRequiredInt(m, 'xpAmount', path, errors);
  final createdAt = _readRequiredDate(m, 'createdAt', path, errors);

  if (errors.length > startErrors) return null;

  return XpEvent()
    ..id = id!
    ..day = day!
    ..eventType = eventType!
    ..xpAmount = xpAmount!
    ..createdAt = createdAt!;
}

Product? _parseProduct(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final barcode = _readRequiredString(m, 'barcode', path, errors);
  final name = _readRequiredString(m, 'name', path, errors);
  final brand = _readOptionalString(m, 'brand', path, errors);
  final kcal100g = _readRequiredDouble(m, 'kcal100g', path, errors);
  final protein100g = _readRequiredDouble(m, 'protein100g', path, errors);
  final carb100g = _readRequiredDouble(m, 'carb100g', path, errors);
  final fat100g = _readRequiredDouble(m, 'fat100g', path, errors);
  final lastScannedAt = _readRequiredDate(m, 'lastScannedAt', path, errors);

  if (errors.length > startErrors) return null;

  return Product()
    ..id = id!
    ..barcode = barcode!
    ..name = name!
    ..brand = brand
    ..kcal100g = kcal100g!
    ..protein100g = protein100g!
    ..carb100g = carb100g!
    ..fat100g = fat100g!
    ..lastScannedAt = lastScannedAt!;
}

WaterLog? _parseWaterLog(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final day = _readRequiredDate(m, 'day', path, errors);
  final ml = _readRequiredInt(m, 'ml', path, errors);
  final loggedAt = _readRequiredDate(m, 'loggedAt', path, errors);

  if (errors.length > startErrors) return null;

  return WaterLog()
    ..id = id!
    ..day = day!
    ..ml = ml!
    ..loggedAt = loggedAt!;
}

MealPlan? _parseMealPlan(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final planId = _readRequiredString(m, 'planId', path, errors);
  final revision = _readRequiredInt(m, 'revision', path, errors);
  final name = _readRequiredString(m, 'name', path, errors);
  final schemaVersion = _readRequiredInt(m, 'schemaVersion', path, errors);
  final sourceJson = _readRequiredString(m, 'sourceJson', path, errors);
  final importedAt = _readRequiredDate(m, 'importedAt', path, errors);
  final isActive = _readRequiredBool(m, 'isActive', path, errors);

  if (errors.length > startErrors) return null;

  return MealPlan()
    ..id = id!
    ..planId = planId!
    ..revision = revision!
    ..name = name!
    ..schemaVersion = schemaVersion!
    ..sourceJson = sourceJson!
    ..importedAt = importedAt!
    ..isActive = isActive!;
}

ShoppingList? _parseShoppingList(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final createdAt = _readRequiredDate(m, 'createdAt', path, errors);
  final startsOn = _readRequiredDate(m, 'startsOn', path, errors);
  final days = _readRequiredInt(m, 'days', path, errors);
  if (days != null && days < 1) {
    errors.add('${_fieldPath(path, 'days')}: deve ser maior ou igual a 1.');
  }
  final planRef = _readRequiredString(m, 'planRef', path, errors);
  final configJson = _readRequiredString(
    m,
    'configJson',
    path,
    errors,
    allowEmpty: true,
  );

  final items = <ShoppingItem>[];
  final rawItems = m['items'];
  if (rawItems is! List) {
    errors.add('${_fieldPath(path, 'items')}: deve ser uma lista.');
  } else {
    for (var i = 0; i < rawItems.length; i++) {
      final itemPath = '${_fieldPath(path, 'items')}[$i]';
      final rawItem = rawItems[i];
      if (rawItem is! Map<String, dynamic>) {
        errors.add('$itemPath: deve ser um objeto.');
        continue;
      }
      final parsedItem = _parseShoppingItem(rawItem, itemPath, errors);
      if (parsedItem != null) {
        items.add(parsedItem);
      }
    }
  }

  if (errors.length > startErrors) return null;

  return ShoppingList()
    ..id = id!
    ..createdAt = createdAt!
    ..startsOn = startsOn!
    ..days = days!
    ..planRef = planRef!
    ..configJson = configJson!
    ..items = items;
}

ShoppingItem? _parseShoppingItem(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final foodId = _readOptionalString(m, 'foodId', path, errors);
  final name = _readRequiredString(m, 'name', path, errors, allowEmpty: true);
  final aisle = _readRequiredString(m, 'aisle', path, errors);
  final grams = _readOptionalDouble(m, 'grams', path, errors);
  final quantity = _readOptionalDouble(m, 'quantity', path, errors);
  final unit = _readOptionalString(m, 'unit', path, errors);
  final adLibitum = _readRequiredBool(m, 'adLibitum', path, errors);
  final checked = _readRequiredBool(m, 'checked', path, errors);

  if (errors.length > startErrors) return null;

  return ShoppingItem()
    ..foodId = foodId
    ..name = name!
    ..aisle = aisle!
    ..grams = grams
    ..quantity = quantity
    ..unit = unit
    ..adLibitum = adLibitum!
    ..checked = checked!;
}

PlanReminderSetting? _parsePlanReminderSetting(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final slotId = _readRequiredString(m, 'slotId', path, errors);
  final enabled = _readRequiredBool(m, 'enabled', path, errors);
  final leadMinutes = _readRequiredInt(m, 'leadMinutes', path, errors);
  if (leadMinutes != null && leadMinutes < 0) {
    errors.add(
      '${_fieldPath(path, 'leadMinutes')}: deve ser maior ou igual a 0.',
    );
  }
  // Fields added after the first backups: absent in older files.
  final leadMinutesList = _readOptionalIntList(
    m,
    'leadMinutesList',
    path,
    errors,
    allowed: allowedPlanReminderLeadMinutes,
  );
  final customTimeMinutes = _readOptionalIntInRange(
    m,
    'customTimeMinutes',
    path,
    errors,
    min: 0,
    max: 24 * 60 - 1,
  );

  if (errors.length > startErrors) return null;

  return PlanReminderSetting()
    ..id = id!
    ..slotId = slotId!
    ..enabled = enabled!
    ..leadMinutes = leadMinutes!
    ..leadMinutesList = leadMinutesList
    ..customTimeMinutes = customTimeMinutes;
}

WaterReminderSetting? _parseWaterReminderSetting(
  Map<String, dynamic> m,
  String path,
  List<String> errors,
) {
  final startErrors = errors.length;
  final id = _readRequiredId(m, path, errors);
  final enabled = _readRequiredBool(m, 'enabled', path, errors);
  final intervalMinutes = _readRequiredInt(m, 'intervalMinutes', path, errors);
  if (intervalMinutes != null && intervalMinutes <= 0) {
    errors.add('${_fieldPath(path, 'intervalMinutes')}: deve ser maior que 0.');
  }
  final startHour = _readRequiredInt(m, 'startHour', path, errors);
  if (startHour != null && (startHour < 0 || startHour > 23)) {
    errors.add('${_fieldPath(path, 'startHour')}: deve estar entre 0 e 23.');
  }
  final startMinute = _readRequiredInt(m, 'startMinute', path, errors);
  if (startMinute != null && (startMinute < 0 || startMinute > 59)) {
    errors.add('${_fieldPath(path, 'startMinute')}: deve estar entre 0 e 59.');
  }
  final endHour = _readRequiredInt(m, 'endHour', path, errors);
  if (endHour != null && (endHour < 0 || endHour > 23)) {
    errors.add('${_fieldPath(path, 'endHour')}: deve estar entre 0 e 23.');
  }
  final endMinute = _readRequiredInt(m, 'endMinute', path, errors);
  if (endMinute != null && (endMinute < 0 || endMinute > 59)) {
    errors.add('${_fieldPath(path, 'endMinute')}: deve estar entre 0 e 59.');
  }
  final dailyGoalMl = _readRequiredInt(m, 'dailyGoalMl', path, errors);
  if (dailyGoalMl != null && dailyGoalMl <= 0) {
    errors.add('${_fieldPath(path, 'dailyGoalMl')}: deve ser maior que 0.');
  }
  // Fields added after the first backups: absent in older files.
  final beforeMeals = _readOptionalBool(m, 'beforeMeals', path, errors);
  final mealLeadMinutes = _readOptionalIntInRange(
    m,
    'mealLeadMinutes',
    path,
    errors,
    min: 1,
    max: 180,
  );
  final mealMl = _readOptionalIntInRange(
    m,
    'mealMl',
    path,
    errors,
    min: 1,
    max: maxDrankMl,
  );
  final wakeMinutes = _readOptionalIntInRange(
    m,
    'wakeMinutes',
    path,
    errors,
    min: 0,
    max: 24 * 60 - 1,
  );
  final bottleMl = _readOptionalIntInRange(
    m,
    'bottleMl',
    path,
    errors,
    min: minBottleMl,
    max: maxBottleMl,
  );

  if (errors.length > startErrors) return null;

  return WaterReminderSetting()
    ..id = id!
    ..enabled = enabled!
    ..intervalMinutes = intervalMinutes!
    ..startHour = startHour!
    ..startMinute = startMinute!
    ..endHour = endHour!
    ..endMinute = endMinute!
    ..dailyGoalMl = dailyGoalMl!
    ..beforeMeals = beforeMeals ?? false
    ..mealLeadMinutes = mealLeadMinutes
    ..mealMl = mealMl
    ..wakeMinutes = wakeMinutes
    ..bottleMl = bottleMl;
}

// ── Field reader helpers ─────────────────────────────────────────────────────

String _fieldPath(String parent, String key) =>
    parent.isEmpty ? key : '$parent.$key';

int? _readRequiredId(Map<String, dynamic> m, String path, List<String> errors) {
  final v = m['id'];
  if (v is! int || v <= 0) {
    errors.add('${_fieldPath(path, 'id')}: deve ser um inteiro positivo.');
    return null;
  }
  return v;
}

int? _readRequiredInt(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v is! int) {
    errors.add('${_fieldPath(path, key)}: deve ser um número inteiro.');
    return null;
  }
  return v;
}

int? _readOptionalInt(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v == null) return null;
  if (v is! int) {
    errors.add('${_fieldPath(path, key)}: deve ser um número inteiro ou nulo.');
    return null;
  }
  return v;
}

int? _readOptionalIntInRange(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors, {
  required int min,
  required int max,
}) {
  final v = _readOptionalInt(m, key, path, errors);
  if (v != null && (v < min || v > max)) {
    errors.add('${_fieldPath(path, key)}: deve estar entre $min e $max.');
    return null;
  }
  return v;
}

List<int>? _readOptionalIntList(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors, {
  required List<int> allowed,
}) {
  final v = m[key];
  if (v == null) return null;
  if (v is! List || v.any((e) => e is! int || !allowed.contains(e))) {
    errors.add(
      '${_fieldPath(path, key)}: deve ser uma lista com valores de $allowed ou nulo.',
    );
    return null;
  }
  return v.cast<int>().toList();
}

double? _readRequiredDouble(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v is! num || !v.isFinite) {
    errors.add('${_fieldPath(path, key)}: deve ser um número finito.');
    return null;
  }
  return v.toDouble();
}

double? _readOptionalDouble(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v == null) return null;
  if (v is! num || !v.isFinite) {
    errors.add('${_fieldPath(path, key)}: deve ser um número finito ou nulo.');
    return null;
  }
  return v.toDouble();
}

bool? _readRequiredBool(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v is! bool) {
    errors.add('${_fieldPath(path, key)}: deve ser verdadeiro ou falso.');
    return null;
  }
  return v;
}

bool? _readOptionalBool(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v == null) return null;
  if (v is! bool) {
    errors.add('${_fieldPath(path, key)}: deve ser verdadeiro, falso ou nulo.');
    return null;
  }
  return v;
}

String? _readRequiredString(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors, {
  bool allowEmpty = false,
}) {
  final v = m[key];
  if (v is! String || (!allowEmpty && v.isEmpty)) {
    errors.add(
      '${_fieldPath(path, key)}: deve ser um texto${allowEmpty ? '' : ' não vazio'}.',
    );
    return null;
  }
  return v;
}

String? _readOptionalString(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v == null) return null;
  if (v is! String) {
    errors.add('${_fieldPath(path, key)}: deve ser um texto ou nulo.');
    return null;
  }
  return v;
}

List<String> _readOptionalStringList(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v == null) return const [];
  if (v is! List) {
    errors.add('${_fieldPath(path, key)}: deve ser uma lista de textos.');
    return const [];
  }
  final out = <String>[];
  for (var i = 0; i < v.length; i++) {
    final item = v[i];
    if (item is! String) {
      errors.add('${_fieldPath(path, key)}[$i]: deve ser um texto.');
    } else if (item.isNotEmpty) {
      out.add(item);
    }
  }
  return out;
}

DateTime? _readRequiredDate(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v is! String) {
    errors.add('${_fieldPath(path, key)}: data ISO-8601 inválida.');
    return null;
  }
  final parsed = DateTime.tryParse(v);
  if (parsed == null) {
    errors.add('${_fieldPath(path, key)}: data ISO-8601 inválida ("$v").');
    return null;
  }
  return parsed;
}

DateTime? _readOptionalDate(
  Map<String, dynamic> m,
  String key,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v == null) return null;
  if (v is! String) {
    errors.add('${_fieldPath(path, key)}: data ISO-8601 inválida ou nula.');
    return null;
  }
  final parsed = DateTime.tryParse(v);
  if (parsed == null) {
    errors.add('${_fieldPath(path, key)}: data ISO-8601 inválida ("$v").');
    return null;
  }
  return parsed;
}

T? _readRequiredEnum<T extends Enum>(
  Map<String, dynamic> m,
  String key,
  List<T> values,
  String path,
  List<String> errors,
) {
  final v = m[key];
  if (v is! String) {
    errors.add('${_fieldPath(path, key)}: valor de enum inválido.');
    return null;
  }
  for (final candidate in values) {
    if (candidate.name == v) return candidate;
  }
  errors.add('${_fieldPath(path, key)}: valor inválido "$v".');
  return null;
}

// ── Clones for safe restore sanitization ─────────────────────────────────────

Meal _cloneMeal(Meal m) => Meal()
  ..id = m.id
  ..capturedAt = m.capturedAt
  ..photoPath = m.photoPath
  ..photoPaths = List<String>.of(m.photoPaths)
  ..photoDeletedAt = m.photoDeletedAt
  ..userNote = m.userNote
  ..source = m.source
  ..status = m.status
  ..kcalMin = m.kcalMin
  ..kcalMax = m.kcalMax
  ..kcalPoint = m.kcalPoint
  ..carbMin = m.carbMin
  ..carbMax = m.carbMax
  ..carbPoint = m.carbPoint
  ..proteinMin = m.proteinMin
  ..proteinMax = m.proteinMax
  ..proteinPoint = m.proteinPoint
  ..fatMin = m.fatMin
  ..fatMax = m.fatMax
  ..fatPoint = m.fatPoint
  ..aiConfidence = m.aiConfidence
  ..aiRawJson = m.aiRawJson
  ..aiEmoji = m.aiEmoji
  ..retryCount = m.retryCount
  ..userEditedKcal = m.userEditedKcal
  ..planRef = m.planRef
  ..planSlotId = m.planSlotId
  ..planVariantId = m.planVariantId
  ..planSelectionJson = m.planSelectionJson
  ..planFollowed = m.planFollowed
  ..planDetailJson = m.planDetailJson
  ..planRefining = m.planRefining
  ..createdAt = m.createdAt
  ..updatedAt = m.updatedAt;

MealComponent _cloneMealComponent(MealComponent c) => MealComponent()
  ..id = c.id
  ..name = c.name
  ..normalizedTag = c.normalizedTag
  ..kcalPoint = c.kcalPoint
  ..proteinPoint = c.proteinPoint
  ..carbPoint = c.carbPoint
  ..fatPoint = c.fatPoint
  ..grupoAlimentar = c.grupoAlimentar
  ..metodoPreparo = c.metodoPreparo
  ..estimatedMassG = c.estimatedMassG;

ShoppingList _cloneShoppingList(ShoppingList s) => ShoppingList()
  ..id = s.id
  ..createdAt = s.createdAt
  ..startsOn = s.startsOn
  ..days = s.days
  ..planRef = s.planRef
  ..configJson = s.configJson
  ..items = [
    for (final item in s.items)
      ShoppingItem()
        ..foodId = item.foodId
        ..name = item.name
        ..aisle = item.aisle
        ..grams = item.grams
        ..quantity = item.quantity
        ..unit = item.unit
        ..adLibitum = item.adLibitum
        ..checked = item.checked,
  ];

PlanReminderSetting _clonePlanReminderSetting(PlanReminderSetting s) =>
    PlanReminderSetting()
      ..id = s.id
      ..slotId = s.slotId
      ..enabled = s.enabled
      ..leadMinutes = s.leadMinutes
      ..leadMinutesList = s.leadMinutesList == null
          ? null
          : List<int>.of(s.leadMinutesList!)
      ..customTimeMinutes = s.customTimeMinutes;

WaterReminderSetting _cloneWaterReminderSetting(WaterReminderSetting s) =>
    WaterReminderSetting()
      ..id = s.id
      ..enabled = s.enabled
      ..intervalMinutes = s.intervalMinutes
      ..startHour = s.startHour
      ..startMinute = s.startMinute
      ..endHour = s.endHour
      ..endMinute = s.endMinute
      ..dailyGoalMl = s.dailyGoalMl
      ..beforeMeals = s.beforeMeals
      ..mealLeadMinutes = s.mealLeadMinutes
      ..mealMl = s.mealMl
      ..wakeMinutes = s.wakeMinutes
      ..bottleMl = s.bottleMl;
