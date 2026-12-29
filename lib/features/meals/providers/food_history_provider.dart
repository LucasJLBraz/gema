import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar/isar.dart';

import '../../../core/db/database.dart';
import '../../../core/time/current_day_provider.dart';
import '../../plan/logic/plan_logic.dart';
import '../../products/models/product.dart';
import '../logic/food_search.dart';
import '../models/meal.dart';

const _mealLookback = Duration(days: 60);

/// What quick add can search: scanned products and recent recorded meals.
final foodHistoryProvider = FutureProvider.autoDispose<List<FoodHit>>(
  (ref) => loadFoodHits(isar, ref.watch(clockProvider)()),
);

Future<List<FoodHit>> loadFoodHits(Isar db, DateTime now) async {
  final hits = <FoodHit>[
    for (final p in await db.products.where().findAll())
      FoodHit(
        name: p.name,
        time: p.lastScannedAt,
        kcal: p.kcal100g,
        protein: p.protein100g,
        carb: p.carb100g,
        fat: p.fat100g,
        isProduct: true,
      ),
  ];
  final meals = await db.meals
      .filter()
      .group(
        // A quick add stays `provisional`: it is recorded, only not analysed.
        (q) => q
            .statusEqualTo(MealStatus.done)
            .or()
            .statusEqualTo(MealStatus.provisional),
      )
      .capturedAtGreaterThan(now.subtract(_mealLookback))
      .findAll();
  for (final meal in meals) {
    if (isPlanSuggestion(meal)) continue;
    var name = meal.userNote.trim();
    if (name.isEmpty) {
      await meal.components.load();
      name = meal.components.map((c) => c.name).join(', ');
    }
    if (name.isEmpty || meal.kcalPoint <= 0) continue;
    hits.add(
      FoodHit(
        name: name,
        time: meal.capturedAt,
        kcal: meal.kcalPoint.toDouble(),
        protein: meal.proteinPoint.toDouble(),
        carb: meal.carbPoint.toDouble(),
        fat: meal.fatPoint.toDouble(),
      ),
    );
  }
  return hits;
}
