import 'package:timezone/timezone.dart' as tz;

import '../../../core/utils/text_normalization.dart';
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

/// Meal reminders per day use `slotIndex * 5 + leadIndex`, so a day takes at
/// most 20 slots with 5 lead times each.
const int maxReminderSlotsPerDay = 20;
const int maxReminderLeadsPerSlot = 5;

/// Offsets inside a day's block of 100 water ids: the fixed interval uses
/// 0..49, meals 50..69 and the wake-up reminder 99.
const int _waterIntervalSlotsPerDay = 50;
const int _waterMealIdOffset = 50;
const int _waterWakeIdOffset = 99;

/// Largest amount a single "Bebi" action may register, in ml.
const int maxDrankMl = 3000;

bool isValidDrankMl(int ml) => ml >= 1 && ml <= maxDrankMl;

bool isValidBottleMl(int ml) => ml >= minBottleMl && ml <= maxBottleMl;

/// Lead times in effect: [list] filtered to the allowed values, sorted and
/// without repeats, or `[fallback]` (never below 0) when nothing valid is left.
List<int> effectiveLeadMinutes(List<int>? list, int fallback) {
  final valid = {
    for (final lead in list ?? const <int>[])
      if (allowedPlanReminderLeadMinutes.contains(lead)) lead,
  }.toList()..sort();
  if (valid.isNotEmpty) return valid;
  return [fallback < 0 ? 0 : fallback];
}

/// "10 min", "1 h" or "90 min" for a lead time.
String formatLeadMinutes(int minutes) => minutes == 60 ? '1 h' : '$minutes min';

/// Payload of a water reminder: the amount its "Bebi" action registers and,
/// when the user has a bottle, the bottle size for the "Bebi 1 garrafa" action.
String waterReminderPayload(int ml, {int? bottleMl}) =>
    '/home?water=$ml${bottleMl == null ? '' : '&bottle=$bottleMl'}';

/// Reads [waterReminderPayload]; null when it is another route or the amount is
/// not valid. A broken bottle only drops the bottle.
({int water, int? bottle})? parseWaterPayload(String? payload) {
  if (payload == null) return null;
  final uri = Uri.tryParse(payload);
  if (uri == null || uri.path != '/home') return null;
  final water = int.tryParse(uri.queryParameters['water'] ?? '');
  if (water == null || !isValidDrankMl(water)) return null;
  final bottle = int.tryParse(uri.queryParameters['bottle'] ?? '');
  return (
    water: water,
    bottle: bottle != null && isValidBottleMl(bottle) ? bottle : null,
  );
}

/// What the plan's guidelines ask for in water.
class WaterGuideline {
  const WaterGuideline({this.mealMl, this.mealLeadMinutes, this.wakeMl});

  static const none = WaterGuideline();

  /// Amount to drink before each meal, in ml.
  final int? mealMl;

  /// How long before each meal, in minutes.
  final int? mealLeadMinutes;

  /// Amount to drink on waking (the lower end of a range), in ml.
  final int? wakeMl;

  bool get isEmpty => mealMl == null && wakeMl == null;
}

final _beforeMealsRegex = RegExp(
  r'antes\s+(?:de\s+cada|das|de\s+todas\s+as)\s+(?:principais\s+)?refeic',
);
final _mlRegex = RegExp(r'(\d{2,4})(?:\s*(?:a|ate|-|ou)\s*\d{2,4})?\s*ml\b');
final _minutesRegex = RegExp(r'(\d{1,3})\s*min');

/// Reads "300 ml cerca de 30 minutos antes de cada refeição" and "300 a 500 ml
/// ao acordar" out of the plan's [guidelines].
WaterGuideline parseWaterGuideline(List<PlanGuideline> guidelines) {
  int? mealMl;
  int? lead;
  int? wakeMl;
  for (final guideline in guidelines) {
    for (final item in guideline.items) {
      final sentences = normalizeText(
        item,
      ).split(RegExp(r'[.;\n]|\s+e\s+(?=\d)'));
      for (final sentence in sentences) {
        final ml = int.tryParse(_mlRegex.firstMatch(sentence)?.group(1) ?? '');
        if (ml == null || ml < 50 || ml > maxDrankMl) continue;
        if (sentence.contains('ao acordar')) {
          wakeMl ??= ml;
        } else if (_beforeMealsRegex.hasMatch(sentence)) {
          mealMl ??= ml;
          lead ??= _leadFromSentence(sentence);
        }
      }
    }
  }
  return WaterGuideline(mealMl: mealMl, mealLeadMinutes: lead, wakeMl: wakeMl);
}

