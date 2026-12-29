import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/theme/app_theme.dart';
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/models/shopping_list.dart';
import 'package:gema/features/plan/providers/shopping_list_provider.dart';
import 'package:gema/features/plan/widgets/shopping_list_tab.dart';

final _now = DateTime(2026, 12, 28, 10);

PlanFood _food(String id, String name, String group, {String? unit}) {
  return PlanFood(
    id: id,
    name: name,
    foodGroup: group,
    prep: 'cru',
    per100g: const PlanMacrosPer100g(kcal: 50, proteinG: 1, carbG: 5, fatG: 1),
    source: 'test',
    purchase: PlanPurchase(
      aisle: group == 'fruta' ? 'hortifruti' : 'acougue',
      unit: unit,
      gramsPerUnit: unit == null ? null : 130,
      rawFactor: 1,
    ),
  );
}

PlanOption _opt(String id, String label, double grams) => PlanOption(
  id: id,
  label: label,
  measure: '4 porções grandes (${grams.round()} g)',
  items: [PlanOptionItem(foodId: id, grams: grams)],
);

PlanGroup _group(String id, List<PlanOption> options) => PlanGroup(
  id: id,
  label: id,
  min: 1,
  max: 1,
  defaultOptionIds: [options.first.id],
  options: options,
);

PlanDoc _doc() => PlanDoc(
  format: 'gema.meal_plan',
  schemaVersion: 1,
  planId: 'sintetico',
  revision: 1,
  name: 'Plano sintético',
  foods: {
    'fruta': _food('fruta', 'Fruta', 'fruta', unit: 'porção'),
    'frango': _food('frango', 'Frango', 'proteina_animal'),
    'peru': _food('peru', 'Peru', 'proteina_animal'),
  },
  slots: [
    PlanSlot(
      id: 'almoco',
      label: 'Almoço',
      time: '12:00',
      timeMinutes: 720,
      emoji: '🍽️',
      notes: const ['Prefira kiwi.'],
      variants: [
        PlanVariant(
          id: 'v1',
          label: 'Padrão',
          groups: [
            _group('Proteína', [
              _opt('frango', 'Frango', 100),
              _opt('peru', 'Peru', 100),
            ]),
            _group('Sobremesa', [_opt('fruta', 'Fruta', 520)]),
          ],
        ),
      ],
    ),
  ],
  guidelines: const [],
);

class _FakeStore {
  final controller = StreamController<ShoppingList?>.broadcast();
  ShoppingList? current;

  Stream<ShoppingList?> watch() async* {
    yield current;
    yield* controller.stream;
  }

  void save(PlanDoc plan, ShoppingConfig config, List<ShoppingItem> items) {
    current = ShoppingList()
      ..id = 1
      ..createdAt = _now
      ..startsOn = config.startsOn
      ..days = config.days
      ..planRef = plan.ref
      ..configJson = config.toJsonString()
      ..items = items;
    controller.add(current);
  }
}

class _FakeNotifier extends ShoppingListNotifier {
  _FakeNotifier(this.store);

  final _FakeStore store;

  @override
  Future<ShoppingList?> build() async => store.current;

  @override
  Future<ShoppingList> generateAndSave({
    required PlanDoc plan,
    required ShoppingConfig config,
    bool preserveManualItems = false,
    DateTime? now,
  }) async {
    store.save(plan, config, buildShoppingItems(plan: plan, config: config));
    return store.current!;
  }

  @override
  Future<void> updateMarketChoice({
    required PlanDoc plan,
    required String foodId,
    required List<String> productIds,
    int? listId,
  }) async {
    final list = store.current!;
    final config = shoppingConfigForList(plan: plan, list: list)!;
    final next = config.withMarketChoice(foodId, productIds);
    store.save(
      plan,
      next,
      replaceMarketChoices(
        plan: plan,
        oldConfig: config,
        newConfig: next,
        items: list.items,
      ),
    );
  }
}

