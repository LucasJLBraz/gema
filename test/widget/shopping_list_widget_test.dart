import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/models/shopping_list.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/plan/providers/shopping_list_provider.dart';
import 'package:gema/features/plan/screens/plan_screen.dart';
import 'package:gema/features/plan/widgets/shopping_list_tab.dart';

String _sampleRaw() =>
    File('test/fixtures/meal_plan_sample.json').readAsStringSync();

MealPlan _samplePlanRecord() => MealPlan()
  ..id = 1
  ..planId = 'exemplo'
  ..revision = 1
  ..name = 'Plano de exemplo'
  ..schemaVersion = 1
  ..sourceJson = _sampleRaw()
  ..importedAt = DateTime(2026, 12, 28, 7, 0)
  ..isActive = true;

class _FakeShoppingStore {
  final _controller = StreamController<ShoppingList?>.broadcast();
  ShoppingList? current;
  int _nextId = 1;

  Stream<ShoppingList?> watchLatest() async* {
    yield current;
    yield* _controller.stream;
  }

  void emit(ShoppingList? value) {
    current = value;
    _controller.add(value);
  }

  ShoppingList generate({
    required PlanDoc plan,
    required ShoppingConfig config,
    required bool preserveManualItems,
    required DateTime now,
  }) {
    final items = List<ShoppingItem>.of(
      buildShoppingItems(plan: plan, config: config),
    );
    if (preserveManualItems) {
      items.addAll(extractPreservedManualItems(current));
    }
    final created = ShoppingList()
      ..id = _nextId++
      ..createdAt = now
      ..startsOn = dateOnly(config.startsOn)
      ..days = config.days
      ..planRef = plan.ref
      ..configJson = config.toJsonString()
      ..items = items;
    emit(created);
    return created;
  }

  void toggle(int index) {
    final list = current;
    if (list == null || index < 0 || index >= list.items.length) return;
    final updated = List<ShoppingItem>.of(list.items);
    final old = updated[index];
    updated[index] = ShoppingItem()
      ..foodId = old.foodId
      ..name = old.name
      ..aisle = old.aisle
      ..grams = old.grams
      ..quantity = old.quantity
      ..unit = old.unit
      ..adLibitum = old.adLibitum
      ..checked = !old.checked;
    final next = ShoppingList()
      ..id = list.id
      ..createdAt = list.createdAt
      ..startsOn = list.startsOn
      ..days = list.days
      ..planRef = list.planRef
      ..configJson = list.configJson
      ..items = updated;
    emit(next);
  }

  void addManual({
    required String name,
    required String aisle,
    String? quantityText,
  }) {
    final list = current;
    if (list == null) return;
    final parsed = parseManualQuantityInput(quantityText);
    final item = ShoppingItem()
      ..foodId = null
      ..name = name.trim()
      ..aisle = normalizeAisle(aisle)
      ..grams = parsed.grams
      ..quantity = parsed.quantity
      ..unit = parsed.unit
      ..adLibitum = parsed.adLibitum
      ..checked = false;
    final next = ShoppingList()
      ..id = list.id
      ..createdAt = list.createdAt
      ..startsOn = list.startsOn
      ..days = list.days
      ..planRef = list.planRef
      ..configJson = list.configJson
      ..items = [...list.items, item];
    emit(next);
  }

  void remove(int index) {
    final list = current;
    if (list == null || index < 0 || index >= list.items.length) return;
    final updated = List<ShoppingItem>.of(list.items)..removeAt(index);
    final next = ShoppingList()
      ..id = list.id
      ..createdAt = list.createdAt
      ..startsOn = list.startsOn
      ..days = list.days
      ..planRef = list.planRef
      ..configJson = list.configJson
      ..items = updated;
    emit(next);
  }

  void dispose() {
    _controller.close();
  }
}

class _InMemoryShoppingListNotifier extends ShoppingListNotifier {
  _InMemoryShoppingListNotifier(this._store, this._now);

  final _FakeShoppingStore _store;
  final DateTime _now;

  @override
  Future<ShoppingList?> build() async => _store.current;

  @override
  Future<ShoppingList> generateAndSave({
    required PlanDoc plan,
    required ShoppingConfig config,
    bool preserveManualItems = false,
    DateTime? now,
  }) async {
    return _store.generate(
      plan: plan,
      config: config,
      preserveManualItems: preserveManualItems,
      now: now ?? _now,
    );
  }

  @override
  Future<void> toggleItem(int index, {int? listId}) async {
    _store.toggle(index);
  }

  @override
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
    _store.addManual(name: name, aisle: aisle, quantityText: quantityText);
  }

  @override
  Future<void> removeItem(int index, {int? listId}) async {
    _store.remove(index);
  }
}

