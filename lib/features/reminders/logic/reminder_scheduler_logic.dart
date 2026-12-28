import 'package:timezone/timezone.dart' as tz;

import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';
import '../models/reminder_settings.dart';

/// Exclusive deterministic notification ID range for meal-plan reminders.
/// Leaves IDs 1..2 (legacy/system) and 20000..29999 (water) untouched.
const int planReminderIdMin = 10000;
const int planReminderIdMax = 10999;

/// Exclusive deterministic notification ID range for water reminders.
const int waterReminderIdMin = 20000;
const int waterReminderIdMax = 29999;

const int defaultReminderHorizonDays = 7;

class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.scheduledLocalTime,
    required this.title,
    required this.body,
    required this.payload,
  });

  final int id;
  final DateTime scheduledLocalTime;
  final String title;
  final String body;
  final String payload;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledReminder &&
          id == other.id &&
          scheduledLocalTime == other.scheduledLocalTime &&
          title == other.title &&
          body == other.body &&
          payload == other.payload;

  @override
  int get hashCode => Object.hash(id, scheduledLocalTime, title, body, payload);

  @override
  String toString() =>
      'ScheduledReminder(id: $id, at: $scheduledLocalTime, title: $title, '
      'body: $body, payload: $payload)';
}

/// Converts a local wall-clock [DateTime] to the exact corresponding UTC
/// [tz.TZDateTime] instant, avoiding the need to query the OS timezone name.
tz.TZDateTime localDateTimeToUtcTz(DateTime localTime) {
  return tz.TZDateTime.from(localTime, tz.UTC);
}

