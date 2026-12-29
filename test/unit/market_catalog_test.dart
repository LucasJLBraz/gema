import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:gema/features/plan/logic/market_catalog.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/models/shopping_list.dart';

PlanFood _food(
  String id,
  String name, {
  String group = 'outro',
  String aisle = 'mercearia',
  String? unit,
  double? gramsPerUnit,
  double rawFactor = 1,
  bool adLibitum = false,
}) {
  return PlanFood(
    id: id,
    name: name,
    foodGroup: group,
    prep: 'cru',
    per100g: const PlanMacrosPer100g(kcal: 50, proteinG: 1, carbG: 5, fatG: 1),
    source: 'test',
    purchase: PlanPurchase(
      aisle: aisle,
      unit: unit,
      gramsPerUnit: gramsPerUnit,
      rawFactor: rawFactor,
      adLibitum: adLibitum,
    ),
  );
}

PlanOption _opt(String id, String label, Map<String, double> items) {
  return PlanOption(
    id: id,
    label: label,
    measure: '',
    items: [
      for (final e in items.entries)
        PlanOptionItem(foodId: e.key, grams: e.value),
    ],
  );
}

PlanGroup _group(String id, List<PlanOption> options, {int min = 1}) {
  return PlanGroup(
    id: id,
    label: id,
    min: min,
    max: 1,
    defaultOptionIds: [options.first.id],
    options: options,
  );
}

PlanDoc _plan(
  List<PlanFood> foods,
  List<PlanGroup> groups, {
  List<String> notes = const [],
  List<PlanGuideline> guidelines = const [],
}) {
  return PlanDoc(
    format: 'gema.meal_plan',
    schemaVersion: 1,
    planId: 'sintetico',
    revision: 1,
    name: 'Plano sintético',
    foods: {for (final f in foods) f.id: f},
    slots: [
      PlanSlot(
        id: 'almoco',
        label: 'Almoço',
        time: '12:00',
        timeMinutes: 720,
        emoji: '🍽️',
        notes: notes,
        variants: [PlanVariant(id: 'v1', label: 'Padrão', groups: groups)],
      ),
    ],
    guidelines: guidelines,
  );
}

final _now = DateTime(2026, 12, 28, 10);

ShoppingConfig _config(PlanDoc plan, {int days = 7}) =>
    buildDefaultShoppingConfig(plan: plan, now: _now, days: days);

Map<String, ShoppingItem> _byId(List<ShoppingItem> items) => {
  for (final i in items) i.foodId!: i,
};

PlanFood _fruta() => _food(
  'fruta',
  'Fruta',
  group: 'fruta',
  aisle: 'hortifruti',
  unit: 'porção',
  gramsPerUnit: 130,
);

