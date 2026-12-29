import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/database.dart';
import '../../../core/notifications/notification_service.dart';
import '../../plan/logic/active_plan_loader.dart';
import '../logic/reminder_scheduler_logic.dart';
import '../models/reminder_settings.dart';

part 'reminder_provider.g.dart';

/// Provides the active [NotificationService] instance (overridable in tests).
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService.instance,
);

class PlanReminderConfig {
  const PlanReminderConfig({
    required this.masterEnabled,
    required this.leadMinutes,
    required this.slotEnabled,
    this.leadMinutesList = const [],
    this.slotTimes = const {},
  });

  static const empty = PlanReminderConfig(
    masterEnabled: false,
    leadMinutes: 0,
    slotEnabled: {},
  );

  final bool masterEnabled;
  final int leadMinutes;
  final Map<String, bool> slotEnabled;

  /// Stored lead times; empty means only [leadMinutes].
  final List<int> leadMinutesList;

  /// Own meal times (slot id -> minutes since midnight).
  final Map<String, int> slotTimes;

  /// Lead times in effect, sorted and without repeats.
  List<int> get leads => effectiveLeadMinutes(leadMinutesList, leadMinutes);

  /// Slots default to enabled when no explicit per-slot setting exists yet.
  bool isSlotEnabled(String slotId) => slotEnabled[slotId] ?? true;
}

PlanReminderConfig _buildPlanReminderConfig(List<PlanReminderSetting> rows) {
  var masterEnabled = false;
  var leadMinutes = 0;
  var leadMinutesList = const <int>[];
  final slotMap = <String, bool>{};

  for (final row in rows) {
    if (row.slotId == planReminderGlobalSlotId) {
      masterEnabled = row.enabled;
      leadMinutes = row.leadMinutes;
      leadMinutesList = List.unmodifiable(row.leadMinutesList ?? const <int>[]);
    } else {
      slotMap[row.slotId] = row.enabled;
    }
  }

  return PlanReminderConfig(
    masterEnabled: masterEnabled,
    leadMinutes: leadMinutes,
    slotEnabled: Map.unmodifiable(slotMap),
    leadMinutesList: leadMinutesList,
    slotTimes: Map.unmodifiable(customSlotTimes(rows)),
  );
}

@riverpod
Stream<PlanReminderConfig> planReminderConfig(PlanReminderConfigRef ref) {
  return isar.planReminderSettings
      .where()
      .watch(fireImmediately: true)
      .map(_buildPlanReminderConfig);
}

@riverpod
Stream<WaterReminderSetting> waterReminderSetting(WaterReminderSettingRef ref) {
  return isar.waterReminderSettings.where().watch(fireImmediately: true).map((
    rows,
  ) {
    for (final row in rows) {
      if (row.id == 1) return row;
    }
    if (rows.isNotEmpty) return rows.first;
    return WaterReminderSetting();
  });
}

@riverpod
class ReminderSettingsNotifier extends _$ReminderSettingsNotifier {
  @override
  void build() {}

  Future<bool> setPlanMasterEnabled(bool enabled) async {
    final notifications = ref.read(notificationServiceProvider);
    if (enabled) {
      final granted = await notifications.requestPermission();
      if (!granted) {
        await _persistPlanGlobal(enabled: false);
        await notifications.syncAllRemindersSafe();
        return false;
      }
    }

    await _persistPlanGlobal(enabled: enabled);
    await notifications.syncAllRemindersSafe();
    return true;
  }

