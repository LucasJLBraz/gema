import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/gemini/plan_refine_service.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';

final _plan = parsePlanJson(
  File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
).doc!;

final _variant = _plan.slotById('cafe')!.variants.first;

// Pão 50 g: 150 kcal, 4 g protein. Ovos 100 g: 146 kcal, 13 g protein.
const _selection = {
  'carbo': ['pao'],
  'proteina': ['ovos'],
};

const _cake = PlanExtra(
  name: 'Bolo',
  grams: 60,
  kcalMin: 160,
  kcalMax: 280,
  kcalPoint: 200,
  protein: 10,
);

const _components = <PlanRefineComponent>[
  (id: 'carbo', names: ['Pão francês'], grams: 50),
];

PlanEstimate _estimate(PlanDetail detail) => computePlanMeal(
  plan: _plan,
  variant: _variant,
  selection: _selection,
  detail: detail,
);

void main() {
  test('without detail: the planned totals, ±10%', () {
    final estimate = _estimate(PlanDetail.empty);
    expect(
      estimate.point,
      computeSelectionTotals(
        plan: _plan,
        variant: _variant,
        selection: _selection,
      ),
    );
    expect((estimate.min.kcal, estimate.max.kcal), (266, 326));
  });

  test('each portion scales its group and sets its own range', () {
    final estimate = _estimate(
      const PlanDetail(
        portions: {
          'carbo': PlanPortion(
            level: PortionLevel.more,
            basis: PortionBasis.photo,
          ),
          'proteina': PlanPortion.weighed(50),
        },
      ),
    );
    // Pão 150 × 1.35 = 202.5 (-20%/+30%); ovos weighed at half = 73, exact.
    expect(estimate.point.kcal, 276);
    expect((estimate.min.kcal, estimate.max.kcal), (235, 336));

    final less = _estimate(
      const PlanDetail(
        portions: {'carbo': PlanPortion(level: PortionLevel.less)},
      ),
    );
    // 150 × 0.7 = 105 ±15%; 146 ±10%.
    expect((less.min.kcal, less.point.kcal, less.max.kcal), (221, 251, 281));
  });

  test('extras add their own range, macros in the same proportion', () {
    final plain = _estimate(PlanDetail.empty);
    final estimate = _estimate(const PlanDetail(extras: [_cake]));
    expect(estimate.point.kcal, plain.point.kcal + 200);
    expect(estimate.min.kcal, plain.min.kcal + 160);
    expect(estimate.max.kcal, plain.max.kcal + 280);
    // 17 g planned (15.3 to 18.7) + 10 g (8 to 14).
    expect(
      (estimate.min.protein, estimate.point.protein, estimate.max.protein),
      (23, 27, 33),
    );
  });

  test('components carry the portion and the extras', () {
    final drafts = buildPlanComponentDrafts(
      plan: _plan,
      variant: _variant,
      selection: _selection,
      detail: const PlanDetail(
        portions: {'proteina': PlanPortion.weighed(150)},
        extras: [_cake],
      ),
    );
    expect(drafts.map((d) => (d.name, d.estimatedMassG, d.kcalPoint)), [
      ('Pão francês', 50, 150),
      ('Ovo', 150, 219),
      ('Bolo', 60, 200),
    ]);
  });

  test('detail round-trips and malformed JSON counts as empty', () {
    const detail = PlanDetail(
      portions: {'carbo': PlanPortion.weighed(72.5)},
      extras: [_cake],
      offPlan: true,
      note: 'pão e bolo',
    );
    final back = PlanDetail.decode(detail.encode());
    expect(back.encode(), detail.encode());
    expect(back.portions['carbo']!.grams, 72.5);
    expect(PlanDetail.empty.encode(), isNull);

    for (final raw in [
      null,
      'nope',
      '[1]',
      '{"portions":3,"extras":{},"offPlan":"yes"}',
      '{"portions":{"carbo":{"level":"huge","basis":"photo"}}}',
      '{"portions":{"carbo":{"level":"planned","basis":"weighed"}}}',
      '{"portions":{"carbo":{"level":"planned","basis":"weighed","grams":-1}}}',
      '{"portions":{"carbo":{"level":"planned","basis":"weighed","grams":1e999}}}',
      '{"extras":[{"name":""},{"name":"x"},5]}',
    ]) {
      expect(PlanDetail.decode(raw).encode(), isNull, reason: '$raw');
    }
  });

  test('weighed grams must be positive, finite and at most 2000', () {
    for (final grams in [0, -5, 2000.5, double.nan, double.infinity]) {
      expect(isValidPortionGrams(grams), isFalse, reason: '$grams');
    }
    expect(isValidPortionGrams(2000), isTrue);
  });

  group('refine parser', () {
    test('clamps values and ignores unknown ids', () {
      final result = parsePlanRefinement({
        'portions': [
          {'id': 'carbo', 'grams': 80},
          {'id': 'sobremesa', 'grams': 80},
          {'id': 'carbo', 'grams': -3},
          'junk',
        ],
        'extras': [
          {
            'name': '  Bolo ',
            'grams': 99999,
            'kcal_min': 9000,
            'kcal_max': -1,
            'kcal_point': 5000,
            'protein_g': -2,
            'carb_g': 'muito',
          },
          {'name': '', 'kcal_point': 100},
          {'name': 'Sem energia'},
        ],
      }, _components);

      expect(result.grams, {'carbo': 80});
      final cake = result.extras.single;
      expect(cake.name, 'Bolo');
      expect(cake.grams, isNull);
      expect((cake.kcalMin, cake.kcalPoint, cake.kcalMax), (3000, 3000, 3000));
      expect((cake.protein, cake.carb), (0, 0));
    });

    test('keeps at most 8 extras and never a recognized food', () {
      final result = parsePlanRefinement({
        'extras': [
          {'name': 'pao frances', 'kcal_point': 150},
          for (var i = 0; i < 12; i++) {'name': 'Item $i', 'kcal_point': 10},
        ],
      }, _components);
      expect(result.extras, hasLength(8));
      expect(result.extras.first.name, 'Item 0');

      expect(
        parsePlanRefinement({
          'extras': [
            {'name': 'Pão francês', 'kcal_point': 150},
          ],
        }, _components).extras,
        isEmpty,
      );
    });

    test('unreadable extras are a failure, not "nothing extra"', () {
      for (final extras in [
        null,
        'bolo',
        [
          {'kcal_point': 10},
        ],
      ]) {
        expect(
          () => parsePlanRefinement({'extras': extras}, _components),
          throwsFormatException,
          reason: '$extras',
        );
      }
    });
  });
}
