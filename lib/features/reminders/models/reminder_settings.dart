import 'package:isar/isar.dart';

part 'reminder_settings.g.dart';

/// Reserved `slotId` used to store the global meal-plan reminder configuration
/// (master switch + lead time before each meal slot).
const String planReminderGlobalSlotId = '__global__';

/// Valid lead times (in minutes) before a meal slot's scheduled time.
const List<int> allowedPlanReminderLeadMinutes = [0, 10, 15, 30];

/// Valid intervals (in minutes) between water reminders.
const List<int> allowedWaterReminderIntervals = [60, 120, 180];

/// Default daily water target in milliliters.
const int defaultWaterDailyGoalMl = 2500;

@collection
class PlanReminderSetting {
  Id id = Isar.autoIncrement;

  /// Meal slot ID from the active plan, or [planReminderGlobalSlotId] for the
  /// global master switch and lead-time configuration.
  @Index(unique: true)
  late String slotId;

  bool enabled = false;

  /// Minutes before the scheduled slot time (0, 10, 15, or 30).
  /// Stored on the [planReminderGlobalSlotId] record; defaults to 0.
  int leadMinutes = 0;
}

@collection
class WaterReminderSetting {
  /// Singleton record ID.
  Id id = 1;

  bool enabled = false;

  /// Interval between reminders in minutes (60, 120, or 180). Defaults to 2h.
  int intervalMinutes = 120;

  int startHour = 9;
  int startMinute = 0;
  int endHour = 21;
  int endMinute = 0;

  /// Daily hydration goal in milliliters. Once reached, remaining reminders
  /// for today are cancelled.
  int dailyGoalMl = defaultWaterDailyGoalMl;
}
