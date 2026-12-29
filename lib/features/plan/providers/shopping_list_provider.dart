import 'package:isar/isar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/db/database.dart';
import '../../../core/time/current_day_provider.dart';
import '../logic/shopping_list_logic.dart';
import '../models/meal_plan.dart';
import '../models/shopping_list.dart';

part 'shopping_list_provider.g.dart';

ShoppingList? _pickLatestShoppingList(List<ShoppingList> lists) {
  if (lists.isEmpty) return null;
  final sorted = [...lists]
    ..sort((a, b) {
      final cmp = b.createdAt.compareTo(a.createdAt);
      if (cmp != 0) return cmp;
      return b.id.compareTo(a.id);
    });
  return sorted.first;
}

ShoppingItem _cloneShoppingItem(ShoppingItem source, {bool? checked}) {
  return ShoppingItem()
    ..foodId = source.foodId
    ..name = source.name
    ..aisle = source.aisle
    ..grams = source.grams
    ..quantity = source.quantity
    ..unit = source.unit
    ..adLibitum = source.adLibitum
    ..checked = checked ?? source.checked;
}

@riverpod
Stream<ShoppingList?> latestShoppingList(LatestShoppingListRef ref) {
  return isar.shoppingLists
      .where()
      .watch(fireImmediately: true)
      .map(_pickLatestShoppingList);
}

@riverpod
class ShoppingListNotifier extends _$ShoppingListNotifier {
  @override
  Future<ShoppingList?> build() async {
    final lists = await isar.shoppingLists.where().findAll();
    return _pickLatestShoppingList(lists);
  }

  Future<ShoppingList?> _resolveTargetList(int? listId) async {
    if (listId != null) {
      return isar.shoppingLists.get(listId);
    }
    final lists = await isar.shoppingLists.where().findAll();
    return _pickLatestShoppingList(lists);
  }

  /// Generates and persists a new [ShoppingList] from [plan] and [config].
  /// Previous lists remain stored in Isar (without a dedicated screen).
  /// When [preserveManualItems] is true, manual items (`foodId == null`) from
  /// the current latest list are copied into the new list.
  Future<ShoppingList> generateAndSave({
    required PlanDoc plan,
    required ShoppingConfig config,
    bool preserveManualItems = false,
    DateTime? now,
  }) async {
    final createdAt = now ?? ref.read(clockProvider)();
    final computedItems = buildShoppingItems(plan: plan, config: config);

    late ShoppingList saved;
    await isar.writeTxn(() async {
      final items = List<ShoppingItem>.of(computedItems);
      if (preserveManualItems) {
        final existing = _pickLatestShoppingList(
          await isar.shoppingLists.where().findAll(),
        );
        items.addAll(extractPreservedManualItems(existing));
      }

      final newList = ShoppingList()
        ..createdAt = createdAt
        ..startsOn = dateOnly(config.startsOn)
        ..days = config.days
        ..planRef = plan.ref
        ..configJson = config.toJsonString()
        ..items = items;

      await isar.shoppingLists.put(newList);
      saved = newList;
    });

    ref.invalidateSelf();
    return saved;
  }

  /// Changes the products bought for generic food [foodId] and recalculates the
  /// list, keeping manual, checked and removed items (`replaceMarketChoices`).
  Future<void> updateMarketChoice({
    required PlanDoc plan,
    required String foodId,
    required List<String> productIds,
    int? listId,
  }) async {
    await isar.writeTxn(() async {
      final list = await _resolveTargetList(listId);
      if (list == null) return;
      final config = shoppingConfigForList(plan: plan, list: list);
      if (config == null) return;
      final next = config.withMarketChoice(foodId, productIds);
      list
        ..items = replaceMarketChoices(
          plan: plan,
          oldConfig: config,
          newConfig: next,
          items: list.items,
        )
        ..configJson = next.toJsonString();
      await isar.shoppingLists.put(list);
    });
    ref.invalidateSelf();
  }

  /// Toggles the `checked` flag of item at [index] and persists immediately
  /// using `List.of(list.items)` (required for Isar `@embedded` lists).
  Future<void> toggleItem(int index, {int? listId}) async {
    await isar.writeTxn(() async {
      final list = await _resolveTargetList(listId);
      if (list == null || index < 0 || index >= list.items.length) return;
      final updated = List<ShoppingItem>.of(list.items);
      final current = updated[index];
      updated[index] = _cloneShoppingItem(current, checked: !current.checked);
      list.items = updated;
      await isar.shoppingLists.put(list);
    });
    ref.invalidateSelf();
  }

  /// Adds a manual item (`foodId == null`) to the latest shopping list.
  Future<void> addManualItem({
    required String name,
    String aisle = 'outros',
    String? quantityText,
    double? grams,
    double? quantity,
    String? unit,
    bool adLibitum = false,
    int? listId,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return;

    var resolvedGrams = grams;
    var resolvedQuantity = quantity;
    var resolvedUnit = unit?.trim().isEmpty == true ? null : unit?.trim();
    var resolvedAdLibitum = adLibitum;

    if (resolvedGrams == null &&
        resolvedQuantity == null &&
        resolvedUnit == null &&
        !resolvedAdLibitum &&
        quantityText != null &&
        quantityText.trim().isNotEmpty) {
      final parsed = parseManualQuantityInput(quantityText);
      resolvedGrams = parsed.grams;
      resolvedQuantity = parsed.quantity;
      resolvedUnit = parsed.unit;
      resolvedAdLibitum = parsed.adLibitum;
    }

    final item = ShoppingItem()
      ..foodId = null
      ..name = trimmedName
      ..aisle = normalizeAisle(aisle)
      ..grams = resolvedGrams
      ..quantity = resolvedQuantity
      ..unit = resolvedUnit
      ..adLibitum = resolvedAdLibitum
      ..checked = false;

    await isar.writeTxn(() async {
      final list = await _resolveTargetList(listId);
      if (list == null) return;
      final updated = List<ShoppingItem>.of(list.items)..add(item);
      list.items = updated;
      await isar.shoppingLists.put(list);
    });
    ref.invalidateSelf();
  }

  /// Removes item at [index] from the latest shopping list.
  Future<void> removeItem(int index, {int? listId}) async {
    await isar.writeTxn(() async {
      final list = await _resolveTargetList(listId);
      if (list == null || index < 0 || index >= list.items.length) return;
      final updated = List<ShoppingItem>.of(list.items)..removeAt(index);
      list.items = updated;
      await isar.shoppingLists.put(list);
    });
    ref.invalidateSelf();
  }

  /// Undoes [removeItem]: puts [item] back at [index].
  Future<void> restoreItem(int index, ShoppingItem item, {int? listId}) async {
    await isar.writeTxn(() async {
      final list = await _resolveTargetList(listId);
      if (list == null) return;
      list.items = List<ShoppingItem>.of(list.items)
        ..insert(index.clamp(0, list.items.length), _cloneShoppingItem(item));
      await isar.shoppingLists.put(list);
    });
    ref.invalidateSelf();
  }
}
