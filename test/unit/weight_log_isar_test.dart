import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/weight/models/weight_entry.dart';
import 'package:gema/features/weight/providers/weight_provider.dart';

import '../helpers/isar_test_helper.dart';

void main() {
  late Directory dir;
  late ProviderContainer container;
  final now = DateTime(2026, 12, 28, 7);

  setUpAll(ensureIsarCoreInitialized);

  setUp(() async {
    dir = await openTestIsar();
    container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    container.listen(weightNotifierProvider, (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await closeTestIsar(dir);
  });

  WeightNotifier notifier() => container.read(weightNotifierProvider.notifier);

  Future<WeightEntry> today() async => (await db.isar.weightEntrys
      .filter()
      .measuredOnEqualTo(DateTime(2026, 12, 28))
      .findFirst())!;

  test('device readings survive unchanged legacy callers', () async {
    await notifier().log(80, bodyFatWatchPct: 22, bodyFatScalePct: 20);
    await notifier().log(80.5);
    await notifier().log(80.6, bodyFatPct: 21);

    final entry = await today();
    expect(entry.weightKg, 80.6);
    expect(entry.bodyFatPct, 21);
    expect(entry.bodyFatWatchPct, 22);
    expect(entry.bodyFatScalePct, 20);
  });

  test('a changed lone value or clearBodyFat drops the readings', () async {
    await notifier().log(80, bodyFatWatchPct: 22, bodyFatScalePct: 20);
    await notifier().log(80, bodyFatPct: 18);
    expect((await today()).bodyFatPct, 18);
    expect((await today()).bodyFatWatchPct, isNull);

    await notifier().log(80, clearBodyFat: true);
    expect((await today()).bodyFatPct, isNull);
  });

  test('a single reading is corrected with the stored history bias', () async {
    await db.isar.writeTxn(
      () => db.isar.weightEntrys.putAll([
        for (var i = 1; i <= 5; i++)
          WeightEntry()
            ..measuredOn = DateTime(2026, 12, 28 - i)
            ..weightKg = 80
            ..bodyFatWatchPct = 22
            ..bodyFatScalePct = 20,
      ]),
    );

    await notifier().log(80, bodyFatWatchPct: 23);

    expect((await today()).bodyFatPct, 22);
  });
}
