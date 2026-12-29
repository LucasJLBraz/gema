import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/algorithms/body_fat_algorithms.dart';
import '../../../core/algorithms/weight_algorithms.dart';
import '../../../core/db/database.dart';
import '../../../core/time/current_day_provider.dart';
import '../../gamification/models/xp_event.dart';
import '../../gamification/providers/xp_provider.dart';
import '../models/weight_entry.dart';

part 'weight_provider.g.dart';

@riverpod
Future<List<WeightEntry>> weightHistory(WeightHistoryRef ref) async {
  return isar.weightEntrys.where().sortByMeasuredOn().findAll();
}

@riverpod
Future<List<(DateTime, double)>> smoothedWeights(SmoothedWeightsRef ref) async {
  final entries = await ref.watch(weightHistoryProvider.future);
  if (entries.isEmpty) return [];

  final result = <(DateTime, double)>[];
  var smoothed = entries.first.weightKg;
  result.add((entries.first.measuredOn, smoothed));

  for (var i = 1; i < entries.length; i++) {
    final prev = entries[i - 1].measuredOn;
    final curr = entries[i].measuredOn;
    final delta = curr.difference(prev).inHours / 24.0;
    smoothed = timeAwareEma(
      previous: smoothed,
      observed: entries[i].weightKg,
      deltaDays: delta,
    );
    result.add((entries[i].measuredOn, smoothed));
  }
  return result;
}

@riverpod
class WeightNotifier extends _$WeightNotifier {
  @override
  Future<List<WeightEntry>> build() => ref.watch(weightHistoryProvider.future);

  /// Saves today's weigh-in, merging with an entry of the same day.
  ///
  /// With device readings, `bodyFatPct` becomes their combined value. A lone
  /// [bodyFatPct] that differs from the stored one replaces the device
  /// readings. With no body-fat argument the stored values are kept, unless
  /// [clearBodyFat] is set.
  Future<void> log(
    double weightKg, {
    double? bodyFatPct,
    double? bodyFatWatchPct,
    double? bodyFatScalePct,
    bool clearBodyFat = false,
    String? note,
  }) async {
    final today = ref.read(clockProvider)();
    final dayOnly = startOfLocalDay(today);

    final existing = await isar.weightEntrys
        .filter()
        .measuredOnEqualTo(dayOnly)
        .findFirst();

    final entry = (existing ?? WeightEntry())
      ..measuredOn = dayOnly
      ..weightKg = weightKg;
    if (note != null) entry.note = note;

    if (bodyFatWatchPct != null || bodyFatScalePct != null) {
      final history = await isar.weightEntrys
          .where()
          .sortByMeasuredOn()
          .findAll();
      final bias = pairedBias([
        for (final e in history)
          if (e.measuredOn != dayOnly) (e.bodyFatWatchPct, e.bodyFatScalePct),
      ]);
      entry
        ..bodyFatWatchPct = bodyFatWatchPct
        ..bodyFatScalePct = bodyFatScalePct
        ..bodyFatPct = combineBodyFat(
          bodyFatWatchPct,
          bodyFatScalePct,
          bias,
        )!.value;
    } else if (clearBodyFat ||
        (bodyFatPct != null &&
            (entry.bodyFatPct == null ||
                (entry.bodyFatPct! - bodyFatPct).abs() > 0.05))) {
      entry
        ..bodyFatPct = bodyFatPct
        ..bodyFatWatchPct = null
        ..bodyFatScalePct = null;
    }

    await isar.writeTxn(() => isar.weightEntrys.put(entry));
    ref.invalidateSelf();
    ref.invalidate(weightHistoryProvider);
    ref.invalidate(smoothedWeightsProvider);

    await ref
        .read(xpNotifierProvider.notifier)
        .award(XpEventType.weightLogged, today);
  }
}