void main() {
  group('detectMarketFamily', () {
    MarketFamily? detect(String name, String group) =>
        detectMarketFamily(_food('x', name, group: group));

    test('matches generic foods by group and name', () {
      expect(detect('Fruta', 'fruta'), MarketFamily.fruta);
      expect(detect('Frutas variadas', 'fruta'), MarketFamily.fruta);
      expect(
        detect('Legumes cozidos (3 a 4 tipos)', 'vegetal'),
        MarketFamily.legumes,
      );
      expect(detect('Verduras', 'vegetal'), MarketFamily.legumes);
      expect(detect('Salada crua', 'vegetal'), MarketFamily.salada);
      expect(detect('Folhas', 'vegetal'), MarketFamily.salada);
      expect(detect('Alface e tomate', 'vegetal'), MarketFamily.salada);
      expect(detect('Suco de frutas', 'fruta'), MarketFamily.suco);
      expect(detect('Suco natural', 'outro'), MarketFamily.suco);
      expect(detect('Carne bovina magra', 'proteina_animal'), MarketFamily.boi);
      expect(detect('Peixe grelhado', 'proteina_animal'), MarketFamily.peixe);
    });

    test('concrete foods are not generic', () {
      expect(detect('Banana', 'fruta'), isNull);
      expect(detect('Tomate', 'vegetal'), isNull);
      expect(detect('Frango', 'proteina_animal'), isNull);
      expect(detect('Fruta', 'outro'), isNull);
      expect(detect('Frutaria', 'fruta'), isNull);
    });
  });

  group('generic fruit', () {
    test('4 portions a day for 7 days become whole fruits, never "porção"', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 520}),
          ]),
        ],
      );
      final items = buildShoppingItems(plan: plan, config: _config(plan));

      expect(items.any((i) => i.unit == 'porção'), isFalse);
      expect(items.any((i) => i.foodId == 'fruta'), isFalse);
      final byId = _byId(items);
      expect(byId.keys, [
        'market:banana',
        'market:laranja',
        'market:maca',
        'market:mamao',
      ]);
      expect(byId['market:banana']!.quantity, 7);
      expect(byId['market:banana']!.unit, 'unidade');
      expect(byId['market:maca']!.name, 'Maçã');
      // 7 portions x 0,5 papaya per portion = 3,5 -> 4
      expect(byId['market:mamao']!.quantity, 4);
      expect(byId['market:banana']!.aisle, 'hortifruti');
      expect(formatShoppingItemQuantity(byId['market:banana']!), '7 unidades');
      expect(
        formatShoppingItemDetail(byId['market:banana']!),
        'cerca de 910 g',
      );
    });

    test('describeMarketNeed names portions and portions per day', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 520}),
          ]),
        ],
      );
      expect(
        describeMarketNeed(plan: plan, config: _config(plan), foodId: 'fruta'),
        '28 porções em 7 dias, 4 por dia',
      );
    });

    test('portion without plan unit falls back to 130 g and splits whole '
        'portions among the choices', () {
      final food = _food('fruta', 'Fruta', group: 'fruta', aisle: 'hortifruti');
      final plan = _plan(
        [food],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 130}),
          ]),
        ],
      );
      // 7 portions across banana/maca/laranja/mamao = 2+2+2+1
      final byId = _byId(buildShoppingItems(plan: plan, config: _config(plan)));
      expect(byId['market:banana']!.quantity, 2);
      expect(byId['market:laranja']!.quantity, 2);
      // 1 portion x 0,5
      expect(byId['market:mamao']!.quantity, 1);
    });

    test('weight-bought fruit uses grams per portion', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 130}),
          ]),
        ],
      );
      final config = _config(plan).withMarketChoice('fruta', ['uva']);
      final uva = _byId(
        buildShoppingItems(plan: plan, config: config),
      )['market:uva']!;
      // 7 portions x 130 g = 910 g -> 950 g
      expect(uva.grams, 950);
      expect(uva.unit, isNull);
    });
  });

  group('merging products across foods', () {
    test('tomato from two salads is one item, rounded after summing', () {
      final plan = _plan(
        [
          _food('s1', 'Alface e tomate', group: 'vegetal', aisle: 'hortifruti'),
          _food(
            's2',
            'Folhas, tomate, pepino e cebola',
            group: 'vegetal',
            aisle: 'hortifruti',
          ),
        ],
        [
          _group('a', [
            _opt('o', 'Salada 1', {'s1': 96}),
          ]),
          _group('b', [
            _opt('o', 'Salada 2', {'s2': 192}),
          ]),
        ],
      );
      final items = buildShoppingItems(
        plan: plan,
        config: _config(plan, days: 1),
      );
      final tomates = items.where((i) => i.foodId == 'market:tomate');
      expect(tomates, hasLength(1));
      // 48 g / 120 g = 0,4 per salad; 0,8 summed -> 1 (not 1 + 1)
      expect(tomates.single.quantity, 1);
      expect(
        _byId(items).keys,
        containsAll([
          'market:alface',
          'market:tomate',
          'market:pepino',
          'market:cebola',
        ]),
      );
    });

    test('orange from fruit and juice shares one item', () {
      final plan = _plan(
        [
          _fruta(),
          _food('suco', 'Suco de fruta', group: 'fruta', aisle: 'hortifruti'),
        ],
        [
          _group('a', [
            _opt('o', 'Fruta', {'fruta': 130}),
          ]),
          _group('b', [
            _opt('o', 'Suco', {'suco': 200}),
          ]),
        ],
      );
      final config = _config(plan, days: 1)
          .withMarketChoice('fruta', ['laranja'])
          .withMarketChoice('suco', ['laranja']);
      final items = buildShoppingItems(plan: plan, config: config);
      // 1 orange + 200 ml x 2,5 g/ml = 500 g / 180 g = 2,78 -> 1 + 2,78 -> 4
      expect(items, hasLength(1));
      expect(items.single.foodId, 'market:laranja');
      expect(items.single.quantity, 4);
    });

    test('beef and fish keep the plan food aisle and buy by 50 g', () {
      final plan = _plan(
        [
          _food(
            'boi',
            'Carne bovina magra',
            group: 'proteina_animal',
            aisle: 'acougue',
            rawFactor: 1.5,
          ),
          _food(
            'peixe',
            'Peixe branco',
            group: 'proteina_animal',
            aisle: 'acougue',
          ),
        ],
        [
          _group('a', [
            _opt('o', 'Carne', {'boi': 100}),
          ]),
          _group('b', [
            _opt('o', 'Peixe', {'peixe': 100}),
          ]),
        ],
      );
      final byId = _byId(buildShoppingItems(plan: plan, config: _config(plan)));
      expect(byId.keys, ['market:patinho', 'market:tilapia']);
      expect(byId['market:patinho']!.aisle, 'acougue');
      // 700 g x 1,5 = 1050 g
      expect(byId['market:patinho']!.grams, 1050);
      expect(byId['market:tilapia']!.grams, 700);
    });
  });

  group('default choices', () {
    PlanFood legumes() => _food(
      'leg',
      'Legumes cozidos (3 a 4 tipos)',
      group: 'vegetal',
      aisle: 'hortifruti',
    );

    test('without citations: first catalog products up to the default', () {
      final plan = _plan(
        [legumes()],
        [
          _group('g', [
            _opt('o', 'Legumes', {'leg': 100}),
          ]),
        ],
      );
      expect(defaultMarketChoices(plan, legumes(), MarketFamily.legumes), [
        'cenoura',
        'brocolis',
        'abobrinha',
        'beterraba',
      ]);
    });

    test('products cited in slot notes or guidelines come first', () {
      final plan = _plan(
        [legumes()],
        [
          _group('g', [
            _opt('o', 'Legumes', {'leg': 100}),
          ]),
        ],
        notes: ['Prefira chuchu no almoço.'],
        guidelines: const [
          PlanGuideline(title: 'Dicas', items: ['Varie com quiabo e abóbora.']),
        ],
      );
      final choices = resolveMarketChoices(
        plan: plan,
        config: _config(plan),
        food: legumes(),
      );
      // cited: chuchu, abobora, quiabo (catalog order), 1 filler: cenoura
      expect(choices, ['cenoura', 'chuchu', 'abobora', 'quiabo']);
      expect(choices, isNot(contains('abobrinha')));
    });

    test('salads use the products named in the food', () {
      final plan = _plan(
        [
          _food(
            's',
            'Folhas, tomate, pepino e cebola',
            group: 'vegetal',
            aisle: 'hortifruti',
          ),
          _food('t', 'Salada crua', group: 'vegetal', aisle: 'hortifruti'),
        ],
        [
          _group('g', [
            _opt('o', 'Salada', {'s': 100}),
          ]),
        ],
      );
      expect(
        defaultMarketChoices(plan, plan.foods['s']!, MarketFamily.salada),
        ['alface', 'tomate', 'pepino', 'cebola'],
      );
      expect(
        defaultMarketChoices(plan, plan.foods['t']!, MarketFamily.salada),
        ['alface', 'tomate', 'pepino'],
      );
    });

    test('saved choices win, unknown ids are ignored, empty falls back', () {
      final plan = _plan(
        [legumes()],
        [
          _group('g', [
            _opt('o', 'Legumes', {'leg': 100}),
          ]),
        ],
      );
      final base = _config(plan);
      final saved = base.withMarketChoice('leg', ['quiabo', 'tomate', 'xyz']);
      // 'tomate' is not a legumes product
      expect(resolveMarketChoices(plan: plan, config: saved, food: legumes()), [
        'quiabo',
      ]);
      final empty = base.withMarketChoice('leg', const []);
      expect(resolveMarketChoices(plan: plan, config: empty, food: legumes()), [
        'cenoura',
        'brocolis',
        'abobrinha',
        'beterraba',
      ]);
    });
  });

  group('packaging', () {
    ShoppingItem pack(String name, double grams, {String? unit, double? gpu}) {
      final plan = _plan(
        [_food('f', name, unit: unit, gramsPerUnit: gpu)],
        [
          _group('g', [
            _opt('o', name, {'f': grams}),
          ]),
        ],
      );
      return buildShoppingItems(
        plan: plan,
        config: _config(plan, days: 1),
      ).single;
    }

    test('beans, rice and tapioca come in packs', () {
      final feijao = pack('Feijão cozido', 1200);
      expect(formatShoppingItemQuantity(feijao), '2 pacotes de 1 kg');
      expect(formatShoppingItemDetail(feijao), 'o plano usa 1,2 kg');
      expect(
        formatShoppingItemQuantity(pack('Arroz branco', 300)),
        '1 pacote de 1 kg',
      );
      expect(
        formatShoppingItemQuantity(pack('Tapioca', 600)),
        '2 pacotes de 500 g',
      );
    });

    test(
      'cuscuz is renamed, tuna in cans, coffee and milk by start of name',
      () {
        final cuscuz = pack('Cuscuz', 100);
        expect(cuscuz.name, 'Flocão de milho (cuscuz)');
        expect(cuscuz.unit, 'pacote de 500 g');
        expect(
          formatShoppingItemQuantity(pack('Atum em lata', 250)),
          '3 latas',
        );
        expect(pack('Café com leite', 100).unit, 'pacote de 250 g');
        expect(pack('Leite desnatado', 300).unit, 'caixa de 1 litro');
        expect(pack('Iogurte natural', 300).unit, 'pote de 170 g');
        expect(pack('Requeijão light', 30).unit, 'copo de 200 g');
        expect(pack('Torrada integral', 30).unit, 'pacote de 140 g');
      },
    );

    test('the leading word wins over an ingredient cited later', () {
      expect(pack('Leite de aveia', 300).unit, 'caixa de 1 litro');
      expect(pack('Iogurte com aveia', 300).unit, 'pote de 170 g');
    });

    test('foods with their own purchase unit keep it', () {
      final iogurte = pack('Iogurte', 300, unit: 'pote', gpu: 100);
      expect(iogurte.unit, 'pote');
      expect(formatShoppingItemDetail(iogurte), isNull);
    });

    test('eggs are sold by the dozen and the detail counts eggs', () {
      final eggs = pack('Ovo cozido', 1400, unit: 'unidade', gpu: 50);
      expect(eggs.foodId, 'f');
      expect(formatShoppingItemQuantity(eggs), '3 dúzias');
      expect(formatShoppingItemDetail(eggs), 'o plano usa 28 ovos');
      expect(
        formatShoppingItemQuantity(pack('Ovo', 100, unit: 'unidade', gpu: 50)),
        '1 dúzia',
      );
    });

    test('formatShoppingItemDetail is null for manual and weight items', () {
      expect(
        formatShoppingItemDetail(
          ShoppingItem()
            ..name = 'Detergente'
            ..quantity = 2
            ..unit = 'caixas',
        ),
        isNull,
      );
      expect(
        formatShoppingItemDetail(
          ShoppingItem()
            ..foodId = 'market:patinho'
            ..grams = 1100,
        ),
        isNull,
      );
    });
  });

  group('days per option', () {
    PlanDoc twoOptions() => _plan(
      [_food('a', 'Alimento A'), _food('b', 'Alimento B')],
      [
        _group('g', [
          _opt('o1', 'A', {'a': 100}),
          _opt('o2', 'B', {'b': 100}),
        ]),
      ],
    );

    ShoppingConfig twoChosen(PlanDoc plan, {Map<String, int>? optionDays}) {
      final base = _config(plan);
      final slot = base.slots['almoco']!;
      return base.copyWith(
        slots: {
          'almoco': slot.copyWith(
            groupsByVariant: {
              'v1': {
                'g': ShoppingGroupConfig(
                  optionIds: const ['o1', 'o2'],
                  optionDays: optionDays,
                ),
              },
            },
          ),
        },
      );
    }

    test('even split by default, optionDays when set', () {
      final plan = twoOptions();
      final even = _byId(
        buildShoppingItems(plan: plan, config: twoChosen(plan)),
      );
      expect([even['a']!.grams, even['b']!.grams], [400, 300]);

      final custom = _byId(
        buildShoppingItems(
          plan: plan,
          config: twoChosen(plan, optionDays: {'o1': 2, 'o2': 5}),
        ),
      );
      expect([custom['a']!.grams, custom['b']!.grams], [200, 500]);
    });

    test('optionDays survive a JSON round trip', () {
      final plan = twoOptions();
      final config = twoChosen(plan, optionDays: {'o1': 5, 'o2': 2});
      final reused = parseShoppingConfigJson(
        plan: plan,
        configJson: config.toJsonString(),
        startsOn: DateTime(2026, 12, 29),
      )!;
      expect(reused.slots['almoco']!.groupsByVariant['v1']!['g']!.optionDays, {
        'o1': 5,
        'o2': 2,
      });
    });

    test(
      'inconsistent optionDays are dropped, the rest of the config stays',
      () {
        final plan = twoOptions();
        final json =
            jsonDecode(
                  twoChosen(
                    plan,
                    optionDays: {'o1': 5, 'o2': 2},
                  ).toJsonString(),
                )
                as Map<String, dynamic>;
        final group =
            ((json['slots'] as Map)['almoco']
                    as Map)['groupsByVariant']['v1']['g']
                as Map<String, dynamic>;
        group['optionDays'] = {'o1': 6, 'o2': 2}; // sums to 8, not 7
        final reused = parseShoppingConfigJson(
          plan: plan,
          configJson: jsonEncode(json),
          startsOn: DateTime(2026, 12, 29),
        )!;
        final g = reused.slots['almoco']!.groupsByVariant['v1']!['g']!;
        expect(g.optionDays, isNull);
        expect(g.optionIds, ['o1', 'o2']);
      },
    );

    test('changing total days drops optionDays that no longer add up', () {
      final plan = twoOptions();
      final config = twoChosen(plan, optionDays: {'o1': 5, 'o2': 2});
      final longer = updateShoppingConfigDays(
        config: config,
        plan: plan,
        newDays: 8,
      );
      expect(
        longer.slots['almoco']!.groupsByVariant['v1']!['g']!.optionDays,
        isNull,
      );
    });

    test('adjustGroupOptionDays takes from the longest, gives to the next', () {
      final plan = twoOptions();
      final group = plan.slots.first.variants.first.groups.first;
      final start = twoChosen(
        plan,
      ).slots['almoco']!.groupsByVariant['v1']!['g']!;

      final more = adjustGroupOptionDays(
        group: group,
        config: start,
        groupDays: 7,
        optionId: 'o2',
        delta: 1,
      );
      expect(more.optionDays, {'o1': 3, 'o2': 4});

      final less = adjustGroupOptionDays(
        group: group,
        config: more,
        groupDays: 7,
        optionId: 'o2',
        delta: -1,
      );
      expect(less.optionDays, {'o1': 4, 'o2': 3});

      // o1 cannot go below 1 day
      var low = start.copyWith(optionDays: {'o1': 1, 'o2': 6});
      expect(
        adjustGroupOptionDays(
          group: group,
          config: low,
          groupDays: 7,
          optionId: 'o1',
          delta: -1,
        ).optionDays,
        {'o1': 1, 'o2': 6},
      );
      // o2 cannot take from o1 when o1 has 1 day
      low = start.copyWith(optionDays: {'o1': 1, 'o2': 6});
      expect(
        adjustGroupOptionDays(
          group: group,
          config: low,
          groupDays: 7,
          optionId: 'o2',
          delta: 1,
        ).optionDays,
        {'o1': 1, 'o2': 6},
      );
    });
  });

  group('variety', () {
    PlanDoc threeOptions() => _plan(
      [_food('a', 'A'), _food('b', 'B'), _food('c', 'C')],
      [
        _group('g', [
          _opt('o1', 'A', {'a': 100}),
          _opt('o2', 'B', {'b': 100}),
          _opt('o3', 'C', {'c': 100}),
        ]),
        _group('fixo', [
          _opt('f', 'Fixo', {'a': 10}),
        ]),
      ],
    );

    List<String> chosen(ShoppingConfig c, String group) =>
        c.slots['almoco']!.groupsByVariant['v1']![group]!.optionIds;

    test('keeps the current first option and completes in plan order', () {
      final plan = threeOptions();
      final base = _config(plan);
      expect(chosen(base, 'g'), ['o1']);
      expect(chosen(applyVariety(base, plan, 2), 'g'), ['o1', 'o2']);
      expect(chosen(applyVariety(base, plan, 3), 'g'), ['o1', 'o2', 'o3']);

      final startsAtO2 = base.copyWith(
        slots: {
          'almoco': base.slots['almoco']!.copyWith(
            groupsByVariant: {
              'v1': {
                'g': const ShoppingGroupConfig(optionIds: ['o2']),
                'fixo': const ShoppingGroupConfig(optionIds: ['f']),
              },
            },
          ),
        },
      );
      expect(chosen(applyVariety(startsAtO2, plan, 2), 'g'), ['o1', 'o2']);
      expect(chosen(applyVariety(startsAtO2, plan, 1), 'g'), ['o2']);
      expect(chosen(applyVariety(startsAtO2, plan, 2), 'fixo'), ['f']);
    });

    test('is limited by the group days', () {
      final plan = threeOptions();
      final oneDay = _config(plan, days: 1);
      expect(chosen(applyVariety(oneDay, plan, 3), 'g'), ['o1']);
    });

    test('shoppingVariety reads the level back, null when mixed', () {
      final plan = threeOptions();
      final base = _config(plan);
      expect(shoppingVariety(base, plan), (available: true, level: 1));
      expect(shoppingVariety(applyVariety(base, plan, 2), plan), (
        available: true,
        level: 2,
      ));
      expect(shoppingVariety(applyVariety(base, plan, 3), plan), (
        available: true,
        level: 3,
      ));
      final mixed = applyVariety(base, plan, 2).copyWith(
        slots: {
          'almoco': base.slots['almoco']!.copyWith(
            groupsByVariant: {
              'v1': {
                'g': const ShoppingGroupConfig(optionIds: ['o1', 'o3']),
                'fixo': const ShoppingGroupConfig(optionIds: ['f']),
              },
            },
          ),
        },
      );
      expect(shoppingVariety(mixed, plan).level, 2);
      final threeMixed = base.copyWith(
        slots: {
          'almoco': base.slots['almoco']!.copyWith(
            groupsByVariant: {
              'v1': {
                'g': const ShoppingGroupConfig(optionIds: ['o1', 'o2']),
                'fixo': const ShoppingGroupConfig(optionIds: ['f']),
              },
            },
          ),
        },
      );
      expect(shoppingVariety(threeMixed, plan).level, 2);
    });

    test('suggestShoppingConfig applies 2 options when starting fresh', () {
      final plan = threeOptions();
      final fresh = suggestShoppingConfig(plan: plan, now: _now);
      expect(fresh.reusedPrevious, isFalse);
      expect(chosen(fresh.config, 'g'), ['o1', 'o2']);
    });

    test('without choice groups the plan has no variety to set', () {
      final plan = _plan(
        [_food('a', 'A')],
        [
          _group('fixo', [
            _opt('f', 'Fixo', {'a': 10}),
          ]),
        ],
      );
      expect(shoppingVariety(_config(plan), plan).available, isFalse);
    });
  });

  group('old saved configurations', () {
    test('configJson without optionDays or marketChoices is still reused', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o1', 'Fruta A', {'fruta': 130}),
            _opt('o2', 'Fruta B', {'fruta': 130}),
          ]),
        ],
      );
      final old = jsonEncode({
        'startsOn': '2026-12-20',
        'days': 7,
        'slots': {
          'almoco': {
            'variantDays': {'v1': 7},
            'groupsByVariant': {
              'v1': {
                'g': {
                  'optionIds': ['o1'],
                },
              },
            },
          },
        },
      });
      final list = ShoppingList()
        ..createdAt = _now
        ..startsOn = DateTime(2026, 12, 20)
        ..days = 7
        ..planRef = plan.ref
        ..configJson = old;

      final suggestion = suggestShoppingConfig(
        plan: plan,
        now: _now,
        previousList: list,
      );
      expect(suggestion.reusedPrevious, isTrue);
      expect(suggestion.config.marketChoices, isEmpty);
      expect(suggestion.config.startsOn, DateTime(2026, 12, 29));
      final group =
          suggestion.config.slots['almoco']!.groupsByVariant['v1']!['g']!;
      expect(group.optionIds, ['o1']);
      expect(group.optionDays, isNull);
      expect(
        buildShoppingItems(plan: plan, config: suggestion.config),
        isNotEmpty,
      );
    });

    test('marketChoices round trip and drop unknown ids and foods', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 130}),
          ]),
        ],
      );
      final json =
          jsonDecode(_config(plan).toJsonString()) as Map<String, dynamic>;
      json['marketChoices'] = {
        'fruta': ['kiwi', 'banana', 'inexistente', 'tomate'],
        'sumiu': ['banana'],
        'vazio': <String>[],
      };
      final parsed = parseShoppingConfigJson(
        plan: plan,
        configJson: jsonEncode(json),
        startsOn: DateTime(2026, 12, 29),
      )!;
      // catalog order, only fruit products
      expect(parsed.marketChoices, {
        'fruta': ['banana', 'kiwi'],
      });
      expect(jsonDecode(parsed.toJsonString())['marketChoices'], {
        'fruta': ['banana', 'kiwi'],
      });
    });

    test('shoppingConfigForList needs the same plan', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 130}),
          ]),
        ],
      );
      final list = ShoppingList()
        ..createdAt = _now
        ..startsOn = DateTime(2026, 12, 29)
        ..days = 7
        ..planRef = plan.ref
        ..configJson = _config(plan).toJsonString();
      expect(shoppingConfigForList(plan: plan, list: list), isNotNull);
      list.planRef = 'outro@1';
      expect(shoppingConfigForList(plan: plan, list: list), isNull);
    });
  });

  group('replaceMarketChoices', () {
    test('keeps manual and checked items, honours removals, adds new ones', () {
      final plan = _plan(
        [_fruta(), _food('pao', 'Pão', unit: 'unidade', gramsPerUnit: 50)],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 130, 'pao': 50}),
          ]),
        ],
      );
      final oldConfig = _config(plan);
      // defaults: banana, maca, laranja, mamao
      var items = buildShoppingItems(plan: plan, config: oldConfig);
      int indexOf(String id) => items.indexWhere((i) => i.foodId == id);

      items[indexOf('market:banana')].checked = true;
      items[indexOf('pao')].checked = true;
      // the user removed mamão and added a manual item
      items = [
        for (final i in items)
          if (i.foodId != 'market:mamao') i,
        ShoppingItem()
          ..foodId = null
          ..name = 'Azeite'
          ..aisle = 'mercearia'
          ..checked = true,
      ];

      final newConfig = oldConfig.withMarketChoice('fruta', [
        'banana',
        'mamao',
        'uva',
      ]);
      final result = replaceMarketChoices(
        plan: plan,
        oldConfig: oldConfig,
        newConfig: newConfig,
        items: items,
      );
      final byId = {for (final i in result) i.foodId ?? 'manual': i};

      expect(byId.keys.toSet(), {
        'market:banana', // kept, still chosen
        'market:uva', // new
        'pao', // not touched
        'manual',
      });
      expect(byId.containsKey('market:maca'), isFalse); // dropped
      expect(byId.containsKey('market:laranja'), isFalse); // dropped
      // mamão was in the old calculation and the user removed it: stays out
      expect(byId.containsKey('market:mamao'), isFalse);
      expect(byId['market:banana']!.checked, isTrue);
      expect(byId['pao']!.checked, isTrue);
      expect(byId['market:uva']!.checked, isFalse);
      expect(byId['manual']!.checked, isTrue);
      expect(byId['manual']!.name, 'Azeite');
      // plan items first (aisle order), manual last
      expect(result.last.foodId, isNull);
    });
  });

  group('replaceMarketChoices on a list saved before the catalog', () {
    test('its generic item is replaced by the chosen products', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 130}),
          ]),
        ],
      );
      final config = _config(plan);
      final legacy = ShoppingItem()
        ..foodId = 'fruta'
        ..name = 'Fruta'
        ..aisle = 'hortifruti'
        ..quantity = 7
        ..unit = 'porção'
        ..grams = 910;
      final result = replaceMarketChoices(
        plan: plan,
        oldConfig: config,
        newConfig: config.withMarketChoice('fruta', ['banana', 'maca']),
        items: [legacy],
      );
      expect(result.map((i) => i.foodId), ['market:banana', 'market:maca']);
    });
  });

  group('units and labels', () {
    test('compound and unusual units pluralize on the first word', () {
      String label(String unit, double qty) => formatShoppingItemQuantity(
        ShoppingItem()
          ..unit = unit
          ..quantity = qty,
      );
      expect(label('pacote de 1 kg', 2), '2 pacotes de 1 kg');
      expect(label('pacote de 1 kg', 1), '1 pacote de 1 kg');
      expect(label('dúzia', 3), '3 dúzias');
      expect(label('pé', 2), '2 pés');
      expect(label('maço', 2), '2 maços');
      expect(label('bandeja', 2), '2 bandejas');
    });

    test('share text carries the detail in parentheses', () {
      final list = ShoppingList()
        ..createdAt = _now
        ..startsOn = DateTime(2026, 12, 29)
        ..days = 7
        ..planRef = 'x@1'
        ..configJson = '{}'
        ..items = [
          ShoppingItem()
            ..foodId = 'market:banana'
            ..name = 'Banana'
            ..aisle = 'hortifruti'
            ..quantity = 7
            ..unit = 'unidade'
            ..grams = 910,
          ShoppingItem()
            ..foodId = 'feijao'
            ..name = 'Feijão'
            ..aisle = 'mercearia'
            ..quantity = 1
            ..unit = 'pacote de 1 kg'
            ..grams = 300,
        ];
      final text = formatShoppingListForShare(list);
      expect(text, contains('- [ ] Banana — 7 unidades (cerca de 910 g)'));
      expect(
        text,
        contains('- [ ] Feijão — 1 pacote de 1 kg (o plano usa 300 g)'),
      );
    });

    test('juice need is shown in ml or litres', () {
      final plan = _plan(
        [_food('suco', 'Suco natural', group: 'fruta', aisle: 'hortifruti')],
        [
          _group('g', [
            _opt('o', 'Suco', {'suco': 200}),
          ]),
        ],
      );
      expect(
        describeMarketNeed(plan: plan, config: _config(plan), foodId: 'suco'),
        '1,4 l em 7 dias',
      );
    });

    test('previewMarketQuantities shows quantities for a candidate choice', () {
      final plan = _plan(
        [_fruta()],
        [
          _group('g', [
            _opt('o', 'Fruta', {'fruta': 520}),
          ]),
        ],
      );
      final preview = previewMarketQuantities(
        plan: plan,
        config: _config(plan),
        foodId: 'fruta',
        productIds: ['banana', 'kiwi'],
      );
      // 28 portions / 2 = 14 each
      expect(preview['banana'], '14 unidades');
      expect(preview['kiwi'], '28 unidades');
      expect(preview.containsKey('maca'), isFalse);
    });
  });
}
