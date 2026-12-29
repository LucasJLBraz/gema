import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/models/shopping_list.dart';

PlanDoc _loadSampleDoc() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return parsePlanJson(raw).doc!;
}

PlanDoc _docWithCustomFoodsAndSlots({
  required Map<String, PlanFood> foods,
  required List<PlanSlot> slots,
}) {
  return PlanDoc(
    format: 'gema.meal_plan',
    schemaVersion: 1,
    planId: 'custom',
    revision: 1,
    name: 'Plano custom',
    foods: foods,
    slots: slots,
    guidelines: const [],
  );
}

PlanFood _makeFood(
  String id,
  String name, {
  String aisle = 'mercearia',
  String? unit,
  double? gramsPerUnit,
  double rawFactor = 1.0,
  bool adLibitum = false,
}) {
  return PlanFood(
    id: id,
    name: name,
    foodGroup: 'outro',
    prep: 'cru',
    per100g: const PlanMacrosPer100g(
      kcal: 100,
      proteinG: 5,
      carbG: 10,
      fatG: 2,
    ),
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

void main() {
  final fixedNow = DateTime(2026, 12, 28, 10, 0);

  group('distributeDaysAcrossOptions', () {
    test('splits 7 days across 2 options as 4 + 3', () {
      expect(distributeDaysAcrossOptions(7, 2), [4, 3]);
    });

    test('splits 7 days across 3 options as 3 + 2 + 2', () {
      expect(distributeDaysAcrossOptions(7, 3), [3, 2, 2]);
    });

    test('handles single option and zero cases', () {
      expect(distributeDaysAcrossOptions(7, 1), [7]);
      expect(distributeDaysAcrossOptions(0, 2), isEmpty);
      expect(distributeDaysAcrossOptions(7, 0), isEmpty);
    });
  });

  group('buildShoppingItems with fixture (§7.3)', () {
    test('matches exact spec §7.3 table for 7 days default fixture', () {
      final doc = _loadSampleDoc();
      final config = buildDefaultShoppingConfig(plan: doc, now: fixedNow);

      expect(config.days, 7);
      expect(config.startsOn, DateTime(2026, 12, 29));

      final items = buildShoppingItems(plan: doc, config: config);
      final byFoodId = {for (final i in items) i.foodId!: i};

      // "Folhas" is a generic salad: it becomes a concrete product.
      expect(
        byFoodId.keys,
        containsAll(['pao', 'ovo', 'frango', 'market:alface']),
      );
      expect(byFoodId, hasLength(4));

      // Pão: 7 × 50 g ÷ 50 g = 7 unidades
      final pao = byFoodId['pao']!;
      expect(pao.aisle, 'padaria');
      expect(pao.quantity, 7);
      expect(pao.unit, 'unidade');
      expect(formatShoppingItemQuantity(pao), '7 unidades');

      // Ovo: 7 × 100 g ÷ 50 g = 14 ovos -> 2 dúzias
      final ovo = byFoodId['ovo']!;
      expect(ovo.aisle, 'laticinios');
      expect(ovo.quantity, 2);
      expect(ovo.unit, 'dúzia');
      expect(formatShoppingItemQuantity(ovo), '2 dúzias');
      expect(formatShoppingItemDetail(ovo), 'o plano usa 14 ovos');

      // Frango: 7 × 120 g × 1,5 = 1.260 g -> 1.300 g -> 1,3 kg
      final frango = byFoodId['frango']!;
      expect(frango.aisle, 'acougue');
      expect(frango.grams, 1300);
      expect(frango.quantity, isNull);
      expect(frango.unit, isNull);
      expect(formatShoppingItemQuantity(frango), '1,3 kg');

      // Folhas (ad libitum, 80 g estimados): 560 g de alface = 3 pés
      final salada = byFoodId['market:alface']!;
      expect(salada.aisle, 'hortifruti');
      expect(salada.adLibitum, isFalse);
      expect(salada.quantity, 3);
      expect(formatShoppingItemQuantity(salada), '3 pés');
    });

    test(
      'rotation of 2 options in Café proteína (4+3 in JSON order) sums Frango across Café and Jantar before rounding',
      () {
        final doc = _loadSampleDoc();
        final base = buildDefaultShoppingConfig(plan: doc, now: fixedNow);
        final cafeCfg = base.slots['cafe']!;
        final padraoGroups = Map<String, ShoppingGroupConfig>.of(
          cafeCfg.groupsByVariant['padrao']!,
        );
        // Pass in reverse order to prove JSON order ('ovos' first, 'frango' second) wins.
        padraoGroups['proteina'] = const ShoppingGroupConfig(
          optionIds: ['frango', 'ovos'],
        );

        final rotatedConfig = base.copyWith(
          slots: {
            ...base.slots,
            'cafe': cafeCfg.copyWith(groupsByVariant: {'padrao': padraoGroups}),
          },
        );

        final items = buildShoppingItems(plan: doc, config: rotatedConfig);
        final byFoodId = {for (final i in items) i.foodId!: i};

        // Ovos (index 0 in JSON): 4 days × 100 g = 400 g -> 8 ovos -> 1 dúzia
        expect(byFoodId['ovo']!.quantity, 1);
        expect(
          formatShoppingItemDetail(byFoodId['ovo']!),
          'o plano usa 8 ovos',
        );
        // Frango: Café (index 1 in JSON: 3 days × 30 g = 90 g) + Jantar (7 × 120 g = 840 g)
        // Total consumed = 930 g; purchase = 930 × 1.5 = 1395 g -> ceil to 50 g = 1400 g -> 1,4 kg
        expect(byFoodId['frango']!.grams, 1400);
        expect(formatShoppingItemQuantity(byFoodId['frango']!), '1,4 kg');
      },
    );

    test(
      'divided variants in Jantar (4 Prato + 3 Lanche) combine Pão across meals',
      () {
        final doc = _loadSampleDoc();
        var config = buildDefaultShoppingConfig(plan: doc, now: fixedNow);
        final jantar = doc.slotById('jantar')!;

        // Move 3 days from Prato to Lanche
        for (var i = 0; i < 3; i++) {
          config = adjustSlotVariantDays(
            config: config,
            slot: jantar,
            targetVariantId: 'lanche',
            delta: 1,
          );
        }

        expect(config.slots['jantar']!.daysForVariant('prato'), 4);
        expect(config.slots['jantar']!.daysForVariant('lanche'), 3);

        final items = buildShoppingItems(plan: doc, config: config);
        final byFoodId = {for (final i in items) i.foodId!: i};

        // Pão: Café (7 × 50 g) + Jantar Lanche (3 × 50 g) = 500 g -> 10 unidades
        expect(byFoodId['pao']!.quantity, 10);
        // Frango: 4 × 120 g × 1.5 = 720 g -> ceil 50 g = 750 g
        expect(byFoodId['frango']!.grams, 750);
        expect(formatShoppingItemQuantity(byFoodId['frango']!), '750 g');
        // Folhas: 4 days × 80 g = 320 g de alface -> 2 pés
        expect(byFoodId['market:alface']!.quantity, 2);
      },
    );
  });

  group('rounding, tolerance, rotation and optional groups', () {
    test('rounds only AFTER summing across meals (both weight and unit)', () {
      final doc = _docWithCustomFoodsAndSlots(
        foods: {
          'arroz': _makeFood('arroz', 'Quinoa', rawFactor: 1.0),
          'iogurte': _makeFood(
            'iogurte',
            'Iogurte',
            aisle: 'laticinios',
            unit: 'pote',
            gramsPerUnit: 100,
            rawFactor: 1.0,
          ),
        },
        slots: const [
          PlanSlot(
            id: 'almoco',
            label: 'Almoço',
            time: '12:00',
            timeMinutes: 720,
            emoji: '🍽️',
            notes: [],
            variants: [
              PlanVariant(
                id: 'v1',
                label: 'Padrão',
                groups: [
                  PlanGroup(
                    id: 'g1',
                    label: 'Base',
                    min: 1,
                    max: 1,
                    defaultOptionIds: ['o1'],
                    options: [
                      PlanOption(
                        id: 'o1',
                        label: 'Arroz + Iogurte',
                        measure: '20g + 25g',
                        items: [
                          PlanOptionItem(foodId: 'arroz', grams: 20),
                          PlanOptionItem(foodId: 'iogurte', grams: 25),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          PlanSlot(
            id: 'jantar',
            label: 'Jantar',
            time: '19:00',
            timeMinutes: 1140,
            emoji: '🌙',
            notes: [],
            variants: [
              PlanVariant(
                id: 'v1',
                label: 'Padrão',
                groups: [
                  PlanGroup(
                    id: 'g1',
                    label: 'Base',
                    min: 1,
                    max: 1,
                    defaultOptionIds: ['o1'],
                    options: [
                      PlanOption(
                        id: 'o1',
                        label: 'Arroz + Iogurte',
                        measure: '20g + 25g',
                        items: [
                          PlanOptionItem(foodId: 'arroz', grams: 20),
                          PlanOptionItem(foodId: 'iogurte', grams: 25),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final config = buildDefaultShoppingConfig(
        plan: doc,
        now: fixedNow,
        days: 1,
      );
      final items = buildShoppingItems(plan: doc, config: config);
      final byId = {for (final i in items) i.foodId!: i};

      // Arroz: 20g + 20g = 40g -> single ceil to 50g (NOT 50+50=100g)
      expect(byId['arroz']!.grams, 50);
      // Iogurte: 25g + 25g = 50g / 100g = 0.5 -> 1 pote (NOT 1+1=2 potes)
      expect(byId['iogurte']!.quantity, 1);
      expect(formatShoppingItemQuantity(byId['iogurte']!), '1 pote');
    });

    test('handles 1e-6 float tolerance for exact unit and 50 g boundaries', () {
      // 0.1 + 0.2 = 0.30000000000000004 in IEEE 754;
      // 7 * 100 * 0.3 / 30 -> 7.000000000000001
      final doc = _docWithCustomFoodsAndSlots(
        foods: {
          'unit_item': _makeFood(
            'unit_item',
            'Biscoito',
            unit: 'pacote',
            gramsPerUnit: 30,
            rawFactor: 0.3,
          ),
          'weight_item': _makeFood(
            'weight_item',
            'Carne',
            aisle: 'acougue',
            rawFactor: 1.0 / 3.0,
          ),
        },
        slots: const [
          PlanSlot(
            id: 's1',
            label: 'Refeição',
            time: '12:00',
            timeMinutes: 720,
            emoji: '🍽️',
            notes: [],
            variants: [
              PlanVariant(
                id: 'v1',
                label: 'Padrão',
                groups: [
                  PlanGroup(
                    id: 'g1',
                    label: 'Itens',
                    min: 1,
                    max: 1,
                    defaultOptionIds: ['o1'],
                    options: [
                      PlanOption(
                        id: 'o1',
                        label: 'Combo',
                        measure: 'porção',
                        items: [
                          PlanOptionItem(foodId: 'unit_item', grams: 100),
                          PlanOptionItem(foodId: 'weight_item', grams: 300),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      // 10 days -> weight_item: 10 * 300 * (1/3) = 1000.0000000000000 -> 1000 g -> "1 kg"
      // 7 days -> unit_item: 7 * 100 * 0.3 / 30 = 7.000000000000001 -> 7 pacotes (NOT 8)
      final config7 = buildDefaultShoppingConfig(
        plan: doc,
        now: fixedNow,
        days: 7,
      );
      final items7 = {
        for (final i in buildShoppingItems(plan: doc, config: config7))
          i.foodId!: i,
      };
      expect(items7['unit_item']!.quantity, 7);

      final config10 = buildDefaultShoppingConfig(
        plan: doc,
        now: fixedNow,
        days: 10,
      );
      final items10 = {
        for (final i in buildShoppingItems(plan: doc, config: config10))
          i.foodId!: i,
      };
      expect(items10['weight_item']!.grams, 1000);
      expect(formatShoppingItemQuantity(items10['weight_item']!), '1 kg');
    });

    test('splits 7 days across 3 options as 3 + 2 + 2', () {
      final doc = _docWithCustomFoodsAndSlots(
        foods: {
          'f1': _makeFood('f1', 'Banana', unit: 'unidade', gramsPerUnit: 100),
          'f2': _makeFood('f2', 'Maçã', unit: 'unidade', gramsPerUnit: 100),
          'f3': _makeFood('f3', 'Pera', unit: 'unidade', gramsPerUnit: 100),
        },
        slots: const [
          PlanSlot(
            id: 'lanche',
            label: 'Lanche',
            time: '15:00',
            timeMinutes: 900,
            emoji: '🍎',
            notes: [],
            variants: [
              PlanVariant(
                id: 'v1',
                label: 'Padrão',
                groups: [
                  PlanGroup(
                    id: 'fruta',
                    label: 'Fruta',
                    min: 1,
                    max: 1,
                    defaultOptionIds: ['o1'],
                    options: [
                      PlanOption(
                        id: 'o1',
                        label: 'Banana',
                        measure: '1 un',
                        items: [PlanOptionItem(foodId: 'f1', grams: 100)],
                      ),
                      PlanOption(
                        id: 'o2',
                        label: 'Maçã',
                        measure: '1 un',
                        items: [PlanOptionItem(foodId: 'f2', grams: 100)],
                      ),
                      PlanOption(
                        id: 'o3',
                        label: 'Pera',
                        measure: '1 un',
                        items: [PlanOptionItem(foodId: 'f3', grams: 100)],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final config = ShoppingConfig(
        startsOn: DateTime(2026, 12, 29),
        days: 7,
        slots: {
          'lanche': const ShoppingSlotConfig(
            variantDays: {'v1': 7},
            groupsByVariant: {
              'v1': {
                'fruta': ShoppingGroupConfig(optionIds: ['o1', 'o2', 'o3']),
              },
            },
          ),
        },
      );

      final byId = {
        for (final i in buildShoppingItems(plan: doc, config: config))
          i.foodId!: i,
      };
      expect(byId['f1']!.quantity, 3);
      expect(byId['f2']!.quantity, 2);
      expect(byId['f3']!.quantity, 2);
    });

    test(
      'optional group defaults to 0 without default and omits 0-day foods',
      () {
        final doc = _docWithCustomFoodsAndSlots(
          foods: {
            'base': _makeFood('base', 'Arroz', rawFactor: 1),
            'opt_no_def': _makeFood(
              'opt_no_def',
              'Azeite',
              unit: 'colher',
              gramsPerUnit: 10,
            ),
            'opt_with_def': _makeFood(
              'opt_with_def',
              'Folhas',
              aisle: 'hortifruti',
              adLibitum: true,
            ),
          },
          slots: const [
            PlanSlot(
              id: 'almoco',
              label: 'Almoço',
              time: '12:00',
              timeMinutes: 720,
              emoji: '🍽️',
              notes: [],
              variants: [
                PlanVariant(
                  id: 'v1',
                  label: 'Padrão',
                  groups: [
                    PlanGroup(
                      id: 'base',
                      label: 'Base',
                      min: 1,
                      max: 1,
                      defaultOptionIds: ['base'],
                      options: [
                        PlanOption(
                          id: 'base',
                          label: 'Arroz',
                          measure: '100 g',
                          items: [PlanOptionItem(foodId: 'base', grams: 100)],
                        ),
                      ],
                    ),
                    PlanGroup(
                      id: 'extra_sem_default',
                      label: 'Extra sem padrão',
                      min: 0,
                      max: 1,
                      defaultOptionIds: [],
                      options: [
                        PlanOption(
                          id: 'azeite',
                          label: 'Azeite',
                          measure: '10 g',
                          items: [
                            PlanOptionItem(foodId: 'opt_no_def', grams: 10),
                          ],
                        ),
                      ],
                    ),
                    PlanGroup(
                      id: 'extra_com_default',
                      label: 'Salada opcional',
                      min: 0,
                      max: 1,
                      defaultOptionIds: ['folhas'],
                      options: [
                        PlanOption(
                          id: 'folhas',
                          label: 'Folhas',
                          measure: 'à vontade',
                          items: [
                            PlanOptionItem(foodId: 'opt_with_def', grams: 50),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        final defaultConfig = buildDefaultShoppingConfig(
          plan: doc,
          now: fixedNow,
        );
        final groups = defaultConfig.slots['almoco']!.groupsByVariant['v1']!;
        expect(groups['extra_sem_default']!.days, 0);
        expect(groups['extra_com_default']!.days, 7);

        final itemsDefault = {
          for (final i in buildShoppingItems(plan: doc, config: defaultConfig))
            i.foodId!: i,
        };
        expect(itemsDefault.containsKey('base'), isTrue);
        expect(itemsDefault.containsKey('opt_no_def'), isFalse);
        expect(itemsDefault.containsKey('opt_with_def'), isTrue);

        // Now zero out extra_com_default as well -> ad_libitum food is omitted too
        final zeroBoth = defaultConfig.copyWith(
          slots: {
            'almoco': defaultConfig.slots['almoco']!.copyWith(
              groupsByVariant: {
                'v1': {
                  ...groups,
                  'extra_com_default': groups['extra_com_default']!.copyWith(
                    days: 0,
                  ),
                },
              },
            ),
          },
        );
        final itemsZero = {
          for (final i in buildShoppingItems(plan: doc, config: zeroBoth))
            i.foodId!: i,
        };
        expect(itemsZero.keys, ['base']);
      },
    );
  });

  group('previous config reuse & compatibility', () {
    test(
      'reuses compatible previous config and updates startsOn to tomorrow',
      () {
        final doc = _loadSampleDoc();
        var original = buildDefaultShoppingConfig(
          plan: doc,
          now: DateTime(2026, 12, 20),
          days: 10,
        );
        final jantar = doc.slotById('jantar')!;
        original = adjustSlotVariantDays(
          config: original,
          slot: jantar,
          targetVariantId: 'lanche',
          delta: 4,
        );

        final prevList = ShoppingList()
          ..createdAt = DateTime(2026, 12, 20)
          ..startsOn = DateTime(2026, 12, 21)
          ..days = original.days
          ..planRef = doc.ref
          ..configJson = original.toJsonString();

        final suggestion = suggestShoppingConfig(
          plan: doc,
          now: DateTime(2026, 12, 28, 9, 0),
          previousList: prevList,
        );

        expect(suggestion.reusedPrevious, isTrue);
        expect(suggestion.config.days, 10);
        expect(suggestion.config.startsOn, DateTime(2026, 12, 29));
        expect(suggestion.config.slots['jantar']!.daysForVariant('prato'), 6);
        expect(suggestion.config.slots['jantar']!.daysForVariant('lanche'), 4);
      },
    );

    test(
      'falls back to default config when previous config is incompatible with active plan',
      () {
        final doc = _loadSampleDoc();
        final base = buildDefaultShoppingConfig(plan: doc, now: fixedNow);
        final tamperedMap = base.toJson();
        final slots = tamperedMap['slots'] as Map<String, dynamic>;
        final cafe = slots['cafe'] as Map<String, dynamic>;
        final padrao =
            (cafe['groupsByVariant'] as Map<String, dynamic>)['padrao']
                as Map<String, dynamic>;
        // Reference an option that no longer exists in the plan
        (padrao['proteina'] as Map<String, dynamic>)['optionIds'] = [
          'opcao_removida',
        ];

        final incompatibleList = ShoppingList()
          ..createdAt = fixedNow
          ..startsOn = DateTime(2026, 12, 29)
          ..days = 7
          ..planRef = 'outro@1'
          ..configJson = jsonEncode(tamperedMap);

        final suggestion = suggestShoppingConfig(
          plan: doc,
          now: fixedNow,
          initialSelections: {
            'jantar': const PlanSelection(
              variantId: 'lanche',
              groups: {
                'carbo': ['pao'],
              },
            ),
          },
          previousList: incompatibleList,
        );

        expect(suggestion.reusedPrevious, isFalse);
        expect(suggestion.config.days, 7);
        // Falls back to initialSelection (lanche = 7 days)
        expect(suggestion.config.slots['jantar']!.daysForVariant('lanche'), 7);
      },
    );
  });

  group('share formatting & aisle grouping', () {
    test(
      'groups by canonical aisle labels, places checked items last, and formats share text',
      () {
        final list = ShoppingList()
          ..createdAt = fixedNow
          ..startsOn = DateTime(2026, 12, 29)
          ..days = 7
          ..planRef = 'exemplo@1'
          ..configJson = '{}'
          ..items = [
            ShoppingItem()
              ..foodId = 'pao'
              ..name = 'Pão francês'
              ..aisle = 'padaria'
              ..quantity = 7
              ..unit = 'unidade'
              ..checked = true,
            ShoppingItem()
              ..foodId = null
              ..name = 'Bisnaguinha'
              ..aisle = 'padaria'
              ..quantity = 1
              ..unit = 'pacote'
              ..checked = false,
            ShoppingItem()
              ..foodId = 'frango'
              ..name = 'Frango'
              ..aisle = 'acougue'
              ..grams = 1300
              ..checked = false,
            ShoppingItem()
              ..foodId = 'salada'
              ..name = 'Folhas'
              ..aisle = 'hortifruti'
              ..adLibitum = true
              ..checked = false,
            ShoppingItem()
              ..foodId = null
              ..name = 'Detergente'
              ..aisle = 'outros'
              ..checked = false,
          ];

        final grouped = groupShoppingItemsByAisle(list.items);
        expect(grouped.map((g) => g.label).toList(), [
          'Padaria',
          'Hortifruti',
          'Açougue',
          'Outros',
        ]);
        // In Padaria, unchecked Bisnaguinha comes before checked Pão francês
        expect(grouped.first.items.map((e) => e.item.name).toList(), [
          'Bisnaguinha',
          'Pão francês',
        ]);
        // Original indices preserved
        expect(grouped.first.items.map((e) => e.index).toList(), [1, 0]);

        final shareText = formatShoppingListForShare(list);
        expect(
          shareText,
          contains('Lista de mercado (29/12 a 04/01 · 7 dias)'),
        );
        expect(
          shareText,
          contains(
            'Padaria\n- [ ] Bisnaguinha — 1 pacote\n- [x] Pão francês — 7 unidades',
          ),
        );
        expect(shareText, contains('Hortifruti\n- [ ] Folhas — à vontade'));
        expect(shareText, contains('Açougue\n- [ ] Frango — 1,3 kg'));
        expect(shareText, contains('Outros\n- [ ] Detergente\n'));
        expect(shareText, contains('não descontam o que já há em casa'));
      },
    );

    test(
      'parseManualQuantityInput handles weights, quantities, ad libitum and free text',
      () {
        final w = parseManualQuantityInput('1,5 kg');
        expect(w.grams, 1500);

        final g = parseManualQuantityInput('500 g');
        expect(g.grams, 500);

        final q = parseManualQuantityInput('2 caixas');
        expect(q.quantity, 2);
        expect(q.unit, 'caixas');

        final ad = parseManualQuantityInput('à vontade');
        expect(ad.adLibitum, isTrue);

        final free = parseManualQuantityInput('meia dúzia');
        expect(free.unit, 'meia dúzia');
        expect(free.quantity, isNull);
      },
    );
  });

  test('units ending in ção get the right plural', () {
    String label(double quantity) => formatShoppingItemQuantity(
      ShoppingItem()
        ..unit = 'porção'
        ..quantity = quantity,
    );
    expect(label(1), '1 porção');
    expect(label(28), '28 porções');
  });
}
