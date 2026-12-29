import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:gema/core/notifications/notification_service.dart';
import 'package:gema/core/router/app_router.dart';
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/onboarding/screens/onboarding_guard.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/reminders/models/reminder_settings.dart';
import 'package:gema/features/reminders/providers/reminder_provider.dart';
import 'package:gema/features/settings/widgets/reminders_settings_section.dart';

class _WidgetFakeNotificationAdapter implements NotificationPlatformAdapter {
  _WidgetFakeNotificationAdapter({
    this.permissionGranted = true,
    this.launchPayload,
  });

  bool permissionGranted;
  String? launchPayload;
  int permissionRequests = 0;
  final Map<int, String> scheduled = {};

  @override
  Future<String?> initialize({
    required void Function(String? payload) onSelectNotification,
  }) async {
    return launchPayload;
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<List<int>> pendingNotificationIds() async => scheduled.keys.toList();

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);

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
    scheduled[id] = '$title|$body|$payload';
  }
}

class _FakeReminderStore {
  final _planController = StreamController<PlanReminderConfig>.broadcast();
  final _waterController = StreamController<WaterReminderSetting>.broadcast();

  PlanReminderConfig planConfig = PlanReminderConfig.empty;
  WaterReminderSetting waterSetting = WaterReminderSetting();
  int syncCalls = 0;

  Stream<PlanReminderConfig> watchPlan() async* {
    yield planConfig;
    yield* _planController.stream;
  }

  Stream<WaterReminderSetting> watchWater() async* {
    yield waterSetting;
    yield* _waterController.stream;
  }

  void updatePlan(PlanReminderConfig next) {
    planConfig = next;
    _planController.add(next);
    syncCalls++;
  }

  void updateWater(WaterReminderSetting next) {
    waterSetting = next;
    _waterController.add(next);
    syncCalls++;
  }

  void dispose() {
    _planController.close();
    _waterController.close();
  }
}

class _FakeReminderSettingsNotifier extends ReminderSettingsNotifier {
  _FakeReminderSettingsNotifier(this._store);
  final _FakeReminderStore _store;

  @override
  void build() {}

  @override
  Future<bool> setPlanMasterEnabled(bool enabled) async {
    final notifications = ref.read(notificationServiceProvider);
    if (enabled) {
      final granted = await notifications.requestPermission();
      if (!granted) {
        _store.updatePlan(
          PlanReminderConfig(
            masterEnabled: false,
            leadMinutes: _store.planConfig.leadMinutes,
            slotEnabled: _store.planConfig.slotEnabled,
          ),
        );
        return false;
      }
    }
    _store.updatePlan(
      PlanReminderConfig(
        masterEnabled: enabled,
        leadMinutes: _store.planConfig.leadMinutes,
        slotEnabled: _store.planConfig.slotEnabled,
      ),
    );
    return true;
  }

  @override
  Future<void> setPlanLeadMinutesList(List<int> leads) async {
    if (leads.isEmpty) return;
    final sorted = leads.toList()..sort();
    _store.updatePlan(
      PlanReminderConfig(
        masterEnabled: _store.planConfig.masterEnabled,
        leadMinutes: sorted.first,
        leadMinutesList: sorted,
        slotEnabled: _store.planConfig.slotEnabled,
        slotTimes: _store.planConfig.slotTimes,
      ),
    );
  }

  @override
  Future<void> setSlotTime(String slotId, int? minutes) async {
    final times = Map<String, int>.of(_store.planConfig.slotTimes);
    if (minutes == null) {
      times.remove(slotId);
    } else {
      times[slotId] = minutes;
    }
    _store.updatePlan(
      PlanReminderConfig(
        masterEnabled: _store.planConfig.masterEnabled,
        leadMinutes: _store.planConfig.leadMinutes,
        slotEnabled: _store.planConfig.slotEnabled,
        slotTimes: times,
      ),
    );
  }

  @override
  Future<void> setWaterBeforeMeals(bool beforeMeals) async {
    _store.updateWater(
      _cloneWater(_store.waterSetting)..beforeMeals = beforeMeals,
    );
  }