  /// Single lead time: replaces any list of leads.
  Future<void> setPlanLeadMinutes(int leadMinutes) async {
    final safeLead = allowedPlanReminderLeadMinutes.contains(leadMinutes)
        ? leadMinutes
        : 0;
    await _persistPlanGlobal(leadMinutes: safeLead, leads: [safeLead]);
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// Several lead times per meal. Values outside the allowed set are dropped
  /// and an empty result changes nothing: one lead is the minimum.
  Future<void> setPlanLeadMinutesList(List<int> leads) async {
    final valid = {
      for (final lead in leads)
        if (allowedPlanReminderLeadMinutes.contains(lead)) lead,
    }.toList()..sort();
    if (valid.isEmpty) return;
    await _persistPlanGlobal(leadMinutes: valid.first, leads: valid);
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// Own time for a meal ([minutes] since midnight), or the plan's time again
  /// with null. A row created only for the time starts enabled, like a meal
  /// with no row.
  Future<void> setSlotTime(String slotId, int? minutes) async {
    if (slotId == planReminderGlobalSlotId) return;
    if (minutes != null && (minutes < 0 || minutes >= 24 * 60)) return;
    await isar.writeTxn(() async {
      final existing = await isar.planReminderSettings.getBySlotId(slotId);
      final record =
          existing ??
          (PlanReminderSetting()
            ..slotId = slotId
            ..enabled = true);
      record.customTimeMinutes = minutes;
      await isar.planReminderSettings.put(record);
    });
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<void> setSlotEnabled(String slotId, bool enabled) async {
    await isar.writeTxn(() async {
      final existing = await isar.planReminderSettings.getBySlotId(slotId);
      final record = existing ?? (PlanReminderSetting()..slotId = slotId);
      record.enabled = enabled;
      await isar.planReminderSettings.put(record);
    });
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<bool> setWaterEnabled(bool enabled) async {
    final notifications = ref.read(notificationServiceProvider);
    if (enabled) {
      final granted = await notifications.requestPermission();
      if (!granted) {
        await _persistWater((s) => s.enabled = false);
        await notifications.syncAllRemindersSafe();
        return false;
      }
    }

    final guideline = enabled
        ? await _firstTimeGuideline()
        : WaterGuideline.none;
    await _persistWater((s) {
      s.enabled = enabled;
      if (guideline.mealMl != null) {
        s
          ..beforeMeals = true
          ..mealMl = _closest(allowedWaterMealMl, guideline.mealMl!)
          ..mealLeadMinutes = _closest(
            allowedWaterMealLeadMinutes,
            guideline.mealLeadMinutes ?? defaultWaterMealLeadMinutes,
          );
      }
    });
    await notifications.syncAllRemindersSafe();
    return true;
  }

  /// What the plan asks for in water, but only while the user has not chosen
  /// meal-based values yet, so a later enable never overrides a choice.
  Future<WaterGuideline> _firstTimeGuideline() async {
    final existing = await isar.waterReminderSettings.get(1);
    if (existing?.mealMl != null) return WaterGuideline.none;
    final plan = await loadActivePlanDoc(isar);
    return plan == null
        ? WaterGuideline.none
        : parseWaterGuideline(plan.guidelines);
  }

  Future<void> setWaterBeforeMeals(bool beforeMeals) async {
    await _persistWater((s) {
      s
        ..beforeMeals = beforeMeals
        ..mealMl ??= defaultWaterMealMl
        ..mealLeadMinutes ??= defaultWaterMealLeadMinutes;
    });
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<void> setWaterMealLeadMinutes(int minutes) async {
    if (!allowedWaterMealLeadMinutes.contains(minutes)) return;
    await _persistWater((s) => s.mealLeadMinutes = minutes);
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// Amount of the reminder: one of the presets, or the bottle ([ml] equal to
  /// the stored bottle size).
  Future<void> setWaterMealMl(int ml) async {
    await _persistWater((s) {
      if (allowedWaterMealMl.contains(ml) ||
          (ml == s.bottleMl && isValidDrankMl(ml))) {
        s.mealMl = ml;
      }
    });
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// Wake-up reminder at [minutes] since midnight; null turns it off.
  Future<void> setWaterWakeMinutes(int? minutes) async {
    if (minutes != null && (minutes < 0 || minutes >= 24 * 60)) return;
    await _persistWater((s) => s.wakeMinutes = minutes);
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// Bottle size in ml, any whole number from [minBottleMl] to [maxBottleMl];
  /// null forgets it. A reminder amount that was the old bottle follows it.
  Future<void> setWaterBottleMl(int? ml) async {
    if (ml != null && (ml < minBottleMl || ml > maxBottleMl)) return;
    await _persistWater((s) {
      final followsBottle = s.bottleMl != null && s.mealMl == s.bottleMl;
      s.bottleMl = ml;
      if (followsBottle) {
        s.mealMl = ml != null && isValidDrankMl(ml) ? ml : defaultWaterMealMl;
      }
    });
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  /// Daily water target in ml, [minWaterDailyGoalMl] to [maxWaterDailyGoalMl].
  Future<void> setWaterDailyGoalMl(int ml) async {
    if (ml < minWaterDailyGoalMl || ml > maxWaterDailyGoalMl) return;
    await _persistWater((s) => s.dailyGoalMl = ml);
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<void> setWaterIntervalMinutes(int intervalMinutes) async {
    final safeInterval = allowedWaterReminderIntervals.contains(intervalMinutes)
        ? intervalMinutes
        : 120;
    await _persistWater((s) => s.intervalMinutes = safeInterval);
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<void> setWaterWindow({
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) async {
    await _persistWater((s) {
      s
        ..startHour = startHour
        ..startMinute = startMinute
        ..endHour = endHour
        ..endMinute = endMinute;
    });
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<void> _persistPlanGlobal({
    bool? enabled,
    int? leadMinutes,
    List<int>? leads,
  }) async {
    await isar.writeTxn(() async {
      final existing = await isar.planReminderSettings.getBySlotId(
        planReminderGlobalSlotId,
      );
      final record =
          existing ??
          (PlanReminderSetting()..slotId = planReminderGlobalSlotId);
      if (enabled != null) record.enabled = enabled;
      if (leadMinutes != null) record.leadMinutes = leadMinutes;
      if (leads != null) record.leadMinutesList = leads;
      await isar.planReminderSettings.put(record);
    });
  }

  Future<void> _persistWater(
    void Function(WaterReminderSetting setting) mutate,
  ) async {
    await isar.writeTxn(() async {
      final existing = await isar.waterReminderSettings.get(1);
      final record = existing ?? WaterReminderSetting();
      record.id = 1;
      mutate(record);
      await isar.waterReminderSettings.put(record);
    });
  }
}

/// The value of [allowed] closest to [value] (the first one on a tie).
int _closest(List<int> allowed, int value) => allowed.reduce(
  (best, next) => (next - value).abs() < (best - value).abs() ? next : best,
);