void main() {
  testWidgets(
    'PlanScreen Mercado segment: generate list, check item moves to end of aisle, add manual item, and confirm redo when checked',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fixedNow = DateTime(2026, 12, 28, 10, 0);
      final store = _FakeShoppingStore();
      addTearDown(store.dispose);

      final record = _samplePlanRecord();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => fixedNow),
            activePlanRecordProvider.overrideWith(
              (ref) => Stream.value(record),
            ),
            activeGoalProvider.overrideWith((ref) async => null),
            todayMealsProvider.overrideWith((ref) => Stream.value(<Meal>[])),
            planHistoricalMealsProvider.overrideWith(
              (ref) => Stream.value(<Meal>[]),
            ),
            latestShoppingListProvider.overrideWith(
              (ref) => store.watchLatest(),
            ),
            shoppingListNotifierProvider.overrideWith(
              () => _InMemoryShoppingListNotifier(store, fixedNow),
            ),
          ],
          child: const MaterialApp(home: PlanScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to 3rd segment: Mercado
      expect(find.text('Hoje'), findsOneWidget);
      expect(find.text('Mercado'), findsOneWidget);
      expect(find.text('Orientações'), findsOneWidget);

      await tester.tap(find.text('Mercado'));
      await tester.pumpAndSettle();

      // Empty state
      expect(find.text('Nenhuma lista de mercado'), findsOneWidget);
      await tester.tap(find.text('Configurar lista'));
      await tester.pumpAndSettle();

      // Config sheet opens with default 7 days
      expect(find.text('Configurar lista de mercado'), findsOneWidget);
      expect(find.text('7 dias'), findsWidgets);

      // Scroll to Gerar lista and submit
      await tester.scrollUntilVisible(
        find.text('Gerar lista'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Gerar lista'));
      await tester.pumpAndSettle();

      // List rendered grouped by aisles with estimate disclaimer
      expect(find.text('PADARIA'), findsOneWidget);
      expect(find.text('HORTIFRUTI'), findsOneWidget);
      expect(find.text('AÇOUGUE'), findsOneWidget);
      expect(find.text('LATICÍNIOS'), findsOneWidget);
      expect(find.text('Pão francês'), findsOneWidget);
      expect(find.text('7 unidades'), findsOneWidget);
      expect(find.text('1,4 kg'), findsOneWidget);
      // "Folhas" is a generic salad: it is bought as lettuce.
      expect(find.text('Alface'), findsOneWidget);
      expect(find.text('3 pés'), findsOneWidget);
      expect(
        find.textContaining('não descontam o que você já tem em casa'),
        findsOneWidget,
      );

      // Add a manual item in Padaria so we can observe checked item moving to end of Padaria
      await tester.tap(find.text('Adicionar item'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Torrada integral');
      await tester.enterText(find.byType(TextField).last, '2 pacotes');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Padaria'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ElevatedButton, 'Adicionar'));
      await tester.pumpAndSettle();

      expect(find.text('Torrada integral'), findsOneWidget);
      expect(find.text('Manual'), findsOneWidget);

      // Initially Pão francês is above Torrada integral
      final paoYBefore = tester.getTopLeft(find.text('Pão francês')).dy;
      final torradaYBefore = tester
          .getTopLeft(find.text('Torrada integral'))
          .dy;
      expect(paoYBefore, lessThan(torradaYBefore));

      // Tap Pão francês to check it -> moves to end of Padaria (below Torrada integral)
      await tester.tap(find.text('Pão francês'));
      await tester.pumpAndSettle();

      final paoYAfter = tester.getTopLeft(find.text('Pão francês')).dy;
      final torradaYAfter = tester.getTopLeft(find.text('Torrada integral')).dy;
      expect(paoYAfter, greaterThan(torradaYAfter));
      expect(find.text('1 de 5 marcados'), findsOneWidget);

      // Tap Refazer lista -> confirmation dialog appears because 1 item is checked
      await tester.tap(find.byTooltip('Refazer lista'));
      await tester.pumpAndSettle();

      expect(find.text('Refazer lista?'), findsOneWidget);
      expect(find.textContaining('1 item marcado'), findsOneWidget);

      // Cancel keeps current list intact
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Configurar lista de mercado'), findsNothing);

      // Confirm opens config sheet reusing previous config and preserving manual item
      await tester.tap(find.byTooltip('Refazer lista'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Refazer'));
      await tester.pumpAndSettle();

      expect(find.text('Configurar lista de mercado'), findsOneWidget);
      expect(
        find.text('Usando a configuração da última lista.'),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('Gerar lista'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Gerar lista'));
      await tester.pumpAndSettle();

      // Manual item still present, plan items reset to unchecked
      expect(find.text('Torrada integral'), findsOneWidget);
      expect(find.text('0 de 5 marcados'), findsOneWidget);

      // Delete button removes item
      await tester.tap(find.byTooltip('Remover Torrada integral'));
      await tester.pumpAndSettle();
      expect(find.text('Torrada integral'), findsNothing);
      expect(find.text('0 de 4 marcados'), findsOneWidget);
    },
  );

  testWidgets('ShoppingListTab Compartilhar exports grouped text via hook', (
    tester,
  ) async {
    final fixedNow = DateTime(2026, 12, 28, 10, 0);
    final doc = parsePlanJson(_sampleRaw()).doc!;
    final store = _FakeShoppingStore();
    addTearDown(store.dispose);
    String? sharedPayload;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => fixedNow),
          latestShoppingListProvider.overrideWith((ref) => store.watchLatest()),
          shoppingListNotifierProvider.overrideWith(
            () => _InMemoryShoppingListNotifier(store, fixedNow),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ShoppingListTab(
              plan: doc,
              slots: const [],
              onShareText: (text) async {
                sharedPayload = text;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Configurar lista'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Gerar lista'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Gerar lista'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gerar lista'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Compartilhar'));
    await tester.pumpAndSettle();

    expect(sharedPayload, isNotNull);
    expect(sharedPayload, contains('Padaria'));
    expect(sharedPayload, contains('Pão francês — 7 unidades'));
    expect(sharedPayload, contains('Frango — 1,4 kg'));
    expect(sharedPayload, contains('Alface — 3 pés (cerca de 750 g)'));
  });
}
