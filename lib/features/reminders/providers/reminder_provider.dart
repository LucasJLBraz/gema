import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/database.dart';
import '../../../core/notifications/notification_service.dart';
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
  });

  static const empty = PlanReminderConfig(
    masterEnabled: false,
    leadMinutes: 0,
    slotEnabled: {},
  );

  final bool masterEnabled;
  final int leadMinutes;
  final Map<String, bool> slotEnabled;

  /// Slots default to enabled when no explicit per-slot setting exists yet.
  bool isSlotEnabled(String slotId) => slotEnabled[slotId] ?? true;
}

PlanReminderConfig _buildPlanReminderConfig(List<PlanReminderSetting> rows) {
  var masterEnabled = false;
  var leadMinutes = 0;
  final slotMap = <String, bool>{};

  for (final row in rows) {
    if (row.slotId == planReminderGlobalSlotId) {
      masterEnabled = row.enabled;
      leadMinutes = row.leadMinutes;
    } else {
      slotMap[row.slotId] = row.enabled;
    }
  }

  return PlanReminderConfig(
    masterEnabled: masterEnabled,
    leadMinutes: leadMinutes,
    slotEnabled: Map.unmodifiable(slotMap),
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

  Future<void> setPlanLeadMinutes(int leadMinutes) async {
    final safeLead = allowedPlanReminderLeadMinutes.contains(leadMinutes)
        ? leadMinutes
        : 0;
    await _persistPlanGlobal(leadMinutes: safeLead);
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

    await _persistWater((s) => s.enabled = enabled);
    await notifications.syncAllRemindersSafe();
    return true;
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

  Future<void> _persistPlanGlobal({bool? enabled, int? leadMinutes}) async {
    await isar.writeTxn(() async {
      final existing = await isar.planReminderSettings.getBySlotId(
        planReminderGlobalSlotId,
      );
      final record =
          existing ??
          (PlanReminderSetting()..slotId = planReminderGlobalSlotId);
      if (enabled != null) record.enabled = enabled;
      if (leadMinutes != null) record.leadMinutes = leadMinutes;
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
