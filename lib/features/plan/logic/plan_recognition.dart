import 'dart:math';

import '../models/meal_plan.dart';

/// Minimum calibrated probability for *every* check behind a suggestion.
/// A false positive costs the user one tap ("Não é do plano"), a false negative
/// costs one generative estimate.
///
/// Set on 20 text descriptions against a real 5-slot plan (2026-12-28): the 10
/// planned meals scored 0.51 to 0.95, 9 of 10 unplanned ones at most 0.04. Small
/// and text-only, so re-tune with `tool/benchmark_plan_match.dart` when real
/// photos are available or when the model or the questions change.
const planMatchThreshold = 0.5;

/// Documented request limits of the Decisions API.
const _maxQuestions = 1000;
const _maxChoiceOptions = 255;

const _otherKey = 'other';

class PlanMatch {
  const PlanMatch({
    required this.plan,
    required this.slot,
    required this.variant,
    required this.selection,
    required this.confidence,
  });

  final PlanDoc plan;
  final PlanSlot slot;
  final PlanVariant variant;

  /// Same shape as `Meal.planSelectionJson`. Groups the model did not see in
  /// the meal are present with an empty list.
  final Map<String, List<String>> selection;
  final double confidence;
}

String _groupKey(int s, int v, int g) => 's${s}v${v}g$g';
String _coverageKey(int s, int v) => 's${s}v$v';

String _describeOption(PlanDoc plan, PlanOption option) {
  final foods = option.items
      .map((i) => plan.foods[i.foodId]?.name)
      .whereType<String>()
      .toSet()
      .where((name) => name != option.label);
  return foods.isEmpty ? option.label : '${option.label} (${foods.join(', ')})';
}

/// Builds one batch covering every slot and variant: a `choice` per group
/// (which option is in the meal, or none) plus one yes/no per variant (is
/// everything on the plate part of it). Returns an empty map when the plan does
/// not fit in one request.
///
/// Time of day is deliberately absent: the API docs recommend comparing times
/// in code, which [interpretPlanAnswers] does.
Map<String, dynamic> buildPlanQuestions(PlanDoc plan) {
  final questions = <String, dynamic>{};
  for (final (s, slot) in plan.slots.indexed) {
    for (final (v, variant) in slot.variants.indexed) {
      final foods = <String>{};
      for (final (g, group) in variant.groups.indexed) {
        if (group.options.length >= _maxChoiceOptions) return const {};
        final criteria = <String, String>{
          for (final (o, option) in group.options.indexed)
            'o$o': _describeOption(plan, option),
          _otherKey: 'Nenhuma das outras opções faz parte da refeição.',
        };
        foods.addAll(group.options.map((o) => _describeOption(plan, o)));
        questions[_groupKey(s, v, g)] = {
          'type': 'choice',
          'instructions':
              'Considerando a foto e/ou a descrição, qual destas opções de '
              '"${group.label}" faz parte da refeição?',
          'criteria': criteria,
        };
      }
      questions[_coverageKey(s, v)] = {
        'type': 'noul',
        'instructions':
            'Todos os alimentos principais da refeição estão nesta lista? '
            '${foods.join('; ')}',
        'criteria': {
          'true_description':
              'Tudo o que tem calorias relevantes na refeição está na lista. '
              'Água, café sem açúcar, temperos e óleo de preparo não contam.',
          'false_description':
              'Há algum alimento ou bebida calórica fora da lista, ou não há '
              'comida identificável.',
        },
      };
    }
  }
  return questions.length > _maxQuestions ? const {} : questions;
}

double? _probability(Object? raw) => raw is num ? raw.toDouble() : null;

/// How far below the threshold a candidate of the expected slot still counts as
/// a near miss, and how close to the winner's confidence it must be.
const _nearMissMargin = 0.15;
const _nearMissRatio = 0.7;

/// Turns the answers to [buildPlanQuestions] into the best plan match, or
/// `null` when no variant passes [threshold].
///
/// A variant's confidence is its weakest check. Ranking between the passing
/// variants also weighs how much of the variant was seen and whether the slot
/// is the closest one still open at [eatenAt], because lunch and dinner often
/// share the same foods. A winner from another slot is dropped when the
/// expected slot narrowly missed.
PlanMatch? interpretPlanAnswers({
  required PlanDoc plan,
  required Map<String, dynamic> answers,
  required DateTime eatenAt,
  Set<String> loggedSlotIds = const {},
  double threshold = planMatchThreshold,
}) {
  final eatenMinutes = eatenAt.hour * 60 + eatenAt.minute;
  String? expectedSlotId;
  int? closest;
  for (final slot in plan.slots) {
    if (loggedSlotIds.contains(slot.id)) continue;
    final distance = (slot.timeMinutes - eatenMinutes).abs();
    if (closest == null || distance < closest) {
      closest = distance;
      expectedSlotId = slot.id;
    }
  }

  PlanMatch? best;
  var bestRank = 0.0;
  var nearMiss = 0.0;

  for (final (s, slot) in plan.slots.indexed) {
    for (final (v, variant) in slot.variants.indexed) {
      final coverage = answers[_coverageKey(s, v)];
      var confidence = coverage is Map
          ? _probability(coverage['noul']) ?? 0.0
          : 0.0;
      final selection = <String, List<String>>{};
      var required = 0;
      var requiredSeen = 0;
      var seenGroups = 0;

      for (final (g, group) in variant.groups.indexed) {
        final answer = answers[_groupKey(s, v, g)];
        final probabilities = answer is Map ? answer['probabilities'] : null;
        if (probabilities is! Map) {
          confidence = 0;
          break;
        }
        final absent = _probability(probabilities[_otherKey]) ?? 0.0;
        PlanOption? top;
        var topProbability = 0.0;
        for (final (o, option) in group.options.indexed) {
          final p = _probability(probabilities['o$o']) ?? 0.0;
          if (p > topProbability) {
            topProbability = p;
            top = option;
          }
        }
        final seen = top != null && topProbability > absent;
        selection[group.id] = seen ? [top.id] : const [];
        if (seen) seenGroups++;
        confidence = min(confidence, seen ? topProbability : absent);
        if (group.min > 0) {
          required++;
          if (seen) requiredSeen++;
        }
      }

      if (selection.values.every((ids) => ids.isEmpty)) continue;
      if (requiredSeen * 2 < required) continue;

      if (confidence < threshold) {
        if (slot.id == expectedSlotId) nearMiss = max(nearMiss, confidence);
        continue;
      }

      final seenFraction = required == 0
          ? seenGroups / variant.groups.length
          : requiredSeen / required;
      final timeWeight = slot.id == expectedSlotId ? 1.0 : 0.4;
      final rank = confidence * seenFraction * timeWeight;
      if (rank > bestRank) {
        bestRank = rank;
        best = PlanMatch(
          plan: plan,
          slot: slot,
          variant: variant,
          selection: selection,
          confidence: confidence,
        );
      }
    }
  }
  // The same foods in the wrong slot must not win just because the right slot
  // fell slightly short.
  if (best != null &&
      best.slot.id != expectedSlotId &&
      nearMiss >= threshold - _nearMissMargin &&
      nearMiss >= _nearMissRatio * best.confidence) {
    return null;
  }
  return best;
}
