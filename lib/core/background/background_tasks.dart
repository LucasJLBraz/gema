import 'package:workmanager/workmanager.dart';

const _taskNightlySummary = 'gema.nightly_summary';
const _taskPhotoCleanup = 'gema.photo_cleanup';
const _taskQueueProcessor = 'gema.queue_processor';

/// Called by Workmanager in a background isolate — must be a top-level function.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    switch (taskName) {
      case _taskNightlySummary:
        await _runNightlySummary();
      case _taskPhotoCleanup:
        await _runPhotoCleanup();
      case _taskQueueProcessor:
        await _runQueueProcessor();
    }
    return true;
  });
}

/// Registers all periodic background tasks. Call once from main() after init.
Future<void> registerBackgroundTasks() async {
  await Workmanager().initialize(callbackDispatcher);

  // Nightly summary: runs ~daily at midnight
  await Workmanager().registerPeriodicTask(
    _taskNightlySummary,
    _taskNightlySummary,
    frequency: const Duration(hours: 24),
    initialDelay: _durationUntilMidnight(),
    constraints: Constraints(networkType: NetworkType.notRequired),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );

  // Photo cleanup: weekly, removes photos older than 30 days from deleted meals
  await Workmanager().registerPeriodicTask(
    _taskPhotoCleanup,
    _taskPhotoCleanup,
    frequency: const Duration(days: 7),
    constraints: Constraints(networkType: NetworkType.notRequired),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );

  // Queue processor: every 15 minutes to retry failed/queued AI jobs
  await Workmanager().registerPeriodicTask(
    _taskQueueProcessor,
    _taskQueueProcessor,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
  );
}

Duration _durationUntilMidnight() {
  final now = DateTime.now();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  return midnight.difference(now);
}

Future<void> _runNightlySummary() async {
  // Placeholder — full implementation will materialize DailySummary from
  // today's meals and persist it to Isar. Scheduled meal and water reminders
  // are managed directly by NotificationService.
}

Future<void> _runPhotoCleanup() async {
  // Placeholder — scan app documents dir for photos whose meal was deleted
  // and delete files older than 30 days.
}

Future<void> _runQueueProcessor() async {
  // Placeholder — re-enqueue any Meal records in status=queued or status=error
  // with retryCount < 3.
}
