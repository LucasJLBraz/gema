import 'package:isar/isar.dart';

part 'reminder_settings.g.dart';

/// Reserved `slotId` used to store the global meal-plan reminder configuration
/// (master switch + lead time before each meal slot).
const String planReminderGlobalSlotId = '__global__';

/// Valid lead times (in minutes) before a meal slot's scheduled time.
const List<int> allowedPlanReminderLeadMinutes = [0, 10, 15, 30, 60];

/// Valid lead times (in minutes) for the water reminder before each meal.
const List<int> allowedWaterMealLeadMinutes = [15, 30, 45, 60];

/// Valid amounts (in ml) for a water reminder tied to meals.
const List<int> allowedWaterMealMl = [200, 300, 400, 500];

const int defaultWaterMealLeadMinutes = 30;
const int defaultWaterMealMl = 300;

/// Bounds for the user's bottle size, in ml.
const int minBottleMl = 100;
const int maxBottleMl = 3000;

/// Valid intervals (in minutes) between water reminders.
const List<int> allowedWaterReminderIntervals = [60, 120, 180];

/// Default daily water target in milliliters.
const int defaultWaterDailyGoalMl = 2500;

/// Bounds for the daily water target the user can set, in ml.
const int minWaterDailyGoalMl = 500;
const int maxWaterDailyGoalMl = 6000;

@collection
class PlanReminderSetting {
  Id id = Isar.autoIncrement;

  /// Meal slot ID from the active plan, or [planReminderGlobalSlotId] for the
  /// global master switch and lead-time configuration.
  @Index(unique: true)
  late String slotId;

  bool enabled = false;

  /// Minutes before the scheduled slot time (0, 10, 15, 30 or 60).
  /// Stored on the [planReminderGlobalSlotId] record; defaults to 0.
  int leadMinutes = 0;

  /// Several lead times per meal, on the [planReminderGlobalSlotId] record.
  /// Null or empty falls back to `[leadMinutes]`.
  List<int>? leadMinutesList;

  /// Own time of the meal in minutes since midnight, on a per-slot record.
  /// Null keeps the time written in the plan.
  int? customTimeMinutes;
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

  /// Remind before each meal of the active plan instead of at a fixed interval.
  bool beforeMeals = false;

  /// Minutes before each meal for the water reminder (null = 30).
  int? mealLeadMinutes;

  /// Amount of the water reminder in ml (null = 300).
  int? mealMl;

  /// Minutes since midnight of the wake-up reminder (null = off).
  int? wakeMinutes;

  /// Size of the user's bottle in ml (null = not defined).
  int? bottleMl;
}