int? _leadFromSentence(String sentence) {
  if (sentence.contains('meia hora')) return 30;
  if (RegExp(r'\b(?:1|uma)\s*hora').hasMatch(sentence)) return 60;
  final minutes = int.tryParse(
    _minutesRegex.firstMatch(sentence)?.group(1) ?? '',
  );
  return minutes != null && minutes >= 1 && minutes <= 180 ? minutes : null;
}

/// "300 ml", or "1 garrafa (650 ml)" when [ml] is the user's bottle.
String formatWaterAmount(int ml, int? bottleMl) =>
    ml == bottleMl ? '1 garrafa (${formatMlPtBr(ml)})' : formatMlPtBr(ml);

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
/// - One reminder per lead time of [effectiveLeadMinutes]([leadMinutesList],
///   [leadMinutes]), each fired that many minutes before the slot's wall-clock
///   time. A lead that crosses midnight lands on the previous day.
/// - Skips instants `<= now`.
/// - For `dayOffset == 0`, skips slots already present in [loggedSlotIdsToday]
///   while preserving future days.
/// - Deterministic ID: `10000 + dayOffset * 100 + slotIndex * 5 + leadIndex`,
///   for up to [maxReminderSlotsPerDay] slots.
List<ScheduledReminder> computePlanReminderSchedule({
  required PlanDoc plan,
  required bool masterEnabled,
  required Map<String, bool> slotEnabled,
  required int leadMinutes,
  List<int>? leadMinutesList,
  required Map<String, String> slotBodies,
  required Set<String> loggedSlotIdsToday,
  required DateTime now,
  int daysAhead = defaultReminderHorizonDays,
}) {
  if (!masterEnabled || daysAhead <= 0 || plan.slots.isEmpty) {
    return const [];
  }

  final leads = effectiveLeadMinutes(leadMinutesList, leadMinutes);
  final maxDays = daysAhead > 10 ? 10 : daysAhead;
  final slotCount = plan.slots.length < maxReminderSlotsPerDay
      ? plan.slots.length
      : maxReminderSlotsPerDay;
  final reminders = <ScheduledReminder>[];

  for (var dayOffset = 0; dayOffset < maxDays; dayOffset++) {
    for (var slotIndex = 0; slotIndex < slotCount; slotIndex++) {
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
      final rawBody = (slotBodies[slot.id] ?? '').trim();
      final body = rawBody.isNotEmpty
          ? rawBody
          : 'Hora de registrar sua refeição no GEMA';

      for (var leadIndex = 0; leadIndex < leads.length; leadIndex++) {
        if (leadIndex >= maxReminderLeadsPerSlot) break;
        final lead = leads[leadIndex];
        final fireAt = slotLocalTime.subtract(Duration(minutes: lead));
        if (!fireAt.isAfter(now)) continue;

        final id =
            planReminderIdMin +
            dayOffset * 100 +
            slotIndex * maxReminderLeadsPerSlot +
            leadIndex;
        if (id > planReminderIdMax) continue;

        reminders.add(
          ScheduledReminder(
            id: id,
            scheduledLocalTime: fireAt,
            title: lead > 0
                ? '${slot.label} · ${slot.time} · em ${formatLeadMinutes(lead)}'
                : '${slot.label} · ${slot.time}',
            body: body,
            payload: '/plan?slot=${slot.id}',
          ),
        );
      }
    }
  }

  return reminders;
}

