import 'dart:math';

import '../models/meal_plan.dart';
import 'plan_portions.dart';

/// Minimum calibrated probability for *every* check behind a suggestion.
/// A false positive costs the user one tap ("Não é do plano"), a false negative
/// costs one generative estimate.
///
/// Set on 20 text descriptions against a real 5-slot plan (2026-12-28): the 10
/// planned meals scored 0.51 to 0.95, 9 of 10 unplanned ones at most 0.04. Small
/// and text-only, so re-tune with `tool/benchmark_plan_match.dart` when real
/// photos are available or when the model or the questions change.
const planMatchThreshold = 0.5;

/// Probability a portion answer needs before it counts; below it the portion is
/// kept as planned and marked doubtful. Uncalibrated: no weighed photos yet.
const portionThreshold = 0.6;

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
    this.portions = const {},
    this.offPlan = false,
    this.portionDoubt = false,
  });

  final PlanDoc plan;
  final PlanSlot slot;
  final PlanVariant variant;

  /// Same shape as `Meal.planSelectionJson`. Groups the model did not see in
  /// the meal are present with an empty list.
  final Map<String, List<String>> selection;
  final double confidence;

  /// Portion seen for each recognized group, keyed by group id.
  final Map<String, PlanPortion> portions;

  /// The meal also holds food outside [variant], not estimated yet.
  final bool offPlan;

  /// Some portion could not be judged.
  final bool portionDoubt;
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

String _describePortion(PlanOption option) {
  final grams = '${plannedGrams([option]).round()} g';
  final measure = option.measure.contains(grams)
      ? option.measure
      : '${option.measure} ($grams)';
  return '${option.label}: $measure';
}