/// Pumps the tab on a 360 dp phone with 1.3 text scale: any overflow fails.
/// A tall [height] keeps the whole config sheet built.
Future<_FakeStore> _pump(
  WidgetTester tester, {
  bool dark = false,
  double height = 780,
}) async {
  tester.view.physicalSize = Size(360, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = _FakeStore();
  addTearDown(store.controller.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => _now),
        latestShoppingListProvider.overrideWith((ref) => store.watch()),
        shoppingListNotifierProvider.overrideWith(() => _FakeNotifier(store)),
      ],
      child: MaterialApp(
        theme: buildTheme(dark: dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: ShoppingListTab(plan: _doc(), slots: const []),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Set<int> _variety(WidgetTester tester) => tester
    .widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>))
    .selected;

void main() {
  testWidgets('config sheet: variety, days per option and closed summary', (
    tester,
  ) async {
    await _pump(tester, height: 2400);
    await _tap(tester, find.text('Configurar lista'));

    expect(_variety(tester), {2});
    expect(find.textContaining('Frango 4 dias · Peru 3 dias'), findsOneWidget);

    await _tap(tester, find.text('Editar'));
    expect(find.textContaining('Rodízio'), findsNothing);
    expect(find.text('4 dias'), findsOneWidget);
    expect(find.text('3 dias'), findsOneWidget);
    final more = find.byTooltip('Mais dias de Peru');
    final target = find.ancestor(of: more, matching: find.byType(IconButton));
    expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
    await _tap(tester, more);
    expect(find.text('4 dias'), findsOneWidget);
    await _tap(tester, find.byTooltip('Menos dias de Peru'));
    await _tap(tester, find.byTooltip('Menos dias de Peru'));
    expect(find.text('5 dias'), findsOneWidget);
    expect(find.text('2 dias'), findsOneWidget);

    await _tap(tester, find.text('Repetir'));
    expect(_variety(tester), {1});
    expect(find.byTooltip('Mais dias de Peru'), findsNothing);
  });

  testWidgets('config sheet: generic food shows its products and picks them', (
    tester,
  ) async {
    final store = await _pump(tester, height: 2400);
    await _tap(tester, find.text('Configurar lista'));
    await _tap(tester, find.text('Editar'));

    // Kiwi is cited by the plan, so it leads the default choice.
    expect(find.text('Banana, maçã, laranja, kiwi'), findsOneWidget);
    await _tap(tester, find.text('Escolher'));
    expect(find.text('28 porções em 7 dias, 4 por dia'), findsOneWidget);
    expect(find.text('Indicado no seu plano'), findsOneWidget);
    await _tap(tester, find.text('Banana'));
    await _tap(tester, find.text('Salvar'));
    expect(find.text('Maçã, laranja, kiwi'), findsOneWidget);
    expect(store.current, isNull); // draft only

    await _tap(tester, find.text('Gerar lista'));
    final ids = store.current!.items.map((i) => i.foodId);
    expect(ids, contains('market:kiwi'));
    expect(ids, isNot(contains('market:banana')));
  });

  for (final dark in [false, true]) {
    testWidgets('list: detail line and swapping fruit (dark: $dark)', (
      tester,
    ) async {
      final store = await _pump(tester, dark: dark);
      final doc = _doc();
      final config = buildDefaultShoppingConfig(plan: doc, now: _now);
      store.save(doc, config, buildShoppingItems(plan: doc, config: config));
      await tester.pumpAndSettle();

      await _tap(tester, find.text('Trocar frutas'));
      expect(find.text('Frutas'), findsOneWidget);
      // Live quantity on chosen rows only.
      expect(find.text('7 unidades'), findsWidgets);
      // The last chosen product cannot be removed.
      for (final name in ['Banana', 'Maçã', 'Laranja', 'Kiwi']) {
        await _tap(tester, find.widgetWithText(InkWell, name).last);
      }
      expect(find.text('56 unidades'), findsOneWidget);
      await _tap(tester, find.text('Salvar'));

      expect(
        store.current!.items.map((i) => i.foodId),
        unorderedEquals(['frango', 'market:kiwi']),
      );
      expect(find.text('cerca de 5,04 kg'), findsOneWidget);
    });
  }

  testWidgets('list of another plan has no swap buttons', (tester) async {
    final store = await _pump(tester);
    final doc = _doc();
    final config = buildDefaultShoppingConfig(plan: doc, now: _now);
    store.save(doc, config, buildShoppingItems(plan: doc, config: config));
    store.current!.planRef = 'outro@1';
    store.controller.add(store.current);
    await tester.pumpAndSettle();
    expect(find.text('Trocar frutas'), findsNothing);
  });
}
