import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/screens/confirm_meal_screen.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';

class _FakeMealQueueNotifier extends MealQueueNotifier {
  int? deletedMealId;
  int? retriedMealId;
  (String, Map<String, List<String>>)? confirmed;

  @override
  Future<List<Meal>> build() async => [];

  @override
  Future<void> deleteMeal(int mealId) async {
    deletedMealId = mealId;
  }

  @override
  Future<void> savePlanMeal(
    int mealId, {
    required PlanDoc plan,
    required String slotId,
    required String variantId,
    required Map<String, List<String>> selection,
    required DateTime eatenAt,
    PlanDetail? detail,
  }) async {
    confirmed = (slotId, selection);
  }

  final detailChanges = <PlanDetail>[];
  PlanDetail stored = PlanDetail.empty;

  @override
  Future<void> updatePlanDetail(
    int mealId,
    PlanDoc plan,
    PlanDetail Function(PlanDetail) change,
  ) async {
    detailChanges.add(stored = change(stored));
  }

  @override
  Future<void> retryMeal(int mealId) async => retriedMealId = mealId;

  String? judgedSlotId;

  @override
  Future<bool> judgeAsPlanSlot(
    int mealId, {
    required String planRef,
    required String slotId,
  }) async {
    judgedSlotId = slotId;
    return true;
  }
}

const _mealId = 42;

