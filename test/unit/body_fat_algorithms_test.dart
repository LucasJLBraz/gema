import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/algorithms/body_fat_algorithms.dart';

void main() {
  const bias = BodyFatBias(meanDiff: 2, sdDiff: 0.5, n: 10);

  test('both readings give the arithmetic mean, ignoring bias', () {
    expect(combineBodyFat(22, 20, bias), (value: 21.0, corrected: false));
  });

  test('a single reading is moved to the two-device mean scale', () {
    expect(combineBodyFat(22, null, bias), (value: 21.0, corrected: true));
    expect(combineBodyFat(null, 20, bias), (value: 21.0, corrected: true));
  });

  test('without bias the reading is raw; without reading it is null', () {
    expect(combineBodyFat(22, null, null), (value: 22.0, corrected: false));
    expect(combineBodyFat(null, null, bias), isNull);
  });

  test('bias needs five pairs; unpaired entries do not count', () {
    final four = [for (var i = 0; i < 4; i++) (21.0, 20.0)];
    expect(pairedBias([...four, (25.0, null), (null, 18.0)]), isNull);
    expect(pairedBias([...four, (21.0, 20.0)])!.n, 5);
  });

  test('bias mean and sample SD', () {
    final result = pairedBias([
      for (final d in [1.0, 2.0, 3.0, 4.0, 5.0]) (20 + d, 20.0),
    ])!;
    expect(result.meanDiff, closeTo(3, 1e-9));
    expect(result.sdDiff, closeTo(1.5811388, 1e-6));
  });

  test('bias uses only the 30 most recent pairs', () {
    final result = pairedBias([
      for (var i = 0; i < 10; i++) (30.0, 20.0),
      for (var i = 0; i < 30; i++) (21.0, 20.0),
    ])!;
    expect(result.n, 30);
    expect(result.meanDiff, closeTo(1, 1e-9));
  });

  test('change is measured against the point about 30 days earlier', () {
    final series = [
      (DateTime(2026, 10, 1), 25.0),
      (DateTime(2026, 11, 1), 22.0),
      (DateTime(2026, 12, 2), 20.0),
    ];
    expect(recentChange(series), (change: -2.0, days: 31));
    expect(recentChange(series.sublist(2)), isNull);
  });

  test('smoothing starts at the first value and lags the observations', () {
    final series = smoothBodyFat([
      (DateTime(2026, 12, 1), 20),
      (DateTime(2026, 12, 2), 30),
    ]);
    expect(series.first.$2, 20);
    expect(series.last.$2, inExclusiveRange(20, 30));
  });
}