  @override
  Future<void> setWaterDailyGoalMl(int ml) async {
    _store.updateWater(_cloneWater(_store.waterSetting)..dailyGoalMl = ml);
  }

  @override
  Future<void> setWaterBottleMl(int? ml) async {
    _store.updateWater(_cloneWater(_store.waterSetting)..bottleMl = ml);
  }

  @override
  Future<void> setSlotEnabled(String slotId, bool enabled) async {
    final nextSlots = Map<String, bool>.of(_store.planConfig.slotEnabled)
      ..[slotId] = enabled;
    _store.updatePlan(
      PlanReminderConfig(
        masterEnabled: _store.planConfig.masterEnabled,
        leadMinutes: _store.planConfig.leadMinutes,
        slotEnabled: Map.unmodifiable(nextSlots),
      ),
    );
  }

  @override
  Future<bool> setWaterEnabled(bool enabled) async {
    final notifications = ref.read(notificationServiceProvider);
    if (enabled) {
      final granted = await notifications.requestPermission();
      if (!granted) {
        _store.updateWater(_cloneWater(_store.waterSetting)..enabled = false);
        return false;
      }
    }
    _store.updateWater(_cloneWater(_store.waterSetting)..enabled = enabled);
    return true;
  }

  @override
  Future<void> setWaterIntervalMinutes(int intervalMinutes) async {
    _store.updateWater(
      _cloneWater(_store.waterSetting)..intervalMinutes = intervalMinutes,
    );
  }

  @override
  Future<void> setWaterWindow({
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) async {
    _store.updateWater(
      _cloneWater(_store.waterSetting)
        ..startHour = startHour
        ..startMinute = startMinute
        ..endHour = endHour
        ..endMinute = endMinute,
    );
  }

  WaterReminderSetting _cloneWater(WaterReminderSetting s) =>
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
}

class _FakeOnboardingGuard extends OnboardingGuard {
  _FakeOnboardingGuard(this.complete);
  bool complete;

  @override
  Future<bool> isComplete() async => complete;
}

MealPlan _samplePlanRecord() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return MealPlan()
    ..id = 1
    ..planId = 'exemplo'
    ..revision = 1
    ..name = 'Plano de exemplo'
    ..schemaVersion = 1
    ..sourceJson = raw
    ..importedAt = DateTime(2026, 12, 28, 7, 0)
    ..isActive = true;
}

