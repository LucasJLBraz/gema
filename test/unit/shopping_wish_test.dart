import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/logic/shopping_wish.dart';
import 'package:gema/features/plan/models/meal_plan.dart';

PlanDoc _plan() {
  final json =
      jsonDecode(File('test/fixtures/meal_plan_sample.json').readAsStringSync())
          as Map<String, dynamic>;
  (json['foods'] as Map)['fruta'] = {
    'name': 'Fruta',
    'food_group': 'fruta',
    'prep': 'cru',
    'per_100g': {'kcal': 50, 'protein_g': 1, 'carb_g': 12, 'fat_g': 0},
    'source': 'exemplo',
    'purchase': {
      'aisle': 'hortifruti',
      'unit': 'porção',
      'grams_per_unit': 130,
      'raw_factor': 1,
    },
  };
  final cafe = ((json['slots'] as List).first['variants'] as List).first;
  (cafe['groups'] as List).add({
    'id': 'ceia',
    'label': 'Fruta',
    'min': 1,
    'max': 1,
    'default': ['f2'],
    'options': [
      for (final n in [2, 3])
        {
          'id': 'f$n',
          'label': 'Fruta',
          'measure': '$n porções',
          'items': [
            {'food': 'fruta', 'grams': 130 * n},
          ],
        },
    ],
  });
  final result = parsePlanJson(jsonEncode(json));
  return result.doc!;
}

void main() {
  final plan = _plan();
  final config = suggestShoppingConfig(
    plan: plan,
    now: DateTime(2026, 12, 28),
  ).config;
  ShoppingGroupConfig group(ShoppingConfig c, String id) =>
      c.slots['cafe']!.groupsByVariant['padrao']![id]!;

  Map<String, dynamic> days(String key, Map<String, int> options) => {
    'groups': [
      {
        'key': key,
        'options': [
          for (final e in options.entries) {'id': e.key, 'days': e.value},
        ],
      },
    ],
    'products': <Object>[],
  };

  test('variety does not alternate two amounts of the same food', () {
    expect(group(config, 'ceia').optionIds, ['f2']);
    expect(group(config, 'proteina').optionIds, ['ovos', 'frango']);
    expect(shoppingVariety(config, plan).level, 2);
  });

  test('input lists open groups and generic foods, wish is capped', () {
    final input =
        jsonDecode(
              buildShoppingWishInput(
                plan: plan,
                config: config,
                wish: 'sem ovo ${'x' * 500}',
              ),
            )
            as Map;
    expect((input['pedido'] as String).length, maxShoppingWishLength);
    expect(
      [for (final g in input['groups'] as List) g['key']],
      ['cafe/padrao/proteina', 'cafe/padrao/ceia'],
    );
    expect(
      [for (final p in input['products'] as List) p['food']],
      ['salada', 'fruta'],
    );
  });

  test('applies days per option and products', () {
    final answer = days('cafe/padrao/proteina', {'ovos': 2, 'frango': 5});
    answer['products'] = [
      {
        'food': 'fruta',
        'ids': ['mamao', 'banana', 'pitaia'],
      },
    ];
    final r = applyShoppingWish(plan: plan, config: config, answer: answer);
    expect(r.changes, 2);
    expect(group(r.config, 'proteina').optionDays, {'ovos': 2, 'frango': 5});
    expect(r.config.marketChoices['fruta'], ['banana', 'mamao']);
    expect(validateShoppingConfig(config: r.config, plan: plan), isNull);
  });

  test('wrong totals are rescaled to the group days', () {
    for (final wanted in [
      {'ovos': 1, 'frango': 2},
      {'ovos': 7, 'frango': 7},
      {'ovos': 100, 'frango': 1},
    ]) {
      final r = applyShoppingWish(
        plan: plan,
        config: config,
        answer: days('cafe/padrao/proteina', wanted),
      );
      final cfg = group(r.config, 'proteina');
      final split = groupOptionDays(
        group: plan.slots.first.variants.first.groupById('proteina')!,
        config: cfg,
        groupDays: 7,
      );
      expect(split.reduce((a, b) => a + b), 7, reason: '$wanted');
      expect(split.every((d) => d >= 1), isTrue, reason: '$wanted');
    }
  });

  test('unknown ids, empty mandatory groups and garbage change nothing', () {
    for (final answer in <Map<String, dynamic>>[
      {},
      {'groups': 'x', 'products': 3},
      {
        'groups': [
          null,
          {'key': 7},
        ],
        'products': [
          {'food': 7, 'ids': <Object>[]},
          {
            'food': 'fruta',
            'ids': ['pitaia', 4],
          },
        ],
      },
      days('cafe/padrao/proteina', {'peixe': 7}),
      days('cafe/padrao/proteina', {}),
      days('jantar/lanche/carbo', {'pao': 7}),
    ]) {
      final r = applyShoppingWish(plan: plan, config: config, answer: answer);
      expect(r.changes, 0, reason: '$answer');
      expect(r.config.toJsonString(), config.toJsonString());
    }
  });

  test('repeating the current choice is not a change', () {
    final r = applyShoppingWish(
      plan: plan,
      config: config,
      answer: days('cafe/padrao/proteina', {'ovos': 4, 'frango': 3}),
    );
    expect(r.changes, 0);
  });
}
