import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/database.dart';
import '../../../core/time/current_day_provider.dart';
import '../../reminders/providers/reminder_provider.dart';
import '../models/water_log.dart';

part 'water_provider.g.dart';

@riverpod
class TodayWaterMl extends _$TodayWaterMl {
  @override
  Future<int> build() async {
    final today = ref.watch(currentDayProvider);
    final logs = await isar.waterLogs.filter().dayEqualTo(today).findAll();
    return logs.fold<int>(0, (sum, l) => sum + l.ml);
  }

  Future<void> add(int ml) async {
    final today = ref.read(currentDayProvider);
    final entry = WaterLog()
      ..day = today
      ..ml = ml
      ..loggedAt = DateTime.now();
    await isar.writeTxn(() => isar.waterLogs.put(entry));
    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }

  Future<void> remove(int ml) async {
    final today = ref.read(currentDayProvider);
    // Find the most recent log entry and reduce or delete it
    final logs = await isar.waterLogs
        .filter()
        .dayEqualTo(today)
        .sortByLoggedAtDesc()
        .findAll();
    if (logs.isEmpty) return;

    var toRemove = ml;
    await isar.writeTxn(() async {
      for (final log in logs) {
        if (toRemove <= 0) break;
        if (log.ml <= toRemove) {
          toRemove -= log.ml;
          await isar.waterLogs.delete(log.id);
        } else {
          log.ml -= toRemove;
          toRemove = 0;
          await isar.waterLogs.put(log);
        }
      }
    });
    ref.invalidateSelf();
    await ref.read(notificationServiceProvider).syncAllRemindersSafe();
  }
}
