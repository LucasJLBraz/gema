import 'package:flutter_test/flutter_test.dart';

import 'package:gema/features/meals/logic/food_search.dart';

FoodHit _hit(String name, int day, {double kcal = 100}) =>
    FoodHit(name: name, time: DateTime(2026, 12, day), kcal: kcal);

List<String> _names(String query, List<FoodHit> all) => [
  for (final h in searchFoodHits(all, query)) h.name,
];

void main() {
  test('needs two letters', () {
    expect(_names('a', [_hit('arroz', 1)]), isEmpty);
    expect(_names(' a ', [_hit('arroz', 1)]), isEmpty);
    expect(_names('ar', [_hit('arroz', 1)]), ['arroz']);
  });

  test('prefix before middle match, newest first in each', () {
    final all = [
      _hit('pão com frango', 20),
      _hit('frango grelhado', 1),
      _hit('Frango assado', 5),
      _hit('salada de frango', 10),
    ];
    expect(_names('fran', all), [
      'Frango assado',
      'frango grelhado',
      'pão com frango',
      'salada de frango',
    ]);
  });

  test('one per normalized name, keeping the newest, at most 4', () {
    final all = [
      _hit('Feijão', 1, kcal: 1),
      _hit('feijao', 9, kcal: 9),
      for (var i = 0; i < 6; i++) _hit('feijão $i', 2),
    ];
    final hits = searchFoodHits(all, 'FEIJÃO');
    expect(hits, hasLength(4));
    expect(hits.first.kcal, 9);
    expect(hits.where((h) => h.name == 'Feijão'), isEmpty);
  });

  test('nothing found', () {
    expect(_names('xyz', [_hit('arroz', 1)]), isEmpty);
  });
}
