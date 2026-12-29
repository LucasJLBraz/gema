import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:isar/isar.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/meals/models/meal.dart';
import '../../features/plan/logic/active_plan_loader.dart';
import '../../features/plan/logic/plan_logic.dart';
import '../../features/reminders/logic/reminder_scheduler_logic.dart';
import '../../features/reminders/models/reminder_settings.dart';
import '../../features/water/models/water_log.dart';
import '../db/database.dart';

const String gemaMealsChannelId = 'gema_meals';
const String gemaMealsChannelName = 'Lembretes de refeição';
const String gemaMealsChannelDesc = 'Avisos nos horários do plano alimentar';

const String gemaWaterChannelId = 'gema_water';
const String gemaWaterChannelName = 'Lembretes de água';
const String gemaWaterChannelDesc =
    'Avisos periódicos de hidratação ao longo do dia';

const String gemaSystemChannelId = 'gema_system';
const String gemaSystemChannelName = 'Notificações do sistema';
const String gemaSystemChannelDesc = 'Resumos diários e alertas';

bool _timeZonesInitialized = false;

/// Initializes the timezone database once per isolate.
void ensureTimeZonesInitialized() {
  if (_timeZonesInitialized) return;
  tz_data.initializeTimeZones();
  _timeZonesInitialized = true;
}

/// Validates whether a notification payload represents a supported in-app
/// deep-link route: `/home`, `/plan`, `/plan?slot=<id>`, or a drink record
/// (`/home?drank=<ml>&on=<day>` and `/home?bottle=<ml>&on=<day>`).
bool isValidNotificationRoute(String? payload) {
  if (payload == null || payload.isEmpty) return false;
  if (payload == '/home' || payload == '/plan') return true;
  if (payload.startsWith('/plan?slot=')) {
    final slotId = payload.substring('/plan?slot='.length);
    return slotId.isNotEmpty;
  }
  if (payload.startsWith('/home?')) {
    final uri = Uri.tryParse(payload);
    if (uri == null || uri.path != '/home') return false;
    final query = uri.queryParameters;
    if (query.length != 2 || !_isoDayPattern.hasMatch(query['on'] ?? '')) {
      return false;
    }
    final drank = int.tryParse(query['drank'] ?? '');
    if (drank != null) return isValidDrankMl(drank);
    final bottle = int.tryParse(query['bottle'] ?? '');
    return bottle != null && isValidBottleMl(bottle);
  }
  return false;
}

final _isoDayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

const _ateActionPrefix = 'ate:';
const _drankActionPrefix = 'drank:';
const _bottleActionPrefix = 'bottle:';

/// Id of the "Comi" action on a meal reminder. It carries the local day because
/// a notification can sit in the tray until the next morning.
String ateActionId(DateTime day) => '$_ateActionPrefix${isoDay(day)}';

/// Id of the "Bebi 300 ml" action on a water reminder (amount and local day).
String drankActionId(int ml, DateTime day) =>
    '$_drankActionPrefix$ml:${isoDay(day)}';

/// Id of the "Bebi 1 garrafa" action on a water reminder (bottle size and day).
String bottleActionId(int ml, DateTime day) =>
    '$_bottleActionPrefix$ml:${isoDay(day)}';

String isoDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

/// Route for a tapped notification: the reminder itself opens the meal, its
/// "Comi" action also asks the plan screen to record it (`&ate=<day>`). A water
/// reminder opens the home; its "Bebi" actions ask the home to record the
/// amount (`/home?drank=<ml>&on=<day>`, or `bottle=` for the bottle).
String? routeForNotificationTap(String? payload, String? actionId) {
  if (payload == null) return null;
  if (parseWaterPayload(payload) != null) {
    return _waterTapRoute(actionId);
  }
  if (actionId == null || !actionId.startsWith(_ateActionPrefix)) {
    return payload;
  }
  return '$payload&ate=${actionId.substring(_ateActionPrefix.length)}';
}

String _waterTapRoute(String? actionId) {
  if (actionId == null) return '/home';
  final String param;
  if (actionId.startsWith(_drankActionPrefix)) {
    param = 'drank';
  } else if (actionId.startsWith(_bottleActionPrefix)) {
    param = 'bottle';
  } else {
    return '/home';
  }
  final parts = actionId.substring(actionId.indexOf(':') + 1).split(':');
  final ml = parts.length == 2 ? int.tryParse(parts[0]) : null;
  if (ml == null) return '/home';
  final route = '/home?$param=$ml&on=${parts[1]}';
  return isValidNotificationRoute(route) ? route : '/home';
}

