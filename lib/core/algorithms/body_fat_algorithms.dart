import 'dart:math';

import 'weight_algorithms.dart';

/// Paired difference (watch − scale) between the two body-fat devices.
class BodyFatBias {
  const BodyFatBias({
    required this.meanDiff,
    required this.sdDiff,
    required this.n,
  });

  final double meanDiff; // p.p.
  final double sdDiff; // sample SD (n-1), p.p.
  final int n;
}

/// Bias over the most recent [window] pairs having both readings.
/// [readings] must be ordered oldest first. Null when fewer than [minPairs].
BodyFatBias? pairedBias(
  Iterable<(double? watch, double? scale)> readings, {
  int window = 30,
  int minPairs = 5,
}) {
  final all = [
    for (final (watch, scale) in readings)
      if (watch != null && scale != null) watch - scale,
  ];
  final diffs = all.sublist(max(0, all.length - window));
  final n = diffs.length;
  if (n < minPairs) return null;

  final mean = diffs.reduce((a, b) => a + b) / n;
  final squares = diffs.fold(0.0, (s, d) => s + (d - mean) * (d - mean));
  return BodyFatBias(meanDiff: mean, sdDiff: sqrt(squares / (n - 1)), n: n);
}

/// Value on the two-device mean scale. With a single reading and a known bias
/// it is shifted by half the bias, so that days with one device do not create
/// artificial jumps in the trend. Null when there is no reading.
({double value, bool corrected})? combineBodyFat(
  double? watch,
  double? scale,
  BodyFatBias? bias,
) {
  if (watch != null && scale != null) {
    return (value: (watch + scale) / 2, corrected: false);
  }
  final single = watch ?? scale;
  if (single == null) return null;
  if (bias == null) return (value: single, corrected: false);
  final half = bias.meanDiff / 2;
  return (
    value: watch != null ? single - half : single + half,
    corrected: true,
  );
}

/// Time-aware EMA over a body-fat series ordered oldest first.
List<(DateTime, double)> smoothBodyFat(List<(DateTime, double)> raw) {
  final result = <(DateTime, double)>[];
  for (final (date, value) in raw) {
    result.add((
      date,
      result.isEmpty
          ? value
          : timeAwareEma(
              previous: result.last.$2,
              observed: value,
              deltaDays: date.difference(result.last.$1).inHours / 24.0,
            ),
    ));
  }
  return result;
}

/// Change from the last point at least [days] before the latest one (or the
/// first point, for shorter histories). Null with fewer than two points.
({double change, int days})? recentChange(
  List<(DateTime, double)> series, {
  int days = 30,
}) {
  if (series.length < 2) return null;
  final last = series.last;
  final cutoff = last.$1.subtract(Duration(days: days));
  final base = series.lastWhere(
    (p) => !p.$1.isAfter(cutoff),
    orElse: () => series.first,
  );
  return (
    change: last.$2 - base.$2,
    days: (last.$1.difference(base.$1).inHours / 24).round(),
  );
}

/// One decimal place with a pt-BR decimal comma.
String formatDecimalPtBr(double value) =>
    value.toStringAsFixed(1).replaceAll('.', ',');
