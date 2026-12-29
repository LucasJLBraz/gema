import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/plan_portions.dart';
import 'package:gema/features/plan/logic/plan_recognition.dart';
import 'package:gema/features/plan/models/meal_plan.dart';

final PlanDoc _plan = parsePlanJson(
  File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
).doc!;

/// Answers saying "none of this is in the meal" for every question.
Map<String, dynamic> _nothing() => {
  for (final MapEntry(:key, :value) in buildPlanQuestions(_plan).entries)
    key: (value as Map)['type'] == 'noul'
        ? {'type': 'noul', 'noul': 0.02}
        : {
            'type': 'choice',
            'probabilities': {'other': 0.97},
          },
};

Map<String, dynamic> _choice(String option, [double p = 0.95]) => {
  'type': 'choice',
  'probabilities': {option: p, 'other': 1 - p},
};

Map<String, dynamic> _covered([double p = 0.95]) => {'type': 'noul', 'noul': p};

void main() {
  final morning = DateTime(2026, 12, 28, 8, 20);
  final evening = DateTime(2026, 12, 28, 18, 30);

  test('builds two questions per group plus one per variant', () {
    final questions = buildPlanQuestions(_plan);

    expect(
      questions.keys,
      unorderedEquals([
        for (final group in [
          's0v0g0',
          's0v0g1',
          's1v0g0',
          's1v0g1',
          's1v1g0',
        ]) ...[group, '${group}p'],
        's0v0',
        's1v0',
        's1v1',
      ]),
    );
    final portion = questions['s0v0g1p'] as Map;
    expect((portion['criteria'] as Map).keys, [
      'less',
      'planned',
      'more',
      'unclear',
    ]);
    expect(
      portion['instructions'],
      contains('Ovos: 2 ovos (100 g); Frango: 2 colheres (30 g)'),
    );
    final protein = questions['s0v0g1'] as Map;
    expect(protein['type'], 'choice');
    expect(protein['criteria'], {
      'o0': 'Ovos (Ovo)',
      'o1': 'Frango',
      'other': isNotEmpty,
    });
  });

  test('a chosen slot limits the questions and always gives a match', () {
    final questions = buildPlanQuestions(_plan, slotId: 'cafe');
    expect(questions.keys, everyElement(startsWith('s0')));

    // Far below the threshold, and another slot fits better.
    final weak = interpretPlanAnswers(
      plan: _plan,
      eatenAt: evening,
      slotId: 'cafe',
      answers: _nothing()
        ..['s0v0g0'] = {
          'type': 'choice',
          'probabilities': {'o0': 0.3, 'other': 0.2},
        }
        ..['s1v0g0'] = _choice('o0')
        ..['s1v0g1'] = _choice('o0')
        ..['s1v0'] = _covered(),
    )!;
    expect(weak.slot.id, 'cafe');
    expect(weak.selection, {
      'carbo': ['pao'],
      'proteina': isEmpty,
    });
    expect(weak.offPlan, isTrue);

    final nothing = interpretPlanAnswers(
      plan: _plan,
      eatenAt: evening,
      slotId: 'cafe',
      answers: const {},
    )!;
    expect(nothing.selection.values, everyElement(isEmpty));
  });

  test('a chosen slot still picks its best variant', () {
    final slot = _plan.slots[1];
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: morning,
      slotId: slot.id,
      answers: _nothing()
        ..['s1v1g0'] = _choice('o0')
        ..['s1v1'] = _covered(),
    )!;
    expect(match.variant.id, slot.variants[1].id);
    expect(match.offPlan, isFalse);
  });

  test('matches the slot, variant and options seen in the meal', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: morning,
      answers: _nothing()
        ..['s0v0g0'] = _choice('o0')
        ..['s0v0g1'] = _choice('o1', 0.9)
        ..['s0v0'] = _covered(),
    )!;

    expect(match.slot.id, 'cafe');
    expect(match.selection, {
      'carbo': ['pao'],
      'proteina': ['frango'],
    });
    expect(match.confidence, closeTo(0.9, 1e-9));
  });

  test('food outside the plan gives a partial match', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: morning,
      answers: _nothing()
        ..['s0v0g0'] = _choice('o0')
        ..['s0v0g1'] = _choice('o0', 0.9)
        ..['s0v0'] = _covered(0.3),
    )!;

    expect(match.offPlan, isTrue);
    expect(match.confidence, closeTo(0.9, 1e-9));
    expect(match.portionDoubt, isFalse);
  });

  test('half of the required groups is not enough for a partial match', () {
    expect(
      interpretPlanAnswers(
        plan: _plan,
        eatenAt: morning,
        answers: _nothing()
          ..['s0v0g0'] = _choice('o0')
          ..['s0v0'] = _covered(0.3),
      ),
      isNull,
    );
  });

  test('a full match beats a partial one in the same slot', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: evening,
      answers: _nothing()
        ..['s1v0g0'] = _choice('o0')
        ..['s1v0g1'] = _choice('o0')
        ..['s1v0'] = _covered(0.3)
        ..['s1v1g0'] = _choice('o0', 0.6)
        ..['s1v1'] = _covered(0.6),
    )!;

    expect((match.variant.id, match.offPlan), ('lanche', false));
  });

  test('portion answers set the level or leave a doubt', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: morning,
      answers: _nothing()
        ..['s0v0g0'] = _choice('o0')
        ..['s0v0g0p'] = {
          'type': 'choice',
          'probabilities': {'more': 0.7, 'planned': 0.3},
        }
        ..['s0v0g1'] = _choice('o0')
        ..['s0v0g1p'] = {
          'type': 'choice',
          'probabilities': {'unclear': 0.8, 'less': 0.2},
        }
        ..['s0v0'] = _covered(),
    )!;

    expect(match.portions['carbo']!.level, PortionLevel.more);
    expect(match.portions['proteina']!.level, PortionLevel.planned);
    expect(match.portions.values.map((p) => p.basis).toSet(), {
      PortionBasis.photo,
    });
    expect(match.portionDoubt, isTrue);
  });

  test('a missing or malformed portion answer is planned without doubt', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: morning,
      answers: _nothing()
        ..['s0v0g0'] = _choice('o0')
        ..['s0v0g0p'] = 'garbage'
        ..['s0v0g1'] = _choice('o0')
        ..remove('s0v0g1p')
        ..['s0v0'] = _covered(),
    )!;

    expect(match.portions.values.map((p) => p.level).toSet(), {
      PortionLevel.planned,
    });
    expect(match.portionDoubt, isFalse);
  });

  test('hesitation between options blocks the match', () {
    expect(
      interpretPlanAnswers(
        plan: _plan,
        eatenAt: morning,
        answers: _nothing()
          ..['s0v0g0'] = _choice('o0')
          ..['s0v0g1'] = {
            'type': 'choice',
            'probabilities': {'o0': 0.45, 'o1': 0.45, 'other': 0.1},
          }
          ..['s0v0'] = _covered(),
      ),
      isNull,
    );
  });

  test('an unseen group stays empty instead of taking the default', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: evening,
      answers: _nothing()
        ..['s1v0g0'] = _choice('o0')
        ..['s1v0'] = _covered(),
    )!;

    expect(match.slot.id, 'jantar');
    expect(match.selection, {
      'carne': ['frango'],
      'salada': <String>[],
    });
  });

  test('time and open slots break ties between similar meals', () {
    // Only bread: half of the "cafe" slot and all of the "jantar" snack.
    Map<String, dynamic> bread() => _nothing()
      ..['s0v0g0'] = _choice('o0')
      ..['s0v0'] = _covered()
      ..['s1v1g0'] = _choice('o0')
      ..['s1v1'] = _covered();

    PlanMatch? at(DateTime when, [Set<String> logged = const {}]) =>
        interpretPlanAnswers(
          plan: _plan,
          eatenAt: when,
          answers: bread(),
          loggedSlotIds: logged,
        );

    expect(at(morning)!.slot.id, 'cafe');
    expect(at(evening)!.slot.id, 'jantar');
    expect(at(morning, {'cafe'})!.slot.id, 'jantar');
  });

  test('a weak match in the right slot never yields to the wrong slot', () {
    expect(
      interpretPlanAnswers(
        plan: _plan,
        eatenAt: morning,
        threshold: 0.8,
        answers: _nothing()
          ..['s0v0g0'] = _choice('o0', 0.75)
          ..['s0v0g1'] = _choice('o0', 0.75)
          ..['s0v0'] = _covered()
          ..['s1v1g0'] = _choice('o0', 0.85)
          ..['s1v1'] = _covered(),
      ),
      isNull,
    );
  });

  test('noise in the right slot does not veto a strong match elsewhere', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: morning,
      answers: _nothing()
        ..['s0v0g0'] = _choice('o0', 0.4)
        ..['s0v0g1'] = _choice('o0', 0.4)
        ..['s0v0'] = _covered()
        ..['s1v1g0'] = _choice('o0')
        ..['s1v1'] = _covered(),
    );
    expect(match?.variant.id, 'lanche');
  });

  test('a passing variant beats a higher-ranked one below the threshold', () {
    final match = interpretPlanAnswers(
      plan: _plan,
      eatenAt: evening,
      answers: _nothing()
        ..['s1v0g0'] = _choice('o0', 0.9)
        ..['s1v0'] = _covered(0.9)
        ..['s1v1g0'] = _choice('o0', 0.48)
        ..['s1v1'] = _covered(0.48),
    );
    expect(match?.variant.id, 'prato');
  });

  test('an all-optional variant is ranked by how much of it was seen', () {
    final json =
        jsonDecode(
              File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    for (final group in json['slots'][1]['variants'][0]['groups'] as List) {
      (group as Map)['min'] = 0;
    }
    final match = interpretPlanAnswers(
      plan: parsePlanJson(jsonEncode(json)).doc!,
      eatenAt: evening,
      answers: _nothing()
        ..['s1v0g0'] = _choice('o0', 0.9)
        ..['s1v0'] = _covered(0.9)
        ..['s1v1g0'] = _choice('o0', 0.8)
        ..['s1v1'] = _covered(0.8),
    );
    expect(match?.variant.id, 'lanche');
  });

  test('missing or malformed answers never match', () {
    expect(
      interpretPlanAnswers(plan: _plan, eatenAt: morning, answers: const {}),
      isNull,
    );
    expect(
      interpretPlanAnswers(
        plan: _plan,
        eatenAt: morning,
        answers: {
          for (final key in buildPlanQuestions(_plan).keys) key: 'unexpected',
        },
      ),
      isNull,
    );
  });
}
