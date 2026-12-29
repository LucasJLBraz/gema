import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/db/database.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/food_history_provider.dart';
import 'package:gema/features/products/models/product.dart';

import '../helpers/isar_test_helper.dart';

final _now = DateTime(2026, 12, 28, 14);

Meal _meal(String note, int daysAgo, {MealStatus status = MealStatus.done}) =>
    Meal()
      ..capturedAt = _now.subtract(Duration(days: daysAgo))
      ..userNote = note
      ..source = MealSource.aiPhoto
      ..status = status
      ..kcalPoint = 300
      ..proteinPoint = 20
      ..carbPoint = 30
      ..fatPoint = 10
      ..createdAt = _now
      ..updatedAt = _now;

void main() {
  late Directory dir;

  setUpAll(ensureIsarCoreInitialized);
  setUp(() async => dir = await openTestIsar());
  tearDown(() => closeTestIsar(dir));

  test('scanned products and recorded meals of the last 60 days', () async {
    final noKcal = _meal('água', 1)..kcalPoint = 0;
    final unnamed = _meal('', 1);
    await isar.writeTxn(() async {
      await isar.meals.putAll([
        _meal('recente', 2),
        _meal('antiga', 61),
        _meal('na fila', 1, status: MealStatus.queued),
        _meal('rápida', 1, status: MealStatus.provisional)
          ..source = MealSource.quickAdd,
        // An unconfirmed plan suggestion is not something eaten yet.
        _meal('sugestão', 1, status: MealStatus.provisional)
          ..planSelectionJson = '{}',
        noKcal,
        unnamed,
      ]);
      final component = MealComponent()
        ..name = 'ovo'
        ..normalizedTag = 'ovo'
        ..grupoAlimentar = 'proteina'
        ..metodoPreparo = 'cozido';
      await isar.mealComponents.put(component);
      unnamed.components.add(component);
      await unnamed.components.save();
      await isar.products.put(
        Product()
          ..barcode = '1'
          ..name = 'Iogurte'
          ..kcal100g = 60
          ..protein100g = 4
          ..carb100g = 5
          ..fat100g = 3
          ..lastScannedAt = _now.subtract(const Duration(days: 200)),
      );
    });

    final hits = await loadFoodHits(isar, _now);
    final byName = {for (final h in hits) h.name: h};
    expect(
      byName.keys,
      unorderedEquals(['recente', 'rápida', 'ovo', 'Iogurte']),
    );
    expect(byName['recente']!.carb, 30);
    expect(byName['recente']!.isProduct, isFalse);
    expect(byName['Iogurte']!.isProduct, isTrue);
    expect(byName['Iogurte']!.kcal, 60);
  });
}