Meal _buildDoneMeal() {
  final now = DateTime.now();
  return Meal()
    ..id = _mealId
    ..capturedAt = now
    ..source = MealSource.manual
    ..status = MealStatus.done
    ..kcalPoint = 500
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  Future<_FakeMealQueueNotifier> pumpConfirmScreen(
    WidgetTester tester, {
    Meal? meal,
    bool keepOnExit = false,
    PlanDoc? plan,
    bool deleted = false,
    bool planLoading = false,
  }) async {
    final fakeNotifier = _FakeMealQueueNotifier();
    final router = GoRouter(
      initialLocation: '/confirm',
      routes: [
        GoRoute(
          path: '/confirm',
          builder: (_, _) =>
              ConfirmMealScreen(mealId: _mealId, keepOnExit: keepOnExit),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('HOME')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mealByIdProvider(_mealId).overrideWith(
            (ref) => Stream.value(deleted ? null : meal ?? _buildDoneMeal()),
          ),
          if (planLoading)
            activePlanRecordProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
          mealQueueNotifierProvider.overrideWith(() => fakeNotifier),
          activePlanDocProvider.overrideWithValue(plan),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    // Not pumpAndSettle: the waiting state has an endless spinner.
    await tester.pump();
    await tester.pump();
    return fakeNotifier;
  }

  testWidgets(
    'tapping the close button deletes the meal via the notifier, then goes home',
    (tester) async {
      final fakeNotifier = await pumpConfirmScreen(tester);

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(find.text('HOME'), findsOneWidget);
      expect(fakeNotifier.deletedMealId, _mealId);
    },
  );

  testWidgets(
    'system back gesture deletes the meal via the notifier, then goes home',
    (tester) async {
      final fakeNotifier = await pumpConfirmScreen(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('HOME'), findsOneWidget);
      expect(fakeNotifier.deletedMealId, _mealId);
    },
  );

  testWidgets('while waiting, the user can leave without losing the meal', (
    tester,
  ) async {
    final fake = await pumpConfirmScreen(
      tester,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..status = MealStatus.queued,
    );
    expect(find.text('Salvar refeição'), findsNothing);

    await tester.tap(find.text('Continuar em segundo plano'));
    await tester.pumpAndSettle();

    expect(find.text('HOME'), findsOneWidget);
    expect(fake.deletedMealId, isNull);
  });

  testWidgets('opened from the list, leaving keeps the meal', (tester) async {
    final fake = await pumpConfirmScreen(tester, keepOnExit: true);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(fake.deletedMealId, isNull);
  });

  testWidgets('a failed meal offers a retry', (tester) async {
    final fake = await pumpConfirmScreen(
      tester,
      meal: _buildDoneMeal()
        ..userNote = 'pizza'
        ..source = MealSource.aiPhoto
        ..status = MealStatus.error,
    );
    await tester.tap(find.text('Tentar novamente'));
    expect(fake.retriedMealId, _mealId);
  });

  testWidgets('a deleted meal offers only to leave', (tester) async {
    await pumpConfirmScreen(tester, deleted: true);
    expect(find.text('Refeição não encontrada.'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.text('Voltar'));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('a failed meal with nothing to analyze offers no retry', (
    tester,
  ) async {
    await pumpConfirmScreen(
      tester,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..status = MealStatus.error,
    );
    expect(find.textContaining('Não há o que analisar'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing);
  });

  testWidgets('while the plan loads, a suggestion is not called stale', (
    tester,
  ) async {
    await pumpConfirmScreen(
      tester,
      planLoading: true,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..status = MealStatus.provisional
        ..planSelectionJson = '{}',
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Estimar refeição'), findsNothing);
  });

  testWidgets('a plan suggestion shows portions and records in one tap', (
    tester,
  ) async {
    final plan = parsePlanJson(
      File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
    ).doc!;
    final fake = await pumpConfirmScreen(
      tester,
      plan: plan,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..status = MealStatus.provisional
        ..planRef = plan.ref
        ..planSlotId = 'jantar'
        ..planVariantId = 'prato'
        ..planSelectionJson = '{"carne":["frango"],"salada":[]}',
    );
    expect(find.text('120 g'), findsOneWidget);
    expect(find.textContaining('Não identifiquei: Salada'), findsOneWidget);

    await tester.ensureVisible(find.text('Foi isso, registrar'));
    await tester.tap(find.text('Foi isso, registrar'));
    await tester.pumpAndSettle();

    expect(fake.confirmed?.$1, 'jantar');
    expect(fake.confirmed?.$2, {
      'carne': ['frango'],
      'salada': <String>[],
    });
    expect(find.text('HOME'), findsOneWidget);
  });

  Future<_FakeMealQueueNotifier> pumpSuggestion(
    WidgetTester tester,
    PlanDetail detail, {
    bool refining = false,
  }) async {
    final plan = parsePlanJson(
      File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
    ).doc!;
    final fake = await pumpConfirmScreen(
      tester,
      plan: plan,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..status = MealStatus.provisional
        ..planRef = plan.ref
        ..planSlotId = 'jantar'
        ..planVariantId = 'prato'
        ..planSelectionJson = '{"carne":["frango"],"salada":[]}'
        ..planDetailJson = detail.encode()
        ..planRefining = refining ? true : null
        ..kcalMin = 400
        ..kcalMax = 650,
    );
    fake.stored = detail;
    return fake;
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a suggestion of the wrong slot can be moved', (tester) async {
    final fake = await pumpSuggestion(tester, PlanDetail.empty);
    await tapVisible(tester, find.text('É outra refeição'));

    expect(find.text('Qual refeição foi?'), findsOneWidget);
    // The slot it already is is not offered.
    expect(find.byType(ListTile), findsOneWidget);
    await tapVisible(tester, find.text('Café da manhã'));
    expect(fake.judgedSlotId, 'cafe');
  });

  testWidgets('an estimate can be turned into a plan meal', (tester) async {
    final fake = await pumpConfirmScreen(
      tester,
      plan: parsePlanJson(
        File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
      ).doc!,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..userNote = 'pão com ovo',
    );
    await tapVisible(tester, find.text('É uma refeição do plano'));
    await tapVisible(tester, find.text('Café da manhã'));
    expect(fake.judgedSlotId, 'cafe');
  });

  testWidgets('nothing recognized cannot be recorded as is', (tester) async {
    final plan = parsePlanJson(
      File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
    ).doc!;
    await pumpConfirmScreen(
      tester,
      plan: plan,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..status = MealStatus.provisional
        ..planRef = plan.ref
        ..planSlotId = 'jantar'
        ..planVariantId = 'prato'
        ..planSelectionJson = '{"carne":[],"salada":[]}',
    );
    expect(find.text('Não reconheci os alimentos'), findsOneWidget);
    final button = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Foi isso, registrar'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('a portion chip applies in one tap', (tester) async {
    final fake = await pumpSuggestion(
      tester,
      const PlanDetail(
        portions: {'carne': PlanPortion(basis: PortionBasis.photo)},
      ),
    );
    expect(find.text('Porção estimada pela descrição'), findsOneWidget);
    expect(find.text('entre 400 e 650 kcal'), findsOneWidget);
    expect(find.text('Parece o seu plano'), findsOneWidget);

    await tapVisible(tester, find.text('Menos'));

    final portion = fake.detailChanges.single.portions['carne']!;
    expect(
      (portion.level, portion.basis),
      (PortionLevel.less, PortionBasis.stated),
    );
  });

  testWidgets('the weighed dialog validates and saves grams', (tester) async {
    final fake = await pumpSuggestion(tester, PlanDetail.empty);
    await tapVisible(tester, find.text('Pesei'));
    final field = find.byKey(const Key('weighed-grams-field'));
    expect(tester.widget<TextField>(field).controller!.text, '120');

    await tester.enterText(field, '0');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Use um valor'), findsOneWidget);
    expect(fake.detailChanges, isEmpty);

    await tester.enterText(field, '150');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(fake.detailChanges.single.portions['carne']!.grams, 150);
  });

  testWidgets('extras are listed and can be removed', (tester) async {
    final fake = await pumpSuggestion(
      tester,
      const PlanDetail(
        extras: [
          PlanExtra(
            name: 'Bolo',
            grams: 60,
            kcalMin: 160,
            kcalMax: 280,
            kcalPoint: 200,
          ),
        ],
      ),
    );
    expect(find.text('Quase tudo do seu plano'), findsOneWidget);
    expect(find.text('~60 g · 160–280 kcal'), findsOneWidget);

    await tapVisible(tester, find.byTooltip('Remover Bolo'));
    expect(fake.detailChanges.single.extras, isEmpty);
  });

  testWidgets('says what is still being checked, or could not be', (
    tester,
  ) async {
    await pumpSuggestion(
      tester,
      const PlanDetail(offPlan: true),
      refining: true,
    );
    expect(
      find.text('Conferindo porções e itens fora do plano…'),
      findsOneWidget,
    );
    expect(find.text('Foi isso, registrar'), findsOneWidget);
  });

  testWidgets('an unresolved off-plan item is mentioned', (tester) async {
    await pumpSuggestion(tester, const PlanDetail(offPlan: true));
    expect(
      find.text(
        'Há algo fora do plano que não consegui estimar. Não entrou no total.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('renders per-component macros for AI meals', (tester) async {
    await pumpConfirmScreen(
      tester,
      meal: _buildDoneMeal()
        ..source = MealSource.aiPhoto
        ..kcalPoint = 550
        ..kcalMin = 490
        ..kcalMax = 610
        ..proteinPoint = 42
        ..carbPoint = 55
        ..fatPoint = 16
        ..aiConfidence = 'high'
        ..aiRawJson = jsonEncode({
          'meal_summary': 'Carne com arroz e feijão',
          'components': [
            {
              'name': 'Carne grelhada',
              'estimated_mass_g': 140,
              'kcal_point': 280,
              'protein_g': 34,
              'carbohydrates_g': 0,
              'fat_g': 14,
              'grupo_alimentar': 'proteina_animal',
            },
            {
              'name': 'Arroz e feijão',
              'estimated_mass_g': 220,
              'kcal_point': 270,
              'protein_g': 8,
              'carbohydrates_g': 55,
              'fat_g': 2,
              'grupo_alimentar': 'graos_cereais',
            },
          ],
        }),
    );

    expect(find.text('Carne grelhada'), findsOneWidget);
    expect(find.text('34g P'), findsOneWidget);
    expect(find.text('0g C'), findsOneWidget);
    expect(find.text('14g G'), findsOneWidget);
    expect(find.text('Arroz e feijão'), findsOneWidget);
    expect(find.text('8g P'), findsOneWidget);
    expect(find.text('55g C'), findsOneWidget);
    expect(find.text('2g G'), findsOneWidget);
  });
}