/// Abstraction over the native notification plugin so scheduling, cancellation,
/// permission prompts, and deep-link payloads can be tested deterministically.
abstract class NotificationPlatformAdapter {
  /// Initializes the underlying plugin and notification channels, registering
  /// [onSelectNotification] for foreground/background taps, and returns the
  /// launch payload if the app was cold-started from a notification.
  Future<String?> initialize({
    required void Function(String? payload) onSelectNotification,
  });

  /// Requests runtime notification permission (Android 13+ `POST_NOTIFICATIONS`).
  /// Returns `true` when granted, `false` when denied.
  Future<bool> requestPermission();

  /// Returns IDs of all currently scheduled pending notifications.
  Future<List<int>> pendingNotificationIds();

  /// Cancels a single pending notification by [id].
  Future<void> cancel(int id);

  /// Schedules a one-shot inexact notification at [scheduledUtc] using
  /// `AndroidScheduleMode.inexactAllowWhileIdle`.
  Future<void> scheduleInexact({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledUtc,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  });
}

class FlutterLocalNotificationsAdapter implements NotificationPlatformAdapter {
  FlutterLocalNotificationsAdapter({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<String?> initialize({
    required void Function(String? payload) onSelectNotification,
  }) async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        onSelectNotification(
          routeForNotificationTap(response.payload, response.actionId),
        );
      },
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        gemaMealsChannelId,
        gemaMealsChannelName,
        description: gemaMealsChannelDesc,
        importance: Importance.defaultImportance,
      ),
    );
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        gemaWaterChannelId,
        gemaWaterChannelName,
        description: gemaWaterChannelDesc,
        importance: Importance.defaultImportance,
      ),
    );
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        gemaSystemChannelId,
        gemaSystemChannelName,
        description: gemaSystemChannelDesc,
        importance: Importance.low,
      ),
    );

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true) {
      final response = launchDetails?.notificationResponse;
      return routeForNotificationTap(response?.payload, response?.actionId);
    }
    return null;
  }

  @override
  Future<bool> requestPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return true;
    final granted = await androidPlugin.requestNotificationsPermission();
    return granted ?? false;
  }

  @override
  Future<List<int>> pendingNotificationIds() async {
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((r) => r.id).toList();
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id);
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
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledUtc,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: '@mipmap/ic_launcher',
          actions: _actionsFor(payload, scheduledUtc.toLocal()),
        ),
      ),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }
}

/// Actions of a reminder, from its payload: "Comi" on meal reminders, "Bebi" on
/// water reminders. They open the app, so the record is visible and can be
/// undone.
List<AndroidNotificationAction> _actionsFor(String? payload, DateTime day) {
  if (payload != null && payload.startsWith('/plan?slot=')) {
    return [
      AndroidNotificationAction(
        ateActionId(day),
        'Comi',
        showsUserInterface: true,
      ),
    ];
  }
  final water = parseWaterPayload(payload);
  if (water == null) return const [];
  return [
    AndroidNotificationAction(
      drankActionId(water.water, day),
      'Bebi ${water.water} ml',
      showsUserInterface: true,
    ),
    if (water.bottle != null && water.bottle != water.water)
      AndroidNotificationAction(
        bottleActionId(water.bottle!, day),
        'Bebi 1 garrafa',
        showsUserInterface: true,
      ),
  ];
}

class _RouteChangeNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Central notification service for meal-plan reminders, hydration reminders,
/// runtime permission requests, and GoRouter deep-link coordination.
class NotificationService {
  NotificationService({
    NotificationPlatformAdapter? adapter,
    DateTime Function()? clock,
  }) : _adapter = adapter ?? FlutterLocalNotificationsAdapter(),
       _clock = clock ?? DateTime.now,
       _isReady = adapter != null;

  static NotificationService instance = NotificationService();

  final NotificationPlatformAdapter _adapter;
  final DateTime Function() _clock;
  final _RouteChangeNotifier _routeNotifier = _RouteChangeNotifier();

  bool _isReady;
  String? _pendingRoute;
  Future<void> _syncQueue = Future<void>.value();

