import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/export/backup_service.dart';
import 'package:gema/core/notifications/notification_service.dart';
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/reminders/logic/reminder_scheduler_logic.dart';
import 'package:gema/features/reminders/models/reminder_settings.dart';
import 'package:gema/features/reminders/providers/reminder_provider.dart';
import 'package:gema/features/water/providers/water_provider.dart';

import 'package:gema/features/meals/models/meal.dart';

import '../helpers/isar_test_helper.dart';

class FakeScheduledCall {
  const FakeScheduledCall({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledUtc,
    required this.channelId,
    required this.payload,
  });

  final int id;
  final String title;
  final String body;
  final tz.TZDateTime scheduledUtc;
  final String channelId;
  final String? payload;
}

class FakeNotificationAdapter implements NotificationPlatformAdapter {
  FakeNotificationAdapter({
    this.permissionGranted = true,
    this.launchPayload,
    Iterable<int> initialPendingIds = const [],
  }) {
    for (final id in initialPendingIds) {
      pending[id] = FakeScheduledCall(
        id: id,
        title: 'pre-existing',
        body: '',
        scheduledUtc: tz.TZDateTime.utc(2026, 12, 28, 12),
        channelId: 'other',
        payload: null,
      );
    }
  }

  bool permissionGranted;
  String? launchPayload;
  int permissionRequests = 0;
  final List<int> cancelledIds = [];
  final Map<int, FakeScheduledCall> pending = {};
  void Function(String? payload)? onSelect;

  @override
  Future<String?> initialize({
    required void Function(String? payload) onSelectNotification,
  }) async {
    onSelect = onSelectNotification;
    return launchPayload;
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<List<int>> pendingNotificationIds() async => pending.keys.toList();

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    pending.remove(id);
  }

  @override
  Future<void> scheduleInexact({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledUtc,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {
    pending[id] = FakeScheduledCall(
      id: id,
      title: title,
      body: body,
      scheduledUtc: scheduledUtc,
      channelId: channelId,
      payload: payload,
    );
  }
}

void main() {
  late Directory tempDir;
  late String samplePlanJson;

  setUpAll(() async {
    await ensureIsarCoreInitialized();
    ensureTimeZonesInitialized();
    samplePlanJson = File(
      'test/fixtures/meal_plan_sample.json',
    ).readAsStringSync();
  });

  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_reminders_isar_test_');
  });

  tearDown(() async {
    await closeTestIsar(tempDir);
  });

  test(
    'persists PlanReminderSetting and WaterReminderSetting in Isar',
    () async {
      final global = PlanReminderSetting()
        ..slotId = planReminderGlobalSlotId
        ..enabled = true
        ..leadMinutes = 15;
      final slotSetting = PlanReminderSetting()
        ..slotId = 'jantar'
        ..enabled = false
        ..leadMinutes = 0;
      final water = WaterReminderSetting()
        ..id = 1
        ..enabled = true
        ..intervalMinutes = 60
        ..startHour = 8
        ..startMinute = 30
        ..endHour = 20
        ..endMinute = 30
        ..dailyGoalMl = 3000;

      await db.isar.writeTxn(() async {
        await db.isar.planReminderSettings.putAll([global, slotSetting]);
        await db.isar.waterReminderSettings.put(water);
      });

      final loadedGlobal = await db.isar.planReminderSettings.getBySlotId(
        planReminderGlobalSlotId,
      );
      expect(loadedGlobal?.enabled, isTrue);
      expect(loadedGlobal?.leadMinutes, 15);

      final loadedSlot = await db.isar.planReminderSettings.getBySlotId(
        'jantar',
      );
      expect(loadedSlot?.enabled, isFalse);

      final loadedWater = await db.isar.waterReminderSettings.get(1);
      expect(loadedWater?.enabled, isTrue);
      expect(loadedWater?.intervalMinutes, 60);
      expect(loadedWater?.startHour, 8);
      expect(loadedWater?.startMinute, 30);
      expect(loadedWater?.endHour, 20);
      expect(loadedWater?.endMinute, 30);
      expect(loadedWater?.dailyGoalMl, 3000);
    },
  );

