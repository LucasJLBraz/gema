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
      expect(result[0].id, 10001);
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

      expect(result[2].id, 10101);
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
        expect(result.any((r) => r.id == 10001), isTrue);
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

    test('applies leadMinutes (0, 10, 15, 30) accurately', () {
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

        final jantarTomorrow = result.firstWhere((r) => r.id == 10101);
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
          expect(result.first.payload, '/home');

          final firstTomorrow = result[entry.value];
          expect(
            firstTomorrow.body,
            'Mantenha a hidratação — meta diária de 2.500 ml',
          );
          expect(firstTomorrow.id, 20100);
          expect(firstTomorrow.payload, '/home');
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