/// Builds one batch covering every slot and variant: two `choice` per group
/// (which option is in the meal, or none, and how large its portion is) plus one
/// yes/no per variant (is everything on the plate part of it). Returns an empty
/// map when the plan does not fit in one request.
///
/// Time of day is deliberately absent: the API docs recommend comparing times
/// in code, which [interpretPlanAnswers] does.
///
/// With [slotId], only that slot is asked about.
Map<String, dynamic> buildPlanQuestions(PlanDoc plan, {String? slotId}) {
  final questions = <String, dynamic>{};
  for (final (s, slot) in plan.slots.indexed) {
    if (slotId != null && slot.id != slotId) continue;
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
        questions['${_groupKey(s, v, g)}p'] = {
          'type': 'choice',
          'instructions':
              'Considerando a foto e/ou a descrição, a porção do alimento de '
              '"${group.label}" é menor, parecida ou maior que a planejada? '
              'Porção planejada: '
              '${group.options.map(_describePortion).join('; ')}',
          'criteria': {
            'less': 'Menor que a porção planejada.',
            'planned': 'Parecida com a porção planejada.',
            'more': 'Maior que a porção planejada.',
            'unclear': 'A foto ou descrição não permite comparar.',
          },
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

/// Portion level of one answer, and whether it was too unsure to use. A missing
/// or malformed answer is neither: it never blocks a match.
(PortionLevel, bool) _portionAnswer(Object? answer) {
  final probabilities = answer is Map ? answer['probabilities'] : null;
  if (probabilities is! Map) return (PortionLevel.planned, false);
  var level = PortionLevel.planned;
  var top = 0.0;
  var answered = _probability(probabilities['unclear']) != null;
  for (final candidate in PortionLevel.values) {
    final p = _probability(probabilities[candidate.name]);
    if (p == null) continue;
    answered = true;
    if (p > top) {
      top = p;
      level = candidate;
    }
  }
  if (!answered) return (PortionLevel.planned, false);
  return top >= portionThreshold
      ? (level, false)
      : (PortionLevel.planned, true);
}

/// How far below the threshold a candidate of the expected slot still counts as
/// a near miss, and how close to the winner's confidence it must be.
const _nearMissMargin = 0.15;
const _nearMissRatio = 0.7;

/// Turns the answers to [buildPlanQuestions] into the best plan match, or
/// `null` when no variant passes [threshold].
///
/// A variant's confidence is its weakest check. A variant whose groups all pass
/// but whose coverage does not (something else is on the plate) is a partial
/// match when more than half of its required groups were seen, and ranks at half
/// its value. Ranking between the passing
/// variants also weighs how much of the variant was seen and whether the slot
/// is the closest one still open at [eatenAt], because lunch and dinner often
/// share the same foods. A winner from another slot is dropped when the
/// expected slot narrowly missed.
///
/// With [slotId] the user already said which slot it is: its best variant always
/// comes back, however weak, even with nothing recognized (empty selection).
PlanMatch? interpretPlanAnswers({
  required PlanDoc plan,
  required Map<String, dynamic> answers,
  required DateTime eatenAt,
  Set<String> loggedSlotIds = const {},
  double threshold = planMatchThreshold,
  String? slotId,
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
    if (slotId != null && slot.id != slotId) continue;
    for (final (v, variant) in slot.variants.indexed) {
      final coverage = answers[_coverageKey(s, v)];
      final covered = coverage is Map ? _probability(coverage['noul']) : null;
      if (covered == null && slotId == null) continue;
      var confidence = 1.0;
      var portionDoubt = false;
      final portions = <String, PlanPortion>{};
      final selection = <String, List<String>>{};
      var required = 0;
      var requiredSeen = 0;
      var seenGroups = 0;
      var evidence = 0.0;

      for (final (g, group) in variant.groups.indexed) {
        final answer = answers[_groupKey(s, v, g)];
        final probabilities = answer is Map ? answer['probabilities'] : null;
        if (probabilities is! Map) {
          confidence = 0;
          if (slotId == null) break;
          selection[group.id] = const [];
          continue;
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
        if (seen) {
          seenGroups++;
          evidence += topProbability;
          final (level, doubt) = _portionAnswer(
            answers['${_groupKey(s, v, g)}p'],
          );
          portions[group.id] = PlanPortion(
            level: level,
            basis: PortionBasis.photo,
          );
          portionDoubt = portionDoubt || doubt;
        }
        confidence = min(confidence, seen ? topProbability : absent);
        if (group.min > 0) {
          required++;
          if (seen) requiredSeen++;
        }
      }

      if (slotId != null) {
        final rank = evidence / variant.groups.length + (covered ?? 0);
        if (best == null || rank > bestRank) {
          bestRank = rank;
          best = PlanMatch(
            plan: plan,
            slot: slot,
            variant: variant,
            selection: selection,
            confidence: confidence,
            portions: portions,
            offPlan: (covered ?? 0) < threshold,
            portionDoubt: portionDoubt,
          );
        }
        continue;
      }

      if (selection.values.every((ids) => ids.isEmpty)) continue;
      if (requiredSeen * 2 < required) continue;

      final offPlan = covered! < threshold;
      if (offPlan) {
        final mostlySeen = required == 0
            ? seenGroups * 2 > variant.groups.length
            : requiredSeen * 2 > required;
        if (!mostlySeen) continue;
      } else {
        confidence = min(confidence, covered);
      }

      if (confidence < threshold) {
        if (slot.id == expectedSlotId) nearMiss = max(nearMiss, confidence);
        continue;
      }

      final seenFraction = required == 0
          ? seenGroups / variant.groups.length
          : requiredSeen / required;
      final timeWeight = slot.id == expectedSlotId ? 1.0 : 0.4;
      final rank = confidence * seenFraction * timeWeight * (offPlan ? 0.5 : 1);
      if (rank > bestRank) {
        bestRank = rank;
        best = PlanMatch(
          plan: plan,
          slot: slot,
          variant: variant,
          selection: selection,
          confidence: confidence,
          portions: portions,
          offPlan: offPlan,
          portionDoubt: portionDoubt,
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