  test(
    'syncPlanReminders cancels only 10000..10999 range, preserves other IDs, and is idempotent',
    () async {
      final fixedNow = DateTime(2026, 12, 28, 7, 0);
      final adapter = FakeNotificationAdapter(
        initialPendingIds: [1, 2, 10099, 10500, 20000],
      );
      final service = NotificationService(
        adapter: adapter,
        clock: () => fixedNow,
      );

      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => fixedNow),
          notificationServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(planNotifierProvider.notifier)
          .importPlan(samplePlanJson);
      await db.isar.writeTxn(() async {
        await db.isar.planReminderSettings.put(
          PlanReminderSetting()
            ..slotId = planReminderGlobalSlotId
            ..enabled = true
            ..leadMinutes = 10,
        );
      });

      // Reset adapter pending IDs to test syncPlanReminders range isolation directly.
      adapter.pending
        ..clear()
        ..addAll({
          for (final id in [1, 2, 10099, 10950, 20000])
            id: FakeScheduledCall(
              id: id,
              title: 'pre-existing',
              body: '',
              scheduledUtc: tz.TZDateTime.utc(2026, 12, 28, 12),
              channelId: 'other',
              payload: null,
            ),
        });
      adapter.cancelledIds.clear();

      await service.syncPlanReminders(now: fixedNow);

      // Legacy IDs 1, 2 and water ID 20000 must remain untouched
      expect(adapter.pending.containsKey(1), isTrue);
      expect(adapter.pending.containsKey(2), isTrue);
      expect(adapter.pending.containsKey(20000), isTrue);
      // Stale plan IDs must have been cancelled
      expect(adapter.cancelledIds, containsAll([10099, 10950]));
      expect(adapter.pending.containsKey(10099), isFalse);
      expect(adapter.pending.containsKey(10950), isFalse);

      final planScheduled = adapter.pending.values
          .where((c) => c.id >= planReminderIdMin && c.id <= planReminderIdMax)
          .toList();
      // 7 days x 2 slots (cafe, jantar)
      expect(planScheduled, hasLength(14));

      final cafeToday = adapter.pending[10000]!;
      expect(cafeToday.title, 'Café da manhã · 08:00 · em 10 min');
      expect(cafeToday.body, 'Pão francês · Ovos');
      expect(cafeToday.payload, '/plan?slot=cafe');
      expect(cafeToday.channelId, gemaMealsChannelId);
      expect(cafeToday.scheduledUtc.location, tz.UTC);
      expect(
        DateTime.fromMillisecondsSinceEpoch(
          cafeToday.scheduledUtc.millisecondsSinceEpoch,
        ),
        DateTime(2026, 12, 28, 7, 50),
      );

      // Idempotent second sync produces the exact same scheduled IDs
      final idsBefore = adapter.pending.keys.toSet();
      await service.syncPlanReminders(now: fixedNow);
      expect(adapter.pending.keys.toSet(), equals(idsBefore));

      // Logging cafe today removes today's cafe reminder (10000) while keeping tomorrow's (10100)
      final doc = parsePlanJson(samplePlanJson).doc!;
      final cafe = doc.slotById('cafe')!;
      final selection = defaultSelectionForVariant(cafe.variants.first);
      final mealId = await container
          .read(mealQueueNotifierProvider.notifier)
          .logPlanMeal(
            plan: doc,
            slotId: cafe.id,
            variantId: selection.variantId,
            selection: selection.groups,
            eatenAt: fixedNow,
          );
      await service.syncPlanReminders(now: fixedNow);
      expect(adapter.pending.containsKey(10000), isFalse);
      expect(adapter.pending.containsKey(10005), isTrue);
      expect(adapter.pending.containsKey(10100), isTrue);

      // Undoing (deleting) the meal restores today's cafe reminder
      await container
          .read(mealQueueNotifierProvider.notifier)
          .deleteMeal(mealId);
      await service.syncPlanReminders(now: fixedNow);
      expect(adapter.pending.containsKey(10000), isTrue);

      // An unconfirmed AI suggestion keeps the reminder
      await db.isar.writeTxn(
        () => db.isar.meals.put(
          Meal()
            ..capturedAt = fixedNow
            ..source = MealSource.aiPhoto
            ..status = MealStatus.provisional
            ..planSlotId = cafe.id
            ..planSelectionJson = '{}'
            ..createdAt = fixedNow
            ..updatedAt = fixedNow,
        ),
      );
      await service.syncPlanReminders(now: fixedNow);
      expect(adapter.pending.containsKey(10000), isTrue);
    },
  );

  test(
    'a meal time of its own starts enabled and moves the reminder',
    () async {
      final fixedNow = DateTime(2026, 12, 28, 7, 0);
      final service = NotificationService(
        adapter: FakeNotificationAdapter(),
        clock: () => fixedNow,
      );
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => fixedNow),
          notificationServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(
        reminderSettingsNotifierProvider.notifier,
      );
      await notifier.setSlotTime('cafe', 9 * 60 + 30);

      final row = await db.isar.planReminderSettings.getBySlotId('cafe');
      expect(row!.enabled, isTrue);
      expect(row.customTimeMinutes, 570);

      await notifier.setSlotTime('cafe', null);
      final cleared = await db.isar.planReminderSettings.getBySlotId('cafe');
      expect(cleared!.customTimeMinutes, isNull);
      expect(cleared.enabled, isTrue);
    },
  );

  test(
    'syncWaterReminders cancels only 20000..29999 range and cancels today when goal is met',
    () async {
      final fixedNow = DateTime(2026, 12, 28, 8, 0);
      final adapter = FakeNotificationAdapter(
        initialPendingIds: [1, 2, 10000, 20099, 20950],
      );
      final service = NotificationService(
        adapter: adapter,
        clock: () => fixedNow,
      );

      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => fixedNow),
          notificationServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      await db.isar.writeTxn(() async {
        await db.isar.waterReminderSettings.put(
          WaterReminderSetting()
            ..id = 1
            ..enabled = true,
        );
      });
      await service.syncWaterReminders(now: fixedNow);

      // Legacy IDs 1, 2 and plan ID 10000 preserved
      expect(adapter.pending.containsKey(1), isTrue);
      expect(adapter.pending.containsKey(2), isTrue);
      expect(adapter.pending.containsKey(10000), isTrue);
      // Stale water IDs removed
      expect(adapter.cancelledIds, containsAll([20099, 20950]));
      expect(adapter.pending.containsKey(20099), isFalse);
      expect(adapter.pending.containsKey(20950), isFalse);

      // 7 days x 7 slots/day (09:00..21:00 every 2h) = 49
      final waterScheduled = adapter.pending.values
          .where(
            (c) => c.id >= waterReminderIdMin && c.id <= waterReminderIdMax,
          )
          .toList();
      expect(waterScheduled, hasLength(49));
      expect(
        adapter.pending[20000]!.body,
        'Faltam 2.500 ml para sua meta de hoje',
      );
      expect(adapter.pending[20000]!.channelId, gemaWaterChannelId);
      expect(adapter.pending[20000]!.payload, '/home?water=300');

      // Drinking 1000 ml updates remaining body
      await container.read(todayWaterMlProvider.notifier).add(1000);
      await service.syncWaterReminders(now: fixedNow);
      expect(
        adapter.pending[20000]!.body,
        'Faltam 1.500 ml para sua meta de hoje',
      );

      // Reaching 2500 ml cancels all of today's water reminders (20000..20006)
      // while keeping tomorrow (20100..20106) and remaining days (6 * 7 = 42)
      await container.read(todayWaterMlProvider.notifier).add(1500);
      await service.syncWaterReminders(now: fixedNow);
      final remainingWater = adapter.pending.values
          .where(
            (c) => c.id >= waterReminderIdMin && c.id <= waterReminderIdMax,
          )
          .toList();
      expect(remainingWater, hasLength(42));
      expect(remainingWater.any((c) => c.id < 20100), isFalse);

      // Removing 500 ml brings today back below goal -> today's reminders return
      await container.read(todayWaterMlProvider.notifier).remove(500);
      await service.syncWaterReminders(now: fixedNow);
      expect(adapter.pending.containsKey(20000), isTrue);
      expect(
        adapter.pending[20000]!.body,
        'Faltam 500 ml para sua meta de hoje',
      );
    },
  );

  test(
    'init captures cold-launch payload, handles runtime taps, and backup restore resyncs reminders',
    () async {
      final fixedNow = DateTime(2026, 12, 28, 7, 0);
      final adapter = FakeNotificationAdapter(launchPayload: '/plan?slot=cafe');
      final service = NotificationService(
        adapter: adapter,
        clock: () => fixedNow,
      );

      var notified = 0;
      service.routeListenable.addListener(() => notified++);

      await service.init();
      expect(service.pendingRoute, '/plan?slot=cafe');
      expect(service.consumePendingRoute(), '/plan?slot=cafe');
      expect(service.pendingRoute, isNull);

      // Foreground/background tap delivers valid payload and ignores invalid ones
      adapter.onSelect?.call('/invalid');
      expect(service.pendingRoute, isNull);

      adapter.onSelect?.call('/home');
      expect(service.pendingRoute, '/home');
      expect(notified, greaterThanOrEqualTo(2));
      expect(service.consumePendingRoute(), '/home');

      // Seed settings + active plan, export backup, wipe DB, restore -> resyncs automatically
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => fixedNow),
          notificationServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(planNotifierProvider.notifier)
          .importPlan(samplePlanJson);
      await container
          .read(reminderSettingsNotifierProvider.notifier)
          .setPlanMasterEnabled(true);
      await container
          .read(reminderSettingsNotifierProvider.notifier)
          .setWaterEnabled(true);

      final backupJson = await BackupService().buildBackupJson(now: fixedNow);
      final parsed = parseAndValidateBackup(backupJson);
      expect(parsed.isValid, isTrue);

      await db.isar.writeTxn(() async => db.isar.clear());
      adapter.pending.clear();

      await restoreBackup(
        parsed.backup!,
        notificationService: service,
        fileExists: (_) => true,
      );

      // Both plan (14) and water (49) reminders were resynchronized after restore
      expect(adapter.pending.containsKey(10000), isTrue);
      expect(adapter.pending.containsKey(20000), isTrue);
    },
  );

  test(
    'ReminderSettingsNotifier enforces permission gate and persists all reminder options to Isar',
    () async {
      final fixedNow = DateTime(2026, 12, 28, 7, 0);
      final adapter = FakeNotificationAdapter(permissionGranted: false);
      final service = NotificationService(
        adapter: adapter,
        clock: () => fixedNow,
      );

      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => fixedNow),
          notificationServiceProvider.overrideWithValue(service),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(planNotifierProvider.notifier)
          .importPlan(samplePlanJson);

      final notifier = container.read(
        reminderSettingsNotifierProvider.notifier,
      );

      // Permission denied keeps both plan and water switches disabled
      expect(await notifier.setPlanMasterEnabled(true), isFalse);
      expect(await notifier.setWaterEnabled(true), isFalse);
      expect(adapter.pending, isEmpty);

      // Grant permission -> enables, persists lead/slot/interval/window, and schedules
      adapter.permissionGranted = true;
      expect(await notifier.setPlanMasterEnabled(true), isTrue);
      await notifier.setPlanLeadMinutes(15);
      await notifier.setSlotEnabled('jantar', false);
      expect(await notifier.setWaterEnabled(true), isTrue);
      await notifier.setWaterIntervalMinutes(180);
      await notifier.setWaterWindow(
        startHour: 8,
        startMinute: 0,
        endHour: 20,
        endMinute: 0,
      );

      final planConfig = await container.read(
        planReminderConfigProvider.future,
      );
      expect(planConfig.masterEnabled, isTrue);
      expect(planConfig.leadMinutes, 15);
      expect(planConfig.isSlotEnabled('cafe'), isTrue);
      expect(planConfig.isSlotEnabled('jantar'), isFalse);

      final water = await container.read(waterReminderSettingProvider.future);
      expect(water.enabled, isTrue);
      expect(water.intervalMinutes, 180);
      expect(water.startHour, 8);
      expect(water.endHour, 20);

      // Verify scheduled state reflects disabled jantar and 3h water interval
      expect(adapter.pending.containsKey(10000), isTrue);
      expect(adapter.pending.containsKey(10001), isFalse);
      expect(adapter.pending.containsKey(20000), isTrue);
    },
  );
}
