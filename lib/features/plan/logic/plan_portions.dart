import 'dart:convert';
import 'dart:math';

import '../models/meal_plan.dart';

/// How much of the planned portion was eaten, per food group of a plan meal,
/// plus what was eaten outside the plan. Pure: stored as JSON in
/// `Meal.planDetailJson`.

class PlanTotals {
  const PlanTotals({
    required this.kcal,
    required this.protein,
    required this.carb,
    required this.fat,
  });

  static const zero = PlanTotals(kcal: 0, protein: 0, carb: 0, fat: 0);

  final int kcal;
  final int protein;
  final int carb;
  final int fat;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlanTotals &&
          kcal == other.kcal &&
          protein == other.protein &&
          carb == other.carb &&
          fat == other.fat;

  @override
  int get hashCode => Object.hash(kcal, protein, carb, fat);
}

/// Point value of a plan meal with its honest range.
class PlanEstimate {
  const PlanEstimate({
    required this.min,
    required this.point,
    required this.max,
  });

  final PlanTotals min;
  final PlanTotals point;
  final PlanTotals max;
}

enum PortionLevel {
  less(0.7),
  planned(1),
  more(1.35);

  const PortionLevel(this.factor);
  final double factor;
}

/// Where the portion came from: the AI's look, the user's word or a scale.
enum PortionBasis { photo, stated, weighed }

// Range half-widths, as fractions of the point value. Initial guesses, to be
// tuned with weighed photos.
const photoRangeBelow = 0.20;
const photoRangeAbove = 0.30;
const statedPlannedRange = 0.10;
const statedChangedRange = 0.15;

const maxPortionGrams = 2000.0;
const maxPlanExtras = 8;
const _maxExtraKcal = 3000;
const _maxExtraMacro = 500;

bool isValidPortionGrams(num? grams) =>
    grams != null && grams.isFinite && grams > 0 && grams <= maxPortionGrams;

class PlanPortion {
  const PlanPortion({
    this.level = PortionLevel.planned,
    this.basis = PortionBasis.stated,
    this.grams,
  });

  const PlanPortion.weighed(double this.grams)
    : level = PortionLevel.planned,
      basis = PortionBasis.weighed;

  final PortionLevel level;
  final PortionBasis basis;

  /// Only set when [basis] is [PortionBasis.weighed].
  final double? grams;

  Map<String, Object?> toJson() => {
    'level': level.name,
    'basis': basis.name,
    if (grams != null) 'grams': grams,
  };

  static PlanPortion? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final level = PortionLevel.values.asNameMap()[raw['level']];
    final basis = PortionBasis.values.asNameMap()[raw['basis']];
    if (level == null || basis == null) return null;
    if (basis != PortionBasis.weighed) {
      return PlanPortion(level: level, basis: basis);
    }
    final grams = raw['grams'];
    if (grams is! num || !isValidPortionGrams(grams)) return null;
    return PlanPortion.weighed(grams.toDouble());
  }
}

/// Food eaten outside the plan, estimated on its own.
class PlanExtra {
  const PlanExtra({
    required this.name,
    this.grams,
    required this.kcalMin,
    required this.kcalMax,
    required this.kcalPoint,
    this.protein = 0,
    this.carb = 0,
    this.fat = 0,
    this.foodGroup = 'outro',
    this.prep = 'desconhecido',
  });

  final String name;
  final double? grams;
  final int kcalMin;
  final int kcalMax;
  final int kcalPoint;
  final double protein;
  final double carb;
  final double fat;
  final String foodGroup;
  final String prep;

  /// Same keys as the model's response, so one clamping parser serves both the
  /// stored JSON and the untrusted answer. Null without a name or a point kcal.
  static PlanExtra? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    if (name is! String || name.trim().isEmpty) return null;

    double? clamped(String key, int top) {
      final value = raw[key];
      if (value is! num || !value.isFinite) return null;
      return value.clamp(0, top).toDouble();
    }

    final point = clamped('kcal_point', _maxExtraKcal)?.round();
    if (point == null) return null;
    final low = clamped('kcal_min', _maxExtraKcal)?.round() ?? point;
    final high = clamped('kcal_max', _maxExtraKcal)?.round() ?? point;
    final grams = raw['grams'];
    final group = raw['grupo_alimentar'];
    final prep = raw['metodo_preparo'];

    return PlanExtra(
      name: name.trim(),
      grams: grams is num && isValidPortionGrams(grams)
          ? grams.toDouble()
          : null,
      kcalMin: min(low, point),
      kcalMax: max(high, point),
      kcalPoint: point,
      protein: clamped('protein_g', _maxExtraMacro) ?? 0,
      carb: clamped('carb_g', _maxExtraMacro) ?? 0,
      fat: clamped('fat_g', _maxExtraMacro) ?? 0,
      foodGroup: group is String ? group : 'outro',
      prep: prep is String ? prep : 'desconhecido',
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    if (grams != null) 'grams': grams,
    'kcal_min': kcalMin,
    'kcal_max': kcalMax,
    'kcal_point': kcalPoint,
    'protein_g': protein,
    'carb_g': carb,
    'fat_g': fat,
    'grupo_alimentar': foodGroup,
    'metodo_preparo': prep,
  };
}

class PlanDetail {
  const PlanDetail({
    this.portions = const {},
    this.extras = const [],
    this.offPlan = false,
    this.note,
  });

  static const empty = PlanDetail();

  /// Keyed by group id. A group without an entry is planned, as stated.
  final Map<String, PlanPortion> portions;
  final List<PlanExtra> extras;