/// Formats milliliters in pt-BR style (e.g., `1250` → `'1.250 ml'`).
String formatMlPtBr(int ml) {
  final absStr = ml.abs().toString();
  final buffer = StringBuffer();
  if (ml < 0) buffer.write('-');
  for (var i = 0; i < absStr.length; i++) {
    final remaining = absStr.length - i;
    if (i > 0 && remaining % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(absStr[i]);
  }
  return '$buffer ml';
}

/// Formats the predicted meal selection for [slot] into a concise notification
/// body string.
String formatPlanSlotReminderBody({
  required PlanSlot slot,
  required PlanSelection selection,
}) {
  final variant = slot.variantById(selection.variantId) ?? slot.variants.first;
  final options = selectedOptionsForVariant(
    variant: variant,
    selection: selection.groups,
  );
  if (options.isEmpty) {
    return variant.label;
  }
  if (options.length == 1) {
    final only = options.first;
    return '${only.label} · ${only.measure}';
  }
  return options.map((o) => o.label).join(' · ');
}

/// Pure function that computes one-shot meal-plan reminders for the next
/// [daysAhead] days (default 7).
///
/// Rules:
/// - Returns empty when `!masterEnabled` or `daysAhead <= 0`.
/// - Skips slots disabled in [slotEnabled] (missing slot defaults to enabled).
/// - Subtracts [leadMinutes] from the slot's local wall-clock time.
/// - Skips instants `<= now`.
/// - For `dayOffset == 0`, skips slots already present in [loggedSlotIdsToday]
///   while preserving future days.
/// - Deterministic ID: `10000 + dayOffset * 100 + slotIndex`.
List<ScheduledReminder> computePlanReminderSchedule({
  required PlanDoc plan,
  required bool masterEnabled,
  required Map<String, bool> slotEnabled,
  required int leadMinutes,
  required Map<String, String> slotBodies,
  required Set<String> loggedSlotIdsToday,
  required DateTime now,
  int daysAhead = defaultReminderHorizonDays,
}) {
  if (!masterEnabled || daysAhead <= 0 || plan.slots.isEmpty) {
    return const [];
  }

  final safeLead = leadMinutes < 0 ? 0 : leadMinutes;
  final maxDays = daysAhead > 10 ? 10 : daysAhead;
  final reminders = <ScheduledReminder>[];

  for (var dayOffset = 0; dayOffset < maxDays; dayOffset++) {
    for (var slotIndex = 0; slotIndex < plan.slots.length; slotIndex++) {
      final slot = plan.slots[slotIndex];
      if (slotEnabled[slot.id] == false) continue;
      if (dayOffset == 0 && loggedSlotIdsToday.contains(slot.id)) continue;

      final slotLocalTime = DateTime(
        now.year,
        now.month,
        now.day + dayOffset,
        slot.hour,
        slot.minute,
      );
      final fireAt = slotLocalTime.subtract(Duration(minutes: safeLead));
      if (!fireAt.isAfter(now)) continue;

      final id = planReminderIdMin + dayOffset * 100 + slotIndex;
      if (id > planReminderIdMax) continue;

      final rawBody = (slotBodies[slot.id] ?? '').trim();
      final body = rawBody.isNotEmpty
          ? rawBody
          : 'Hora de registrar sua refeição no GEMA';

      reminders.add(
        ScheduledReminder(
          id: id,
          scheduledLocalTime: fireAt,
          title: '${slot.label} · ${slot.time}',
          body: body,
          payload: '/plan?slot=${slot.id}',
        ),
      );
    }
  }

  return reminders;
}

/// Pure function that computes one-shot hydration reminders for the next
/// [daysAhead] days (default 7).
///
/// Rules:
/// - Returns empty when `!setting.enabled`, `intervalMinutes <= 0`,
///   `daysAhead <= 0`, or the active window is inverted (`end < start`).
/// - Generates slots from `[start, end]` inclusive stepping by
///   `setting.intervalMinutes`.
/// - For `dayOffset == 0`, omits all remaining reminders for today once
///   `todayWaterMl >= setting.dailyGoalMl`; future days stay scheduled.
/// - Skips instants `<= now`.
/// - Deterministic ID: `20000 + dayOffset * 100 + slotIdx`.
List<ScheduledReminder> computeWaterReminderSchedule({
  required WaterReminderSetting setting,
  required int todayWaterMl,
  required DateTime now,
  int daysAhead = defaultReminderHorizonDays,
}) {
  if (!setting.enabled || daysAhead <= 0 || setting.intervalMinutes <= 0) {
    return const [];
  }

  final startTotalMinutes = setting.startHour * 60 + setting.startMinute;
  final endTotalMinutes = setting.endHour * 60 + setting.endMinute;
  if (endTotalMinutes < startTotalMinutes) {
    return const [];
  }

  final reminders = <ScheduledReminder>[];

  for (var dayOffset = 0; dayOffset < daysAhead; dayOffset++) {
    if (dayOffset == 0 && todayWaterMl >= setting.dailyGoalMl) {
      continue;
    }

    final remainingTodayMl = setting.dailyGoalMl - todayWaterMl;
    final body = dayOffset == 0
        ? 'Faltam ${formatMlPtBr(remainingTodayMl)} para sua meta de hoje'
        : 'Mantenha a hidratação — meta diária de ${formatMlPtBr(setting.dailyGoalMl)}';

    var slotIdx = 0;
    for (
      var minutes = startTotalMinutes;
      minutes <= endTotalMinutes && slotIdx < 100;
      minutes += setting.intervalMinutes, slotIdx++
    ) {
      final fireAt = DateTime(
        now.year,
        now.month,
        now.day + dayOffset,
        minutes ~/ 60,
        minutes % 60,
      );
      if (!fireAt.isAfter(now)) continue;

      final id = waterReminderIdMin + dayOffset * 100 + slotIdx;
      if (id > waterReminderIdMax) continue;

      reminders.add(
        ScheduledReminder(
          id: id,
          scheduledLocalTime: fireAt,
          title: 'Hora de beber água 💧',
          body: body,
          payload: '/home',
        ),
      );
    }
  }

  return reminders;
}
