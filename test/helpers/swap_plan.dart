import 'package:gema/features/plan/models/meal_plan.dart';

/// Synthetic plan for the food swap tests.
PlanDoc swapPlan({int extraProteins = 0}) {
  PlanFood food(
    String id,
    String name,
    String group,
    double kcal,
    double protein,
    double carb,
    double fat, {
    double? gramsPerUnit,
  }) => PlanFood(
    id: id,
    name: name,
    foodGroup: group,
    prep: 'cozido',
    per100g: PlanMacrosPer100g(
      kcal: kcal,
      proteinG: protein,
      carbG: carb,
      fatG: fat,
    ),
    source: 'exemplo',
    purchase: PlanPurchase(
      aisle: 'outros',
      rawFactor: 1,
      unit: gramsPerUnit == null ? null : 'unidade',
      gramsPerUnit: gramsPerUnit,
    ),
  );

  final foods = [
    food('frango', 'Frango', 'proteina_animal', 160, 32, 0, 2.5),
    food('ovo', 'Ovo', 'proteina_animal', 146, 13, 1, 10, gramsPerUnit: 50),
    food('queijo', 'Queijo', 'laticinio', 300, 24, 2, 22),
    food('feijao', 'Feijão', 'leguminosa', 76, 5, 14, 0.5),
    food('boi', 'Carne bovina magra', 'proteina_animal', 180, 30, 0, 6),
    food('arroz', 'Arroz', 'graos_cereais', 128, 2.5, 28, 0.2),
    food('pao', 'Pão', 'graos_cereais', 300, 8, 58, 3, gramsPerUnit: 50),
    food('batata', 'Batata', 'tuberculo', 52, 1.2, 12, 0),
    food('banana', 'Banana', 'fruta', 90, 1, 23, 0.3, gramsPerUnit: 70),
    food('maca', 'Maçã', 'fruta', 56, 0.3, 15, 0, gramsPerUnit: 130),
    food('fruta_generica', 'Fruta da estação', 'fruta', 70, 0.8, 18, 0),
    food('azeite', 'Azeite', 'gordura', 884, 0, 0, 100),
    for (var i = 0; i < extraProteins; i++)
      food('extra$i', 'Extra $i', 'proteina_animal', 160, 32, 0, 2.5 + i),
  ];

  PlanGroup group(String id, List<(String, double)> items) => PlanGroup(
    id: id,
    label: 'Grupo $id',
    min: 1,
    max: 1,
    defaultOptionIds: [items.first.$1],
    options: [
      PlanOption(
        id: items.first.$1,
        label: foods.firstWhere((f) => f.id == items.first.$1).name,
        measure: '${items.first.$2.round()} g',
        items: [
          for (final (foodId, grams) in items)
            PlanOptionItem(foodId: foodId, grams: grams),
        ],
      ),
    ],
  );

  return PlanDoc(
    format: 'gema.meal_plan',
    schemaVersion: 1,
    planId: 'troca',
    revision: 1,
    name: 'Plano de troca',
    foods: {for (final f in foods) f.id: f},
    guidelines: const [],
    slots: [
      PlanSlot(
        id: 'almoco',
        label: 'Almoço',
        time: '12:00',
        timeMinutes: 720,
        emoji: '🍽️',
        notes: const [],
        variants: [
          PlanVariant(
            id: 'padrao',
            label: 'Padrão',
            groups: [
              group('proteina', [('frango', 120)]),
              group('lanche', [('frango', 125)]),
              group('carbo', [('arroz', 150)]),
              group('fruta', [('banana', 70)]),
              group('misto', [('frango', 100), ('arroz', 50)]),
              group('gordura', [('azeite', 10)]),
            ],
          ),
        ],
      ),
    ],
  );
}