void main() {
  setUpAll(() {
    ensureTimeZonesInitialized();
  });

  Widget buildSection({
    required NotificationService service,
    required _FakeReminderStore store,
    MealPlan? activePlan,
    Brightness brightness = Brightness.light,
  }) {
    final fixedNow = DateTime(2026, 12, 28, 7, 0);
    return ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => fixedNow),
        notificationServiceProvider.overrideWithValue(service),
        activePlanRecordProvider.overrideWith(
          (ref) => Stream.value(activePlan),
        ),
        planReminderConfigProvider.overrideWith((ref) => store.watchPlan()),
        waterReminderSettingProvider.overrideWith((ref) => store.watchWater()),
        reminderSettingsNotifierProvider.overrideWith(
          () => _FakeReminderSettingsNotifier(store),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        home: const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: RemindersSettingsSection(
              surfaceVar: Color(0xFFF3EFEA),
              textSub: Color(0xFF6B655D),
              primary: Color(0xFFD97706),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows guidance message when no active plan is imported', (
    tester,
  ) async {
    final store = _FakeReminderStore();
    addTearDown(store.dispose);
    final adapter = _WidgetFakeNotificationAdapter(permissionGranted: true);
    final service = NotificationService(adapter: adapter);

    await tester.pumpWidget(
      buildSection(service: service, store: store, activePlan: null),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Importe um plano alimentar'), findsOneWidget);
    final masterSwitch = tester.widget<Switch>(
      find.byKey(const Key('plan-reminders-master-switch')),
    );
    expect(masterSwitch.value, isFalse);
    expect(masterSwitch.onChanged, isNull);
  });

  testWidgets(
    'denied notification permission keeps switches off and explains how to enable in Android settings',
    (tester) async {
      final store = _FakeReminderStore();
      addTearDown(store.dispose);
      final adapter = _WidgetFakeNotificationAdapter(permissionGranted: false);
      final service = NotificationService(adapter: adapter);

      await tester.pumpWidget(
        buildSection(
          service: service,
          store: store,
          activePlan: _samplePlanRecord(),
        ),
      );
      await tester.pumpAndSettle();

      // Try turning on meal-plan reminders -> denied
      await tester.tap(find.byKey(const Key('plan-reminders-master-switch')));
      await tester.pumpAndSettle();

      expect(adapter.permissionRequests, 1);
      expect(
        tester
            .widget<Switch>(
              find.byKey(const Key('plan-reminders-master-switch')),
            )
            .value,
        isFalse,
      );
      expect(
        find.textContaining('Permissão de notificações negada'),
        findsOneWidget,
      );
      expect(find.textContaining('Configurações do Android'), findsOneWidget);

      // Try turning on water reminders -> also denied & stays off
      await tester.ensureVisible(
        find.byKey(const Key('water-reminders-switch')),
      );
      await tester.tap(find.byKey(const Key('water-reminders-switch')));
      await tester.pumpAndSettle();

      expect(adapter.permissionRequests, 2);
      expect(
        tester
            .widget<Switch>(find.byKey(const Key('water-reminders-switch')))
            .value,
        isFalse,
      );
      expect(store.waterSetting.enabled, isFalse);
    },
  );

  testWidgets(
    'granted permission enables plan master switch, lead minutes, per-slot toggles, and water reminders',
    (tester) async {
      final store = _FakeReminderStore();
      addTearDown(store.dispose);
      final adapter = _WidgetFakeNotificationAdapter(permissionGranted: true);
      final service = NotificationService(adapter: adapter);

      await tester.pumpWidget(
        buildSection(
          service: service,
          store: store,
          activePlan: _samplePlanRecord(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Enable plan master switch
      await tester.tap(find.byKey(const Key('plan-reminders-master-switch')));
      await tester.pumpAndSettle();
      expect(store.planConfig.masterEnabled, isTrue);
      expect(
        tester
            .widget<Switch>(
              find.byKey(const Key('plan-reminders-master-switch')),
            )
            .value,
        isTrue,
      );

      // 2. Select 15 min lead time
      await tester.tap(find.byKey(const Key('plan-lead-15')));
      await tester.pumpAndSettle();
      expect(store.planConfig.leads, [0, 15]);
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('plan-lead-15')))
            .selected,
        isTrue,
      );

      // 3. Toggle jantar slot off
      await tester.ensureVisible(
        find.byKey(const Key('plan-slot-switch-jantar')),
      );
      await tester.tap(find.byKey(const Key('plan-slot-switch-jantar')));
      await tester.pumpAndSettle();
      expect(store.planConfig.isSlotEnabled('jantar'), isFalse);
      expect(store.planConfig.isSlotEnabled('cafe'), isTrue);

      // 4. Enable water reminders and change interval to 3h
      await tester.ensureVisible(
        find.byKey(const Key('water-reminders-switch')),
      );
      await tester.tap(find.byKey(const Key('water-reminders-switch')));
      await tester.pumpAndSettle();
      expect(store.waterSetting.enabled, isTrue);

      await tester.ensureVisible(find.byKey(const Key('water-interval-180')));
      await tester.tap(find.byKey(const Key('water-interval-180')));
      await tester.pumpAndSettle();
      expect(store.waterSetting.intervalMinutes, 180);
      expect(store.waterSetting.startHour, 9);
      expect(store.waterSetting.endHour, 21);
      expect(store.syncCalls, 5);
    },
  );

  testWidgets(
    'goal and bottle are editable with reminders off, any size in range',
    (tester) async {
      final store = _FakeReminderStore();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        buildSection(
          service: NotificationService(
            adapter: _WidgetFakeNotificationAdapter(),
          ),
          store: store,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('water-bottle')));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('ml-dialog-field'));
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);

      await tester.enterText(field, '3001');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(find.text('Use um valor de 100 a 3000 ml.'), findsOneWidget);

      await tester.enterText(field, '2137');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(store.waterSetting.bottleMl, 2137);

      await tester.tap(find.byKey(const Key('water-goal')));
      await tester.pumpAndSettle();
      await tester.enterText(field, '3200');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(store.waterSetting.dailyGoalMl, 3200);
    },
  );

  testWidgets('a meal time changes with reminders off and can be reverted', (
    tester,
  ) async {
    final store = _FakeReminderStore()
      ..planConfig = const PlanReminderConfig(
        masterEnabled: false,
        leadMinutes: 0,
        slotEnabled: {},
        slotTimes: {'cafe': 9 * 60 + 30},
      );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      buildSection(
        service: NotificationService(adapter: _WidgetFakeNotificationAdapter()),
        store: store,
        activePlan: _samplePlanRecord(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('09:30'), findsOneWidget);
    expect(find.text('Voltar às 08:00'), findsOneWidget);
    expect(find.byKey(const Key('plan-slot-switch-cafe')), findsNothing);
    expect(
      tester.getSize(find.byKey(const Key('slot-time-cafe'))).height,
      greaterThanOrEqualTo(48),
    );

    await tester.tap(find.byKey(const Key('slot-time-reset-cafe')));
    await tester.pumpAndSettle();
    expect(store.planConfig.slotTimes, isEmpty);
    expect(find.text('08:00'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('water and plan settings fit 360 dp at 1.3 ($brightness)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final store = _FakeReminderStore()
        ..planConfig = const PlanReminderConfig(
          masterEnabled: true,
          leadMinutes: 0,
          slotEnabled: {},
          slotTimes: {'cafe': 9 * 60},
        )
        ..waterSetting = (WaterReminderSetting()
          ..enabled = true
          ..beforeMeals = true
          ..bottleMl = 2137
          ..wakeMinutes = 7 * 60);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        buildSection(
          service: NotificationService(
            adapter: _WidgetFakeNotificationAdapter(),
          ),
          store: store,
          activePlan: _samplePlanRecord(),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Antes das refeições'), findsOneWidget);
      expect(find.text('1 garrafa (2.137 ml)'), findsOneWidget);

      await tester.ensureVisible(find.text('Intervalo fixo'));
      await tester.tap(find.text('Intervalo fixo'));
      await tester.pumpAndSettle();
      expect(store.waterSetting.beforeMeals, isFalse);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'GoRouter honors pending notification deep-link only after OnboardingGuard passes',
    (tester) async {
      final adapter = _WidgetFakeNotificationAdapter(
        launchPayload: '/plan?slot=cafe',
      );
      final service = NotificationService(adapter: adapter);
      await service.init();

      final guard = _FakeOnboardingGuard(false);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 7, 0)),
            onboardingGuardProvider.overrideWithValue(guard),
            notificationServiceProvider.overrideWithValue(service),
            activePlanRecordProvider.overrideWith(
              (ref) => Stream.value(_samplePlanRecord()),
            ),
            todayMealsProvider.overrideWith(
              (ref) => Stream.value(const <Meal>[]),
            ),
            planHistoricalMealsProvider.overrideWith(
              (ref) => Stream.value(const <Meal>[]),
            ),
            activeGoalProvider.overrideWith((ref) async => null),
          ],
          child: Consumer(
            builder: (context, ref, _) =>
                MaterialApp.router(routerConfig: ref.watch(routerProvider)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Onboarding incomplete -> redirected to onboarding, pending route kept
      expect(find.text('Dados físicos'), findsOneWidget);
      expect(service.pendingRoute, '/plan?slot=cafe');

      // Mark onboarding complete and trigger redirect via notification listener
      guard.complete = true;
      service.handleNotificationPayload('/plan?slot=cafe');
      await tester.pumpAndSettle();

      // Navigated straight to /plan?slot=cafe and opened the Café da manhã sheet
      expect(find.text('Plano alimentar'), findsOneWidget);
      expect(find.text('Café da manhã'), findsWidgets);
      expect(service.pendingRoute, isNull);
    },
  );
}