/// Pure function that computes one-shot hydration reminders for the next
/// [daysAhead] days (default 7).
///
/// Rules:
/// - Returns empty when `!setting.enabled` or `daysAhead <= 0`.
/// - With `setting.beforeMeals` and a [plan] with meals: one reminder per meal,
///   `mealLeadMinutes` before it (ids `+50..+69` of the day). Today it skips
///   meals in [loggedSlotIdsToday]. Without a plan it falls back to the
///   interval.
/// - Interval mode: from `[start, end]` inclusive stepping by
///   `setting.intervalMinutes` (nothing when the window is inverted or the
///   interval is not positive), ids `+0..+49`.
/// - `setting.wakeMinutes` adds a wake-up reminder (id `+99`) in either mode.
/// - For `dayOffset == 0`, omits everything once
///   `todayWaterMl >= setting.dailyGoalMl`; future days stay scheduled.
/// - Skips instants `<= now`.
/// - Every payload carries the amount of its "Bebi" action (see
///   [waterReminderPayload]).
/// - Deterministic ID: `20000 + dayOffset * 100 + offset`.
List<ScheduledReminder> computeWaterReminderSchedule({
  required WaterReminderSetting setting,
  required int todayWaterMl,
  required DateTime now,
  int daysAhead = defaultReminderHorizonDays,
  PlanDoc? plan,
  Set<String> loggedSlotIdsToday = const {},
}) {
  if (!setting.enabled || daysAhead <= 0) return const [];

  final bottleMl = setting.bottleMl;
  final configuredMl = setting.mealMl;
  final mealMl = configuredMl != null && isValidDrankMl(configuredMl)
      ? configuredMl
      : defaultWaterMealMl;
  final mealLead = setting.mealLeadMinutes ?? defaultWaterMealLeadMinutes;
  final payload = waterReminderPayload(mealMl, bottleMl: bottleMl);
  final amount = formatWaterAmount(mealMl, bottleMl);

  final slots = plan?.slots ?? const <PlanSlot>[];
  final mealMode = setting.beforeMeals && slots.isNotEmpty;

  final startTotalMinutes = setting.startHour * 60 + setting.startMinute;
  final endTotalMinutes = setting.endHour * 60 + setting.endMinute;
  final intervalOk =
      !mealMode &&
      setting.intervalMinutes > 0 &&
      endTotalMinutes >= startTotalMinutes;

  final wake = setting.wakeMinutes;
  final wakeOk = wake != null && wake >= 0 && wake < 24 * 60;

  final reminders = <ScheduledReminder>[];

  void add(int dayOffset, int offset, DateTime fireAt, String body) {
    if (!fireAt.isAfter(now)) return;
    final id = waterReminderIdMin + dayOffset * 100 + offset;
    if (id > waterReminderIdMax) return;
    reminders.add(
      ScheduledReminder(
        id: id,
        scheduledLocalTime: fireAt,
        title: 'Hora de beber água 💧',
        body: body,
        payload: payload,
      ),
    );
  }

  for (var dayOffset = 0; dayOffset < daysAhead; dayOffset++) {
    if (dayOffset == 0 && todayWaterMl >= setting.dailyGoalMl) {
      continue;
    }

    DateTime at(int minutes) => DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      minutes ~/ 60,
      minutes % 60,
    );

    if (mealMode) {
      final count = slots.length < maxReminderSlotsPerDay
          ? slots.length
          : maxReminderSlotsPerDay;
      for (var slotIndex = 0; slotIndex < count; slotIndex++) {
        final slot = slots[slotIndex];
        if (dayOffset == 0 && loggedSlotIdsToday.contains(slot.id)) continue;
        add(
          dayOffset,
          _waterMealIdOffset + slotIndex,
          at(slot.timeMinutes).subtract(Duration(minutes: mealLead)),
          'Beba $amount agora. ${slot.label} às ${slot.time}.',
        );
      }
    }

    if (intervalOk) {
      final remainingTodayMl = setting.dailyGoalMl - todayWaterMl;
      final body = dayOffset == 0
          ? 'Faltam ${formatMlPtBr(remainingTodayMl)} para sua meta de hoje'
          : 'Mantenha a hidratação — meta diária de ${formatMlPtBr(setting.dailyGoalMl)}';
      var slotIdx = 0;
      for (
        var minutes = startTotalMinutes;
        minutes <= endTotalMinutes && slotIdx < _waterIntervalSlotsPerDay;
        minutes += setting.intervalMinutes, slotIdx++
      ) {
        add(dayOffset, slotIdx, at(minutes), body);
      }
    }

    if (wakeOk) {
      add(
        dayOffset,
        _waterWakeIdOffset,
        at(wake),
        'Ao acordar, beba $amount de água.',
      );
    }
  }

  return reminders;
}
