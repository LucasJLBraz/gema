import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:gema/core/notifications/notification_service.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/reminders/logic/reminder_scheduler_logic.dart';
import 'package:gema/features/reminders/models/reminder_settings.dart';

PlanDoc _loadFixturePlan() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  final parsed = parsePlanJson(raw);
  if (!parsed.isValid || parsed.doc == null) {
    throw StateError('Fixture meal_plan_sample.json is invalid');
  }
  return parsed.doc!;
}

void main() {
  final plan = _loadFixturePlan();

  group('computePlanReminderSchedule', () {
    const bodies = {'cafe': 'Pão francês · Ovos', 'jantar': 'Frango · Folhas'};

    test('returns empty when master switch is disabled', () {
      final result = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: false,
        slotEnabled: const {'cafe': true, 'jantar': true},
        leadMinutes: 0,
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: DateTime(2026, 12, 28, 7, 0),
      );
      expect(result, isEmpty);
    });

    test('skips slots whose fire time today is <= now', () {
      // Fixture slots: cafe 08:00, jantar 18:00
      final now = DateTime(
        2026,
        12,
        28,
        8,
        0,
      ); // exact 08:00 -> skip cafe today
      final result = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: true,
        slotEnabled: const {'cafe': true, 'jantar': true},
        leadMinutes: 0,
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: now,
        daysAhead: 2,
      );

      expect(result, hasLength(3));
      // Day 0: only jantar
      expect(result[0].id, 10005);
      expect(result[0].scheduledLocalTime, DateTime(2026, 12, 28, 18, 0));
      expect(result[0].title, 'Jantar · 18:00');
      expect(result[0].body, 'Frango · Folhas');
      expect(result[0].payload, '/plan?slot=jantar');

      // Day 1: both cafe and jantar
      expect(result[1].id, 10100);
      expect(result[1].scheduledLocalTime, DateTime(2026, 12, 29, 8, 0));
      expect(result[1].title, 'Café da manhã · 08:00');
      expect(result[1].body, 'Pão francês · Ovos');
      expect(result[1].payload, '/plan?slot=cafe');

      expect(result[2].id, 10105);
      expect(result[2].scheduledLocalTime, DateTime(2026, 12, 29, 18, 0));
    });

    test(
      'skips slot already logged today while preserving tomorrow and future days',
      () {
        final now = DateTime(2026, 12, 28, 7, 0);
        final result = computePlanReminderSchedule(
          plan: plan,
          masterEnabled: true,
          slotEnabled: const {'cafe': true, 'jantar': true},
          leadMinutes: 0,
          slotBodies: bodies,
          loggedSlotIdsToday: const {'cafe'},
          now: now,
          daysAhead: 3,
        );

        // Day 0 has only jantar; Days 1 and 2 have both cafe & jantar => 5 total
        expect(result, hasLength(5));
        expect(result.any((r) => r.id == 10000), isFalse);
        expect(result.any((r) => r.id == 10005), isTrue);
        expect(result.any((r) => r.id == 10100), isTrue);
        expect(result.any((r) => r.id == 10200), isTrue);
      },
    );

    test('skips individually disabled slot across all days', () {
      final now = DateTime(2026, 12, 28, 7, 0);
      final result = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: true,
        slotEnabled: const {'cafe': true, 'jantar': false},
        leadMinutes: 0,
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: now,
        daysAhead: 7,
      );

      expect(result, hasLength(7));
      expect(result.every((r) => r.payload == '/plan?slot=cafe'), isTrue);
    });

    test('applies leadMinutes (0, 10, 15, 30, 60) accurately', () {
      final now = DateTime(2026, 12, 28, 7, 45);
      for (final lead in allowedPlanReminderLeadMinutes) {
        final result = computePlanReminderSchedule(
          plan: plan,
          masterEnabled: true,
          slotEnabled: const {'cafe': true, 'jantar': true},
          leadMinutes: lead,
          slotBodies: bodies,
          loggedSlotIdsToday: const {},
          now: now,
          daysAhead: 2,
        );

        // At 07:45, cafe (08:00):
        // lead=0  -> 08:00 (after 07:45 -> included)
        // lead=10 -> 07:50 (after 07:45 -> included)
        // lead=15 -> 07:45 (== now      -> skipped)
        // lead=30 -> 07:30 (< now       -> skipped)
        // lead=60 -> 07:00 (< now       -> skipped)
        final hasCafeToday = result.any((r) => r.id == 10000);
        if (lead == 0 || lead == 10) {
          expect(hasCafeToday, isTrue, reason: 'lead=$lead');
          final cafeToday = result.firstWhere((r) => r.id == 10000);
          expect(
            cafeToday.scheduledLocalTime,
            DateTime(2026, 12, 28, 8, 0).subtract(Duration(minutes: lead)),
          );
        } else {
          expect(hasCafeToday, isFalse, reason: 'lead=$lead');
        }

        final jantarTomorrow = result.firstWhere((r) => r.id == 10105);
        expect(
          jantarTomorrow.scheduledLocalTime,
          DateTime(2026, 12, 29, 18, 0).subtract(Duration(minutes: lead)),
        );
      }
    });

    test('handles month and year rollover cleanly across 7 days', () {
      final now = DateTime(2026, 12, 30, 7, 0);
      final result = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: true,
        slotEnabled: const {'cafe': true, 'jantar': true},
        leadMinutes: 0,
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: now,
        daysAhead: 7,
      );

      expect(result, hasLength(14));
      final dates = result
          .where((r) => r.payload == '/plan?slot=cafe')
          .map((r) => r.scheduledLocalTime)
          .toList();
      expect(dates, [
        DateTime(2026, 12, 30, 8, 0),
        DateTime(2026, 12, 31, 8, 0),
        DateTime(2027, 1, 1, 8, 0),
        DateTime(2027, 1, 2, 8, 0),
        DateTime(2027, 1, 3, 8, 0),
        DateTime(2027, 1, 4, 8, 0),
        DateTime(2027, 1, 5, 8, 0),
      ]);

      // February -> March rollover (non-leap year 2026)
      final febResult = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: true,
        slotEnabled: const {'cafe': true, 'jantar': false},
        leadMinutes: 0,
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: DateTime(2026, 2, 27, 7, 0),
        daysAhead: 3,
      );
      expect(febResult.map((r) => r.scheduledLocalTime).toList(), [
        DateTime(2026, 2, 27, 8, 0),
        DateTime(2026, 2, 28, 8, 0),
        DateTime(2026, 3, 1, 8, 0),
      ]);
    });

    test(
      'generates unique deterministic IDs in 10000..10999 without colliding with 1, 2 or water range',
      () {
        final planReminders = computePlanReminderSchedule(
          plan: plan,
          masterEnabled: true,
          slotEnabled: const {'cafe': true, 'jantar': true},
          leadMinutes: 0,
          slotBodies: bodies,
          loggedSlotIdsToday: const {},
          now: DateTime(2026, 12, 28, 7, 0),
        );
        final waterReminders = computeWaterReminderSchedule(
          setting: WaterReminderSetting()..enabled = true,
          todayWaterMl: 0,
          now: DateTime(2026, 12, 28, 7, 0),
        );

        final planIds = planReminders.map((r) => r.id).toSet();
        final waterIds = waterReminders.map((r) => r.id).toSet();

        expect(planIds.length, planReminders.length);
        expect(waterIds.length, waterReminders.length);
        expect(planIds.intersection({1, 2}), isEmpty);
        expect(waterIds.intersection({1, 2}), isEmpty);
        expect(planIds.intersection(waterIds), isEmpty);
        expect(
          planIds.every(
            (id) => id >= planReminderIdMin && id <= planReminderIdMax,
          ),
          isTrue,
        );
        expect(
          waterIds.every(
            (id) => id >= waterReminderIdMin && id <= waterReminderIdMax,
          ),
          isTrue,
        );
      },
    );

    test(
      'several leads give one reminder each with their own id and title',
      () {
        final result = computePlanReminderSchedule(
          plan: plan,
          masterEnabled: true,
          slotEnabled: const {},
          leadMinutes: 0,
          leadMinutesList: const [30, 0, 10, 10],
          slotBodies: bodies,
          loggedSlotIdsToday: const {},
          now: DateTime(2026, 12, 28, 7, 0),
          daysAhead: 1,
        );

        // Sorted and de-duplicated: 0, 10, 30. Two meals -> six reminders.
        expect(result.map((r) => r.id).toList(), [
          10000, 10001, 10002, // cafe: na hora, 10 min, 30 min
          10005, 10006, 10007, // jantar
        ]);
        expect(result[0].title, 'Café da manhã · 08:00');
        expect(result[1].title, 'Café da manhã · 08:00 · em 10 min');
        expect(result[1].scheduledLocalTime, DateTime(2026, 12, 28, 7, 50));
        expect(result[2].title, 'Café da manhã · 08:00 · em 30 min');
        expect(result[2].scheduledLocalTime, DateTime(2026, 12, 28, 7, 30));
      },
    );

    test('lead 60 reads "em 1 h" and null or empty lists use leadMinutes', () {
      final hour = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: true,
        slotEnabled: const {},
        leadMinutes: 0,
        leadMinutesList: const [60],
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: DateTime(2026, 12, 28, 6, 0),
        daysAhead: 1,
      );
      expect(hour.first.title, 'Café da manhã · 08:00 · em 1 h');
      expect(hour.first.scheduledLocalTime, DateTime(2026, 12, 28, 7, 0));

      for (final list in <List<int>?>[
        null,
        const [],
        const [7],
      ]) {
        final result = computePlanReminderSchedule(
          plan: plan,
          masterEnabled: true,
          slotEnabled: const {},
          leadMinutes: 15,
          leadMinutesList: list,
          slotBodies: bodies,
          loggedSlotIdsToday: const {},
          now: DateTime(2026, 12, 28, 6, 0),
          daysAhead: 1,
        );
        expect(result.first.scheduledLocalTime, DateTime(2026, 12, 28, 7, 45));
        expect(result, hasLength(2), reason: '$list');
      }
    });

    test('skips only the leads already in the past, keeping ids stable', () {
      final result = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: true,
        slotEnabled: const {},
        leadMinutes: 0,
        leadMinutesList: const [0, 15, 30],
        slotBodies: bodies,
        loggedSlotIdsToday: const {},
        now: DateTime(2026, 12, 28, 7, 40),
        daysAhead: 1,
      );
      // Cafe at 08:00: 07:30 is past, 07:45 and 08:00 remain.
      final cafe = result.where((r) => r.payload.endsWith('cafe')).toList();
      expect(cafe.map((r) => r.id).toList(), [10000, 10001]);
    });

    test(
      'uses ids inside the range for the 7-day, 20-slot, 5-lead worst case',
      () {
        final template = plan.slots.first;
        final many = PlanDoc(
          format: plan.format,
          schemaVersion: plan.schemaVersion,
          planId: plan.planId,
          revision: plan.revision,
          name: plan.name,
          foods: plan.foods,
          slots: [
            for (var i = 0; i < 22; i++)
              PlanSlot(
                id: 's$i',
                label: 'Refeição $i',
                time: formatClockMinutes(300 + i * 40),
                timeMinutes: 300 + i * 40,
                emoji: template.emoji,
                variants: template.variants,
                notes: const [],
              ),
          ],
          guidelines: plan.guidelines,
        );
        final result = computePlanReminderSchedule(
          plan: many,
          masterEnabled: true,
          slotEnabled: const {},
          leadMinutes: 0,
          leadMinutesList: allowedPlanReminderLeadMinutes,
          slotBodies: const {},
          loggedSlotIdsToday: const {},
          now: DateTime(2026, 12, 28, 0, 0),
          daysAhead: 10,
        );
        final ids = result.map((r) => r.id).toList();
        expect(ids.toSet(), hasLength(ids.length));
        expect(
          ids.every((id) => id >= planReminderIdMin && id <= planReminderIdMax),
          isTrue,
        );
        // 20 slots x 5 leads x 10 days; the 21st and 22nd slots are dropped.
        expect(ids, hasLength(1000));
      },
    );

    test(
      'a lead that crosses midnight moves to the day before and skips past',
      () {
        final late = applySlotTimes(plan, const {'cafe': 10});
        final result = computePlanReminderSchedule(
          plan: late,
          masterEnabled: true,
          slotEnabled: const {},
          leadMinutes: 30,
          slotBodies: bodies,
          loggedSlotIdsToday: const {},
          now: DateTime(2026, 12, 28, 7, 0),
          daysAhead: 2,
        );
        // 00:10 of day 0 minus 30 min is yesterday: past, skipped.
        // 00:10 of day 1 minus 30 min is 23:40 of day 0: still ahead.
        final cafe = result.where((r) => r.payload.endsWith('cafe')).toList();
        expect(cafe, hasLength(1));
        expect(cafe.single.scheduledLocalTime, DateTime(2026, 12, 28, 23, 40));
        expect(cafe.single.id, 10100);
      },
    );

    test(
      'custom meal times reorder ids and the logged-slot skip follows the id',
      () {
        final moved = applySlotTimes(plan, const {'cafe': 20 * 60});
        final result = computePlanReminderSchedule(
          plan: moved,
          masterEnabled: true,
          slotEnabled: const {},
          leadMinutes: 0,
          slotBodies: bodies,
          loggedSlotIdsToday: const {'cafe'},
          now: DateTime(2026, 12, 28, 7, 0),
          daysAhead: 2,
        );
        // jantar (18:00) is now slot 0, cafe (20:00) slot 1.
        expect(result.map((r) => r.id).toList(), [10000, 10100, 10105]);
        expect(result[2].title, 'Café da manhã · 20:00');
      },
    );

    test(
      'formatPlanSlotReminderBody formats single and multi-option slots',
      () {
        final cafe = plan.slotById('cafe')!;
        final cafeSelection = defaultSelectionForVariant(cafe.variants.first);
        expect(
          formatPlanSlotReminderBody(slot: cafe, selection: cafeSelection),
          'Pão francês · Ovos',
        );

        final jantar = plan.slotById('jantar')!;
        final lancheSelection = defaultSelectionForVariant(jantar.variants[1]);
        expect(
          formatPlanSlotReminderBody(slot: jantar, selection: lancheSelection),
          'Pão francês · 1 unidade (50 g)',
        );
      },
    );
  });

  group('computeWaterReminderSchedule', () {
    test('returns empty when disabled or active window is inverted', () {
      final disabled = WaterReminderSetting()..enabled = false;
      expect(
        computeWaterReminderSchedule(
          setting: disabled,
          todayWaterMl: 0,
          now: DateTime(2026, 12, 28, 8, 0),
        ),
        isEmpty,
      );

      final inverted = WaterReminderSetting()
        ..enabled = true
        ..startHour = 21
        ..endHour = 9;
      expect(
        computeWaterReminderSchedule(
          setting: inverted,
          todayWaterMl: 0,
          now: DateTime(2026, 12, 28, 8, 0),
        ),
        isEmpty,
      );
    });

    test(
      'schedules 1h, 2h and 3h intervals within active window [09:00, 21:00]',
      () {
        final now = DateTime(2026, 12, 28, 8, 0);

        // 09:00..21:00 inclusive:
        // 1h -> 13 reminders/day (9,10,11,12,13,14,15,16,17,18,19,20,21)
        // 2h -> 7 reminders/day  (9,11,13,15,17,19,21)
        // 3h -> 5 reminders/day  (9,12,15,18,21)
        final expectedPerDay = {60: 13, 120: 7, 180: 5};
        for (final entry in expectedPerDay.entries) {
          final setting = WaterReminderSetting()
            ..enabled = true
            ..intervalMinutes = entry.key
            ..startHour = 9
            ..startMinute = 0
            ..endHour = 21
            ..endMinute = 0
            ..dailyGoalMl = 2500;

          final result = computeWaterReminderSchedule(
            setting: setting,
            todayWaterMl: 1250,
            now: now,
            daysAhead: 2,
          );

          expect(
            result,
            hasLength(entry.value * 2),
            reason: 'interval=${entry.key} min',
          );
          expect(result.first.title, 'Hora de beber água 💧');
          expect(result.first.body, 'Faltam 1.250 ml para sua meta de hoje');
          expect(result.first.payload, '/home?water=300');

          final firstTomorrow = result[entry.value];
          expect(
            firstTomorrow.body,
            'Mantenha a hidratação — meta diária de 2.500 ml',
          );
          expect(firstTomorrow.id, 20100);
          expect(firstTomorrow.payload, '/home?water=300');
        }
      },
    );

    test(
      'cancels all remaining reminders today when dailyGoalMl is reached, keeping tomorrow',
      () {
        final setting = WaterReminderSetting()
          ..enabled = true
          ..intervalMinutes = 120
          ..startHour = 9
          ..endHour = 21
          ..dailyGoalMl = 2500;

        final now = DateTime(2026, 12, 28, 12, 0);
        final reached = computeWaterReminderSchedule(
          setting: setting,
          todayWaterMl: 2500,
          now: now,
          daysAhead: 2,
        );

        // Today omitted completely; tomorrow has all 7 slots (09:00..21:00)
        expect(reached, hasLength(7));
        expect(
          reached.every((r) => r.scheduledLocalTime.day == 29 && r.id >= 20100),
          isTrue,
        );

        // Exceeded goal also omits today
        final exceeded = computeWaterReminderSchedule(
          setting: setting,
          todayWaterMl: 3000,
          now: now,
          daysAhead: 2,
        );
        expect(exceeded, hasLength(7));
      },
    );

    test('skips past times today and keeps deterministic slot indices', () {
      final setting = WaterReminderSetting()
        ..enabled = true
        ..intervalMinutes = 120
        ..startHour = 9
        ..endHour = 21
        ..dailyGoalMl = 2500;

      // At 15:00, 09:00(0), 11:00(1), 13:00(2), 15:00(3) are skipped;
      // 17:00(4), 19:00(5), 21:00(6) remain.
      final result = computeWaterReminderSchedule(
        setting: setting,
        todayWaterMl: 2000,
        now: DateTime(2026, 12, 28, 15, 0),
        daysAhead: 1,
      );

      expect(result.map((r) => r.id).toList(), [20004, 20005, 20006]);
      expect(result.map((r) => r.scheduledLocalTime).toList(), [
        DateTime(2026, 12, 28, 17, 0),
        DateTime(2026, 12, 28, 19, 0),
        DateTime(2026, 12, 28, 21, 0),
      ]);
      expect(result.first.body, 'Faltam 500 ml para sua meta de hoje');
    });
  });

  group('parseWaterGuideline', () {
    PlanGuideline g(List<String> items) =>
        PlanGuideline(title: 'Água', items: items);

    test('reads the amount and lead before every meal', () {
      final parsed = parseWaterGuideline([
        g(['Beber 300 ml de água cerca de 30 minutos antes de cada refeição.']),
      ]);
      expect(parsed.mealMl, 300);
      expect(parsed.mealLeadMinutes, 30);
      expect(parsed.wakeMl, isNull);
      expect(parsed.isEmpty, isFalse);
    });

    test('takes the lower value of a range when waking up', () {
      final parsed = parseWaterGuideline([
        g(['300 a 500 ml ao acordar']),
        g(['300 ml cerca de 30 minutos antes de cada refeição']),
      ]);
      expect(parsed.wakeMl, 300);
      expect(parsed.mealMl, 300);
      expect(parsed.mealLeadMinutes, 30);
    });

    test('keeps both rules when one sentence carries them', () {
      final parsed = parseWaterGuideline([
        g(['Ao acordar, 400 a 500 ml; 200 ml 15 min antes de cada refeição.']),
      ]);
      expect(parsed.wakeMl, 400);
      expect(parsed.mealMl, 200);
      expect(parsed.mealLeadMinutes, 15);
    });

    test('understands half an hour and ignores unrelated or absurd text', () {
      final half = parseWaterGuideline([
        g(['Tomar 250 ml meia hora antes de cada refeição']),
      ]);
      expect(half.mealLeadMinutes, 30);
      expect(half.mealMl, 250);

      expect(
        parseWaterGuideline([
          g(['Beber ao longo do dia.']),
        ]).isEmpty,
        isTrue,
      );
      expect(parseWaterGuideline(const []).isEmpty, isTrue);
      expect(
        parseWaterGuideline([
          g(['99999 ml 30 minutos antes de cada refeição']),
        ]).mealMl,
        isNull,
      );
    });
  });

  group('computeWaterReminderSchedule tied to meals', () {
    final plan = _loadFixturePlan(); // cafe 08:00, jantar 18:00
    final now = DateTime(2026, 12, 28, 6, 0);

    WaterReminderSetting setting() => WaterReminderSetting()
      ..enabled = true
      ..beforeMeals = true
      ..mealLeadMinutes = 30
      ..mealMl = 300;

    test('schedules one reminder per meal with the planned lead', () {
      final result = computeWaterReminderSchedule(
        setting: setting(),
        todayWaterMl: 0,
        now: now,
        daysAhead: 2,
        plan: plan,
      );
      expect(result.map((r) => r.id).toList(), [20050, 20051, 20150, 20151]);
      expect(result[0].scheduledLocalTime, DateTime(2026, 12, 28, 7, 30));
      expect(result[1].scheduledLocalTime, DateTime(2026, 12, 28, 17, 30));
      expect(result[0].body, 'Beba 300 ml agora. Café da manhã às 08:00.');
      expect(result[0].payload, '/home?water=300');
    });

    test('follows custom meal times', () {
      final moved = applySlotTimes(plan, const {'cafe': 12 * 60});
      final result = computeWaterReminderSchedule(
        setting: setting(),
        todayWaterMl: 0,
        now: now,
        daysAhead: 1,
        plan: moved,
      );
      expect(result.map((r) => r.scheduledLocalTime).toList(), [
        DateTime(2026, 12, 28, 11, 30),
        DateTime(2026, 12, 28, 17, 30),
      ]);
      expect(result.first.id, 20050);
      expect(result.first.body, contains('Café da manhã às 12:00'));
    });

    test('skips today meals already logged and past instants', () {
      final result = computeWaterReminderSchedule(
        setting: setting(),
        todayWaterMl: 0,
        now: DateTime(2026, 12, 28, 7, 45),
        daysAhead: 2,
        plan: plan,
        loggedSlotIdsToday: const {'jantar'},
      );
      // cafe today: 07:30 is past. jantar today: logged. Tomorrow keeps both.
      expect(result.map((r) => r.id).toList(), [20150, 20151]);
    });

    test('drops all of today once the goal is reached, keeps tomorrow', () {
      final result = computeWaterReminderSchedule(
        setting: setting()..wakeMinutes = 7 * 60,
        todayWaterMl: 2500,
        now: now,
        daysAhead: 2,
        plan: plan,
      );
      expect(result.every((r) => r.id >= 20100), isTrue);
      expect(result, hasLength(3));
    });

    test('falls back to the fixed interval without a plan', () {
      final result = computeWaterReminderSchedule(
        setting: setting(),
        todayWaterMl: 0,
        now: now,
        daysAhead: 1,
      );
      expect(result.map((r) => r.id).toList(), [
        20000, 20001, 20002, 20003, 20004, 20005, 20006, //
      ]);
    });

    test('wake-up reminder is independent of the mode', () {
      for (final beforeMeals in [true, false]) {
        final result = computeWaterReminderSchedule(
          setting: setting()
            ..beforeMeals = beforeMeals
            ..wakeMinutes = 6 * 60 + 30,
          todayWaterMl: 0,
          now: now,
          daysAhead: 1,
          plan: plan,
        );
        final wake = result.firstWhere((r) => r.id == 20099);
        expect(wake.scheduledLocalTime, DateTime(2026, 12, 28, 6, 30));
        expect(wake.body, 'Ao acordar, beba 300 ml de água.');
        expect(wake.payload, '/home?water=300');
      }
    });

    test('a bottle adds its own action and names itself in the body', () {
      final result = computeWaterReminderSchedule(
        setting: setting()
          ..bottleMl = 650
          ..mealMl = 650,
        todayWaterMl: 0,
        now: now,
        daysAhead: 1,
        plan: plan,
      );
      expect(result.first.payload, '/home?water=650&bottle=650');
      expect(
        result.first.body,
        'Beba 1 garrafa (650 ml) agora. Café da manhã às 08:00.',
      );

      final interval = computeWaterReminderSchedule(
        setting: WaterReminderSetting()
          ..enabled = true
          ..bottleMl = 750,
        todayWaterMl: 0,
        now: now,
        daysAhead: 1,
      );
      expect(interval.first.payload, '/home?water=300&bottle=750');
    });

    test('ids of meals, wake and interval never collide', () {
      final both = computeWaterReminderSchedule(
        setting: setting()..wakeMinutes = 6 * 60 + 30,
        todayWaterMl: 0,
        now: now,
        plan: plan,
      );
      final ids = both.map((r) => r.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(
        ids.every((id) => id >= waterReminderIdMin && id <= waterReminderIdMax),
        isTrue,
      );
    });
  });

  group('water payload', () {
    test('round-trips amount and bottle and rejects the rest', () {
      expect(
        waterReminderPayload(300, bottleMl: 650),
        '/home?water=300&bottle=650',
      );
      expect(waterReminderPayload(300), '/home?water=300');
      final parsed = parseWaterPayload('/home?water=300&bottle=650');
      expect(parsed?.water, 300);
      expect(parsed?.bottle, 650);
      expect(parseWaterPayload('/home?water=300')?.bottle, isNull);
      expect(parseWaterPayload('/home'), isNull);
      expect(parseWaterPayload('/home?water=abc'), isNull);
      expect(parseWaterPayload('/home?water=0'), isNull);
      expect(parseWaterPayload('/home?water=9999'), isNull);
      expect(parseWaterPayload('/plan?water=300'), isNull);
      expect(parseWaterPayload(null), isNull);
      // A broken bottle only drops the bottle action.
      expect(parseWaterPayload('/home?water=300&bottle=5')?.bottle, isNull);
    });
  });

  group('effectiveLeadMinutes', () {
    test('sorts, de-duplicates and keeps only allowed values', () {
      expect(effectiveLeadMinutes([30, 0, 30, 10], 15), [0, 10, 30]);
      expect(effectiveLeadMinutes([7, 99], 15), [15]);
      expect(effectiveLeadMinutes(null, 15), [15]);
      expect(effectiveLeadMinutes(const [], 0), [0]);
      expect(effectiveLeadMinutes(null, -5), [0]);
      expect(effectiveLeadMinutes(null, 45), [45]);
    });
  });

  group('Timezone UTC conversion and route validation', () {
    test('localDateTimeToUtcTz preserves exact instant in tz.UTC', () {
      tz_data.initializeTimeZones();
      final local = DateTime(2026, 12, 28, 13, 30);
      final utcTz = localDateTimeToUtcTz(local);

      expect(utcTz.location, tz.UTC);
      expect(utcTz.isUtc, isTrue);
      expect(utcTz.millisecondsSinceEpoch, local.millisecondsSinceEpoch);
      expect(
        DateTime.fromMillisecondsSinceEpoch(utcTz.millisecondsSinceEpoch),
        local,
      );
    });

    test('the "Comi" action adds its day to a valid plan route', () {
      final action = ateActionId(DateTime(2026, 1, 5, 23, 59));
      final route = routeForNotificationTap('/plan?slot=cafe', action);
      expect(route, '/plan?slot=cafe&ate=2026-01-05');
      expect(isValidNotificationRoute(route), isTrue);
      expect(Uri.parse(route!).queryParameters['slot'], 'cafe');

      expect(
        routeForNotificationTap('/plan?slot=cafe', null),
        '/plan?slot=cafe',
      );
      expect(routeForNotificationTap(null, action), isNull);
    });

    test('the "Bebi" actions add amount and day to a valid home route', () {
      final day = DateTime(2026, 1, 5, 23, 59);
      const payload = '/home?water=300&bottle=650';
      final drank = routeForNotificationTap(payload, drankActionId(300, day));
      expect(drank, '/home?drank=300&on=2026-01-05');
      expect(isValidNotificationRoute(drank), isTrue);

      final bottle = routeForNotificationTap(payload, bottleActionId(650, day));
      expect(bottle, '/home?bottle=650&on=2026-01-05');
      expect(isValidNotificationRoute(bottle), isTrue);

      // Tapping the notification itself only opens the home.
      expect(routeForNotificationTap(payload, null), '/home');
      expect(routeForNotificationTap('/home', null), '/home');
      // An action for another screen's payload, or a broken one, never logs.
      expect(
        routeForNotificationTap('/plan?slot=cafe', drankActionId(300, day)),
        '/plan?slot=cafe',
      );
      expect(routeForNotificationTap(payload, 'drank:abc:2026-01-05'), '/home');
      expect(
        routeForNotificationTap(payload, 'drank:9999:2026-01-05'),
        '/home',
      );
      expect(routeForNotificationTap(payload, 'drank:300:hoje'), '/home');
    });

    test('drink routes accept only sane amounts and days', () {
      expect(isValidNotificationRoute('/home?drank=1&on=2026-01-05'), isTrue);
      expect(
        isValidNotificationRoute('/home?drank=3000&on=2026-01-05'),
        isTrue,
      );
      expect(isValidNotificationRoute('/home?drank=0&on=2026-01-05'), isFalse);
      expect(
        isValidNotificationRoute('/home?drank=3001&on=2026-01-05'),
        isFalse,
      );
      expect(isValidNotificationRoute('/home?drank=-5&on=2026-01-05'), isFalse);
      expect(isValidNotificationRoute('/home?drank=300'), isFalse);
      expect(isValidNotificationRoute('/home?drank=300&on=x'), isFalse);
      expect(
        isValidNotificationRoute('/home?bottle=100&on=2026-01-05'),
        isTrue,
      );
      expect(
        isValidNotificationRoute('/home?bottle=3000&on=2026-01-05'),
        isTrue,
      );
      expect(
        isValidNotificationRoute('/home?bottle=99&on=2026-01-05'),
        isFalse,
      );
      expect(
        isValidNotificationRoute('/home?bottle=3001&on=2026-01-05'),
        isFalse,
      );
    });

    test('isValidNotificationRoute validates allowed internal routes only', () {
      expect(isValidNotificationRoute('/home'), isTrue);
      expect(isValidNotificationRoute('/plan'), isTrue);
      expect(isValidNotificationRoute('/plan?slot=cafe'), isTrue);
      expect(isValidNotificationRoute('/plan?slot='), isFalse);
      expect(isValidNotificationRoute(''), isFalse);
      expect(isValidNotificationRoute(null), isFalse);
      expect(isValidNotificationRoute('/settings'), isFalse);
      expect(isValidNotificationRoute('https://evil.example'), isFalse);
    });
  });
}
