import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar/isar.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/models/shopping_list.dart';
import 'package:gema/features/plan/providers/shopping_list_provider.dart';

import '../helpers/isar_test_helper.dart';

PlanDoc _loadSampleDoc() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return parsePlanJson(raw).doc!;
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    await ensureIsarCoreInitialized();
  });

  setUp(() async {
    tempDir = await openTestIsar(prefix: 'gema_shopping_list_isar_test_');
  });

  tearDown(() async {
    await closeTestIsar(tempDir);
  });

  test(
    'toggleItem persists checked state across Isar reopen without losing items',
    () async {
      final fixedNow = DateTime(2026, 12, 28, 10, 0);
      final container = ProviderContainer(
        overrides: [clockProvider.overrideWithValue(() => fixedNow)],
      );
      addTearDown(container.dispose);

      final doc = _loadSampleDoc();
      final config = buildDefaultShoppingConfig(plan: doc, now: fixedNow);
      final notifier = container.read(shoppingListNotifierProvider.notifier);

      final saved = await notifier.generateAndSave(plan: doc, config: config);
      final paoIndex = saved.items.indexWhere((i) => i.foodId == 'pao');
      expect(paoIndex, greaterThanOrEqualTo(0));
      expect(saved.items[paoIndex].checked, isFalse);

      await notifier.toggleItem(paoIndex, listId: saved.id);

      // Close and reopen Isar from the exact same directory to verify disk persistence
      await db.isar.close();
      db.isar = await Isar.open(db.gemaSchemas, directory: tempDir.path);

      final reloaded = (await db.isar.shoppingLists.get(saved.id))!;
      expect(reloaded.items, hasLength(4));
      expect(reloaded.items[paoIndex].checked, isTrue);
      for (var i = 0; i < reloaded.items.length; i++) {
        if (i != paoIndex) {
          expect(reloaded.items[i].checked, isFalse);
        }
      }
    },
  );

  test(
    'addManualItem, removeItem, and redo preserving manual items keep older lists in Isar',
    () async {
      var now = DateTime(2026, 12, 28, 10, 0);
      final container = ProviderContainer(
        overrides: [clockProvider.overrideWithValue(() => now)],
      );
      addTearDown(container.dispose);

      final doc = _loadSampleDoc();
      final config = buildDefaultShoppingConfig(plan: doc, now: now);
      final notifier = container.read(shoppingListNotifierProvider.notifier);

      final firstList = await notifier.generateAndSave(
        plan: doc,
        config: config,
      );
      expect(firstList.items, hasLength(4));

      await notifier.addManualItem(
        name: 'Azeite extra virgem',
        aisle: 'mercearia',
        quantityText: '1 garrafa',
      );
      await notifier.addManualItem(name: 'Item temporário', aisle: 'outros');

      final afterAdds = (await container.read(
        latestShoppingListProvider.future,
      ))!;
      expect(afterAdds.items, hasLength(6));
      final tempIdx = afterAdds.items.indexWhere(
        (i) => i.name == 'Item temporário',
      );
      expect(tempIdx, greaterThanOrEqualTo(0));

      // Removing the first item and undoing gives back the same list.
      final first = afterAdds.items.first;
      await notifier.toggleItem(0);
      final checked = (await db.isar.shoppingLists.get(firstList.id))!.items[0];
      await notifier.removeItem(0);
      await notifier.restoreItem(0, checked);
      final restored = (await db.isar.shoppingLists.get(firstList.id))!.items;
      expect(restored, hasLength(6));
      expect((restored[0].name, restored[0].checked), (first.name, true));
      await notifier.toggleItem(0);

      await notifier.removeItem(tempIdx);

      final afterRemove = (await db.isar.shoppingLists.get(firstList.id))!;
      expect(afterRemove.items, hasLength(5));
      expect(
        afterRemove.items.any((i) => i.name == 'Item temporário'),
        isFalse,
      );
      final manual = afterRemove.items.singleWhere((i) => i.foodId == null);
      expect(manual.name, 'Azeite extra virgem');
      expect(manual.aisle, 'mercearia');
      expect(manual.quantity, 1);
      expect(manual.unit, 'garrafa');

      // Check a plan item, then regenerate with preserveManualItems: true
      final paoIdx = afterRemove.items.indexWhere((i) => i.foodId == 'pao');
      await notifier.toggleItem(paoIdx);

      now = DateTime(2026, 12, 28, 11, 0);
      final updatedConfig = updateShoppingConfigDays(
        config: config,
        plan: doc,
        newDays: 10,
      );
      final secondList = await notifier.generateAndSave(
        plan: doc,
        config: updatedConfig,
        preserveManualItems: true,
        now: now,
      );

      // Both lists exist in Isar; latestShoppingListProvider returns only the newest
      expect(await db.isar.shoppingLists.count(), 2);
      final latest = (await container.read(latestShoppingListProvider.future))!;
      expect(latest.id, secondList.id);
      expect(latest.days, 10);

      // Manual item preserved; plan items recalculated for 10 days and unchecked
      final preservedManual = latest.items.where((i) => i.foodId == null);
      expect(preservedManual, hasLength(1));
      expect(preservedManual.single.name, 'Azeite extra virgem');
      expect(preservedManual.single.aisle, 'mercearia');

      final newPao = latest.items.singleWhere((i) => i.foodId == 'pao');
      expect(newPao.quantity, 10);
      expect(newPao.checked, isFalse);
    },
  );

  test('updateMarketChoice persists the new products and config', () async {
    final fixedNow = DateTime(2026, 12, 28, 10, 0);
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => fixedNow)],
    );
    addTearDown(container.dispose);

    final doc = _loadSampleDoc();
    final config = buildDefaultShoppingConfig(plan: doc, now: fixedNow);
    final notifier = container.read(shoppingListNotifierProvider.notifier);
    final saved = await notifier.generateAndSave(plan: doc, config: config);
    final paoIndex = saved.items.indexWhere((i) => i.foodId == 'pao');
    await notifier.toggleItem(paoIndex, listId: saved.id);

    await notifier.updateMarketChoice(
      plan: doc,
      foodId: 'salada',
      productIds: ['rucula'],
      listId: saved.id,
    );

    final reloaded = (await db.isar.shoppingLists.get(saved.id))!;
    final ids = reloaded.items.map((i) => i.foodId);
    expect(ids, contains('market:rucula'));
    expect(ids, isNot(contains('market:alface')));
    expect(reloaded.items.firstWhere((i) => i.foodId == 'pao').checked, isTrue);
    expect(shoppingConfigForList(plan: doc, list: reloaded)!.marketChoices, {
      'salada': ['rucula'],
    });
  });
}