  /// Something outside the plan was seen and is not itemised yet.
  final bool offPlan;

  /// The user's own words, kept while a second analysis is owed: confirming the
  /// meal replaces `userNote` with the plan's title.
  final String? note;

  /// Tolerant: anything malformed counts as absent.
  factory PlanDetail.decode(String? raw) {
    if (raw == null) return empty;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return empty;
      final portions = <String, PlanPortion>{};
      final rawPortions = json['portions'];
      if (rawPortions is Map) {
        for (final MapEntry(:key, :value) in rawPortions.entries) {
          final portion = PlanPortion.fromJson(value);
          if (key is String && portion != null) portions[key] = portion;
        }
      }
      final extras = json['extras'];
      final note = json['note'];
      return PlanDetail(
        portions: portions,
        extras: extras is List
            ? extras
                  .map(PlanExtra.fromJson)
                  .whereType<PlanExtra>()
                  .take(maxPlanExtras)
                  .toList()
            : const [],
        offPlan: json['offPlan'] == true,
        note: note is String ? note : null,
      );
    } on FormatException {
      return empty;
    }
  }

  String? encode() {
    final hasNote = note != null && note!.isNotEmpty;
    if (portions.isEmpty && extras.isEmpty && !offPlan && !hasNote) return null;
    return jsonEncode({
      if (portions.isNotEmpty)
        'portions': {for (final e in portions.entries) e.key: e.value.toJson()},
      if (extras.isNotEmpty) 'extras': [for (final e in extras) e.toJson()],
      if (offPlan) 'offPlan': true,
      if (hasNote) 'note': note,
    });
  }

  PlanDetail withPortion(String groupId, PlanPortion portion) => PlanDetail(
    portions: {...portions, groupId: portion},
    extras: extras,
    offPlan: offPlan,
    note: note,
  );

  PlanDetail withoutExtra(PlanExtra extra) {
    final target = jsonEncode(extra.toJson());
    final index = extras.indexWhere((e) => jsonEncode(e.toJson()) == target);
    if (index < 0) return this;
    return PlanDetail(
      portions: portions,
      extras: [...extras]..removeAt(index),
      offPlan: offPlan,
      note: note,
    );
  }
}

List<PlanOption> selectedInGroup(
  PlanGroup group,
  Map<String, List<String>> selection,
) => (selection[group.id] ?? const <String>[])
    .map(group.optionById)
    .whereType<PlanOption>()
    .toList();

double plannedGrams(Iterable<PlanOption> options) => options.fold(
  0,
  (sum, option) => option.items.fold(sum, (s, item) => s + item.grams),
);

/// Multiplier over the planned amounts of the [selected] options of one group.
double portionFactor(PlanPortion? portion, Iterable<PlanOption> selected) {
  if (portion == null) return 1;
  if (portion.basis != PortionBasis.weighed) return portion.level.factor;
  final planned = plannedGrams(selected);
  return planned > 0 ? portion.grams! / planned : 1;
}

(double, double) _rangeOf(PlanPortion? portion) => switch (portion?.basis) {
  PortionBasis.photo => (photoRangeBelow, photoRangeAbove),
  PortionBasis.weighed => (0, 0),
  _ =>
    (portion?.level ?? PortionLevel.planned) == PortionLevel.planned
        ? (statedPlannedRange, statedPlannedRange)
        : (statedChangedRange, statedChangedRange),
};

/// Point and range of a plan meal. Sums in double and rounds only at the end;
/// mins and maxes add linearly, like the day totals do.
PlanEstimate computePlanMeal({
  required PlanDoc plan,
  required PlanVariant variant,
  required Map<String, List<String>> selection,
  PlanDetail detail = PlanDetail.empty,
}) {
  // kcal, protein, carb, fat.
  final low = List<double>.filled(4, 0);
  final point = List<double>.filled(4, 0);
  final high = List<double>.filled(4, 0);

  void add(List<double> into, List<double> values, double scale) {
    for (var i = 0; i < into.length; i++) {
      into[i] += values[i] * scale;
    }
  }

  for (final group in variant.groups) {
    final options = selectedInGroup(group, selection);
    final portion = detail.portions[group.id];
    final factor = portionFactor(portion, options);
    final (below, above) = _rangeOf(portion);
    for (final option in options) {
      for (final item in option.items) {
        final food = plan.foods[item.foodId];
        if (food == null) continue;
        final scale = item.grams / 100.0 * factor;
        final values = [
          food.per100g.kcal * scale,
          food.per100g.proteinG * scale,
          food.per100g.carbG * scale,
          food.per100g.fatG * scale,
        ];
        add(low, values, 1 - below);
        add(point, values, 1);
        add(high, values, 1 + above);
      }
    }
  }

  for (final extra in detail.extras) {
    final macros = [0.0, extra.protein, extra.carb, extra.fat];
    final kcal = extra.kcalPoint;
    add(point, macros, 1);
    // Macros get the same relative range as the extra's kcal.
    add(low, macros, kcal > 0 ? extra.kcalMin / kcal : 1);
    add(high, macros, kcal > 0 ? extra.kcalMax / kcal : 1);
    low[0] += extra.kcalMin;
    point[0] += kcal;
    high[0] += extra.kcalMax;
  }

  PlanTotals round(List<double> v) => PlanTotals(
    kcal: v[0].round(),
    protein: v[1].round(),
    carb: v[2].round(),
    fat: v[3].round(),
  );

  return PlanEstimate(min: round(low), point: round(point), max: round(high));
}