  /// Whether the notification plugin has been initialized (or a test adapter
  /// was injected).
  bool get isReady => _isReady;

  /// Notifies listeners (e.g. `GoRouter.refreshListenable`) whenever a new
  /// notification deep-link payload arrives.
  Listenable get routeListenable => _routeNotifier;

  /// Pending deep-link route waiting to be consumed post-onboarding.
  String? get pendingRoute => _pendingRoute;

  /// Initializes timezones, local notifications, Android channels, and captures
  /// any cold-launch notification payload.
  Future<void> init() async {
    ensureTimeZonesInitialized();
    final launchPayload = await _adapter.initialize(
      onSelectNotification: handleNotificationPayload,
    );
    _isReady = true;
    if (isValidNotificationRoute(launchPayload)) {
      _pendingRoute = launchPayload;
      _routeNotifier.notify();
    }
  }

  /// Stores a validated notification payload and triggers router redirection.
  void handleNotificationPayload(String? payload) {
    if (!isValidNotificationRoute(payload)) return;
    _pendingRoute = payload;
    _routeNotifier.notify();
  }

  /// Returns and clears the pending notification route once the router is
  /// ready to navigate (after onboarding is complete).
  String? consumePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  /// Requests Android notification permission (`POST_NOTIFICATIONS`) on demand.
  Future<bool> requestPermission() async {
    try {
      return await _adapter.requestPermission();
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
      return false;
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _syncQueue = _syncQueue.then((_) async {
      try {
        final result = await action();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  /// Plan slots with a meal recorded on the day of [now] (AI suggestions the
  /// user has not confirmed do not count).
  Future<Set<String>> _loggedSlotIdsOn(Isar db, DateTime now) async {
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = DateTime(now.year, now.month, now.day + 1);
    final todayMeals = await db.meals
        .filter()
        .capturedAtBetween(todayStart, tomorrowStart, includeUpper: false)
        .not()
        .statusEqualTo(MealStatus.error)
        .findAll();
    return {
      for (final meal in todayMeals)
        if (meal.planSlotId != null && !isPlanSuggestion(meal))
          meal.planSlotId!,
    };
  }

  /// Idempotently cancels all pending meal-plan reminders (`10000..10999`) and
  /// schedules the next [daysAhead] days from the current Isar state.
  Future<void> syncPlanReminders({
    Isar? targetIsar,
    DateTime? now,
    int daysAhead = defaultReminderHorizonDays,
  }) {
    return _enqueue(() async {
      if (!_isReady) return;
      ensureTimeZonesInitialized();

      final pendingIds = await _adapter.pendingNotificationIds();
      for (final id in pendingIds) {
        if (id >= planReminderIdMin && id <= planReminderIdMax) {
          await _adapter.cancel(id);
        }
      }

      final db = targetIsar ?? isar;
      if (!db.isOpen) return;
      final plan = await loadActivePlanDoc(db);
      if (plan == null) return;

      final settings = await db.planReminderSettings.where().findAll();
      PlanReminderSetting? globalSetting;
      final slotEnabled = <String, bool>{};
      for (final s in settings) {
        if (s.slotId == planReminderGlobalSlotId) {
          globalSetting = s;
        } else {
          slotEnabled[s.slotId] = s.enabled;
        }
      }

      final masterEnabled = globalSetting?.enabled ?? false;
      if (!masterEnabled) return;

      final leadMinutes = globalSetting?.leadMinutes ?? 0;
      final clockNow = now ?? _clock();
      final loggedSlotIdsToday = await _loggedSlotIdsOn(db, clockNow);

      final historicalMeals = await db.meals
          .filter()
          .planSlotIdIsNotNull()
          .planFollowedEqualTo(true)
          .not()
          .statusEqualTo(MealStatus.error)
          .sortByCapturedAtDesc()
          .findAll();

      final slotBodies = <String, String>{};
      for (final slot in plan.slots) {
        final selection = resolveInitialSelection(
          slot: slot,
          historicalMeals: historicalMeals,
        );
        slotBodies[slot.id] = formatPlanSlotReminderBody(
          slot: slot,
          selection: selection,
        );
      }

      final reminders = computePlanReminderSchedule(
        plan: plan,
        masterEnabled: masterEnabled,
        slotEnabled: slotEnabled,
        leadMinutes: leadMinutes,
        leadMinutesList: globalSetting?.leadMinutesList,
        slotBodies: slotBodies,
        loggedSlotIdsToday: loggedSlotIdsToday,
        now: clockNow,
        daysAhead: daysAhead,
      );

      for (final reminder in reminders) {
        await _adapter.scheduleInexact(
          id: reminder.id,
          title: reminder.title,
          body: reminder.body,
          scheduledUtc: localDateTimeToUtcTz(reminder.scheduledLocalTime),
          channelId: gemaMealsChannelId,
          channelName: gemaMealsChannelName,
          channelDescription: gemaMealsChannelDesc,
          payload: reminder.payload,
        );
      }
    });
  }

  /// Idempotently cancels all pending hydration reminders (`20000..29999`) and
  /// schedules the next [daysAhead] days from the current Isar state.
  Future<void> syncWaterReminders({
    Isar? targetIsar,
    DateTime? now,
    int daysAhead = defaultReminderHorizonDays,
  }) {
    return _enqueue(() async {
      if (!_isReady) return;
      ensureTimeZonesInitialized();

      final pendingIds = await _adapter.pendingNotificationIds();
      for (final id in pendingIds) {
        if (id >= waterReminderIdMin && id <= waterReminderIdMax) {
          await _adapter.cancel(id);
        }
      }

      final db = targetIsar ?? isar;
      if (!db.isOpen) return;
      final setting =
          await db.waterReminderSettings.get(1) ??
          await db.waterReminderSettings.where().findFirst();
      if (setting == null || !setting.enabled) return;

      final clockNow = now ?? _clock();
      final today = DateTime(clockNow.year, clockNow.month, clockNow.day);
      final logs = await db.waterLogs.filter().dayEqualTo(today).findAll();
      final todayWaterMl = logs.fold<int>(0, (sum, l) => sum + l.ml);

      final reminders = computeWaterReminderSchedule(
        setting: setting,
        todayWaterMl: todayWaterMl,
        now: clockNow,
        daysAhead: daysAhead,
        plan: setting.beforeMeals ? await loadActivePlanDoc(db) : null,
        loggedSlotIdsToday: setting.beforeMeals
            ? await _loggedSlotIdsOn(db, clockNow)
            : const {},
      );

      for (final reminder in reminders) {
        await _adapter.scheduleInexact(
          id: reminder.id,
          title: reminder.title,
          body: reminder.body,
          scheduledUtc: localDateTimeToUtcTz(reminder.scheduledLocalTime),
          channelId: gemaWaterChannelId,
          channelName: gemaWaterChannelName,
          channelDescription: gemaWaterChannelDesc,
          payload: reminder.payload,
        );
      }
    });
  }

  /// Idempotently resynchronizes both meal-plan and water reminders.
  Future<void> syncAllReminders({
    Isar? targetIsar,
    DateTime? now,
    int daysAhead = defaultReminderHorizonDays,
  }) async {
    await syncPlanReminders(
      targetIsar: targetIsar,
      now: now,
      daysAhead: daysAhead,
    );
    await syncWaterReminders(
      targetIsar: targetIsar,
      now: now,
      daysAhead: daysAhead,
    );
  }

  /// Best-effort wrapper around [syncPlanReminders] that never throws.
  Future<void> syncPlanRemindersSafe({Isar? targetIsar, DateTime? now}) async {
    if (!_isReady) return;
    try {
      await syncPlanReminders(targetIsar: targetIsar, now: now);
    } catch (e) {
      debugPrint('syncPlanRemindersSafe ignored error: $e');
    }
  }

  /// Best-effort wrapper around [syncWaterReminders] that never throws.
  Future<void> syncWaterRemindersSafe({Isar? targetIsar, DateTime? now}) async {
    if (!_isReady) return;
    try {
      await syncWaterReminders(targetIsar: targetIsar, now: now);
    } catch (e) {
      debugPrint('syncWaterRemindersSafe ignored error: $e');
    }
  }

  /// Best-effort wrapper around [syncAllReminders] that never throws.
  Future<void> syncAllRemindersSafe({Isar? targetIsar, DateTime? now}) async {
    if (!_isReady) return;
    try {
      await syncAllReminders(targetIsar: targetIsar, now: now);
    } catch (e) {
      debugPrint('syncAllRemindersSafe ignored error: $e');
    }
  }
}
