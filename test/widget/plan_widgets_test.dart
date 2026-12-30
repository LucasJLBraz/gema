import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/screens/confirm_meal_screen.dart';
import 'package:gema/features/meals/widgets/meal_detail_sheet.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/models/meal_plan.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';
import 'package:gema/features/plan/screens/plan_screen.dart';
import 'package:gema/features/plan/widgets/import_plan_sheet.dart';
import 'package:gema/features/plan/widgets/plan_slot_sheet.dart';

import '../helpers/isar_test_helper.dart';

class _RecordingMealQueueNotifier extends MealQueueNotifier {
  MealSource? lastCreatedSource;
  String? lastPlanRef;
  String? lastPlanSlotId;
  bool? lastPlanFollowed;
  DateTime? lastCapturedAt;
  int? lastKcalPoint;
  final loggedSlots = <String>[];

  @override
  Future<int> logPlanMeal({
    required PlanDoc plan,
    required String slotId,
    required String variantId,
    required Map<String, List<String>> selection,
    required DateTime eatenAt,
    PlanDetail? detail,
  }) async {
    loggedSlots.add(slotId);
    return 88;
  }

  @override
  Future<List<Meal>> build() async => [];

  @override
  Future<int> createMeal({
    required MealSource source,
    String? photoPath,
    List<String> photoPaths = const [],
    String userNote = '',
    int kcalPoint = 0,
    int proteinPoint = 0,
    int carbPoint = 0,
    int fatPoint = 0,
    DateTime? capturedAt,
    String? planRef,
    String? planSlotId,
    bool? planFollowed,
  }) async {
    lastCreatedSource = source;
    lastPlanRef = planRef;
    lastPlanSlotId = planSlotId;
    lastPlanFollowed = planFollowed;
    lastCapturedAt = capturedAt;
    lastKcalPoint = kcalPoint;
    return 77;
  }

  @override
  Future<void> deleteMeal(int mealId) async {}
}

PlanDoc _sampleDoc() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return parsePlanJson(raw).doc!;
}

void main() {
  testWidgets('PlanSlotSheet switches variants and recalculates kcal live', (
    tester,
  ) async {
    final doc = _sampleDoc();
    final jantar = doc.slotById('jantar')!;
    final initialSelection = defaultSelectionForVariant(jantar.variants.first);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 18, 15)),
          mealQueueNotifierProvider.overrideWith(
            () => _RecordingMealQueueNotifier(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PlanSlotSheet(
              plan: doc,
              slot: jantar,
              initialSelection: initialSelection,
              alreadyLoggedToday: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Prato: Frango 120g (192 kcal) + Salada 80g (12 kcal) = ~204 kcal
    expect(find.text('~204'), findsOneWidget);
    expect(find.text('Prato'), findsOneWidget);
    expect(find.text('Lanche'), findsOneWidget);

    // Switch to Lanche: Pão 50g = ~150 kcal
    await tester.tap(find.text('Lanche'));
    await tester.pumpAndSettle();

    expect(find.text('~150'), findsOneWidget);
    expect(find.text('Pão francês'), findsOneWidget);
    expect(find.text('1 unidade (50 g)'), findsOneWidget);

    // Unchecking the only fixed item disables Registrar
    await tester.tap(find.text('Pão francês'));
    await tester.pumpAndSettle();
    expect(
      find.text('Selecione pelo menos um item para registrar.'),
      findsOneWidget,
    );
    final registerBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Registrar'),
    );
    expect(registerBtn.onPressed, isNull);
  });

  testWidgets('the sheet portion menu changes the range and drops extras', (
    tester,
  ) async {
    final doc = _sampleDoc();
    final jantar = doc.slotById('jantar')!;
    final meal = Meal()
      ..id = 5
      ..capturedAt = DateTime(2026, 12, 28, 18)
      ..source = MealSource.aiPhoto
      ..status = MealStatus.provisional
      ..planDetailJson = const PlanDetail(
        extras: [
          PlanExtra(name: 'Bolo', kcalMin: 160, kcalMax: 280, kcalPoint: 200),
        ],
      ).encode();
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 18, 15)),
          mealQueueNotifierProvider.overrideWith(
            () => _RecordingMealQueueNotifier(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PlanSlotSheet(
              plan: doc,
              slot: jantar,
              initialSelection: defaultSelectionForVariant(
                jantar.variants.first,
              ),
              alreadyLoggedToday: false,
              editing: meal,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Frango 192 + folhas 12 + bolo 200.
    expect(find.text('~404'), findsOneWidget);
    expect(find.text('Bolo'), findsOneWidget);

    await tester.tap(find.byTooltip('Remover Bolo'));
    await tester.pumpAndSettle();
    expect(find.text('~204'), findsOneWidget);

    await tester.tap(find.text('Porção: no plano').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    // 192 × 1.35 + 12, frango ±15% and folhas ±10%.
    expect(find.text('~271'), findsOneWidget);
    expect(find.text('Porção: mais'), findsOneWidget);
    expect(find.text('entre 231 e 311 kcal'), findsOneWidget);
  });

  testWidgets('swapping a food shows its effect and updates the meal', (
    tester,
  ) async {
    final doc = _sampleDoc();
    final cafe = doc.slotById('cafe')!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 8)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PlanSlotSheet(
              plan: doc,
              slot: cafe,
              initialSelection: defaultSelectionForVariant(cafe.variants.first),
              alreadyLoggedToday: false,
            ),
          ),
        ),
      ),
    );
    // Pão 150 + ovos 146. Alternatives stay closed until asked for.
    expect(find.text('~296'), findsOneWidget);
    expect(find.text('Frango'), findsNothing);

    await tester.tap(find.text('Ovos'));
    await tester.pumpAndSettle();
    expect(find.text('\u221298 kcal'), findsOneWidget);

    await tester.tap(find.text('Frango'));
    await tester.pumpAndSettle();
    expect(find.text('~198'), findsOneWidget);
    expect(find.text('Ovos'), findsNothing);

    await tester.tap(find.text('Frango'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Não comi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Não comi'));
    await tester.pumpAndSettle();
    expect(find.text('~150'), findsOneWidget);
  });

  testWidgets(
    'PlanSlotSheet "Comi outra coisa" -> Quick Add propagates planSlotId and planFollowed=false',
    (tester) async {
      final doc = _sampleDoc();
      final cafe = doc.slotById('cafe')!;
      final initialSelection = defaultSelectionForVariant(cafe.variants.first);
      final recorder = _RecordingMealQueueNotifier();
      final fixedNow = DateTime(2026, 12, 28, 8, 25);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => fixedNow),
            mealQueueNotifierProvider.overrideWith(() => recorder),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showPlanSlotSheet(
                    context,
                    plan: doc,
                    slot: cafe,
                    initialSelection: initialSelection,
                    alreadyLoggedToday: false,
                    returnTo: '/plan',
                  ),
                  child: const Text('Abrir slot'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir slot'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Comi outra coisa'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Comi outra coisa'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Digitar calorias'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Calorias (kcal)'),
        '420',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'O que você comeu?'),
        'Vitamina',
      );
      await tester.tap(find.text('Adicionar'));
      await tester.pumpAndSettle();

      expect(recorder.lastCreatedSource, MealSource.quickAdd);
      expect(recorder.lastPlanRef, 'exemplo@1');
      expect(recorder.lastPlanSlotId, 'cafe');
      expect(recorder.lastPlanFollowed, isFalse);
      expect(recorder.lastCapturedAt, fixedNow);
      expect(recorder.lastKcalPoint, 420);
    },
  );

  testWidgets('ConfirmMealScreen navigates to returnTo when provided', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 28, 9, 0);
    final doneMeal = Meal()
      ..id = 55
      ..capturedAt = now
      ..source = MealSource.manual
      ..status = MealStatus.done
      ..kcalPoint = 300
      ..createdAt = now
      ..updatedAt = now;

    final router = GoRouter(
      initialLocation: '/confirm?mealId=55&returnTo=%2Fplan',
      routes: [
        GoRoute(
          path: '/confirm',
          builder: (_, state) => ConfirmMealScreen(
            mealId: int.parse(state.uri.queryParameters['mealId']!),
            returnTo: state.uri.queryParameters['returnTo'],
          ),
        ),
        GoRoute(
          path: '/plan',
          builder: (_, _) => const Scaffold(body: Text('PLAN_ROUTE')),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('HOME_ROUTE')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mealByIdProvider(55).overrideWith((ref) => Stream.value(doneMeal)),
          mealQueueNotifierProvider.overrideWith(
            () => _RecordingMealQueueNotifier(),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Salvar refeição'));
    await tester.pumpAndSettle();

    expect(find.text('PLAN_ROUTE'), findsOneWidget);
  });

  testWidgets('PlanScreen shows empty state without active plan', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activePlanRecordProvider.overrideWith((ref) => Stream.value(null)),
          activeGoalProvider.overrideWith((ref) async => null),
          todayMealsProvider.overrideWith((ref) => Stream.value(<Meal>[])),
          planHistoricalMealsProvider.overrideWith(
            (ref) => Stream.value(<Meal>[]),
          ),
        ],
        child: const MaterialApp(home: PlanScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Importar plano'), findsOneWidget);
  });

  testWidgets('PlanScreen shows Hoje and Orientações tabs with active plan', (
    tester,
  ) async {
    final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
    final record = MealPlan()
      ..id = 1
      ..planId = 'exemplo'
      ..revision = 1
      ..name = 'Plano de exemplo'
      ..schemaVersion = 1
      ..sourceJson = raw
      ..importedAt = DateTime(2026, 12, 28, 7, 0)
      ..isActive = true;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 28, 8, 15)),
          activePlanRecordProvider.overrideWith((ref) => Stream.value(record)),
          activeGoalProvider.overrideWith((ref) async => null),
          todayMealsProvider.overrideWith((ref) => Stream.value(<Meal>[])),
          planHistoricalMealsProvider.overrideWith(
            (ref) => Stream.value(<Meal>[]),
          ),
        ],
        child: const MaterialApp(home: PlanScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 de 2 registradas'), findsOneWidget);
    expect(find.text('Café da manhã'), findsOneWidget);
    expect(find.text('Jantar'), findsOneWidget);

    await tester.tap(find.text('Orientações'));
    await tester.pumpAndSettle();

    expect(find.text('Plano de exemplo'), findsOneWidget);
    expect(find.text('Revisão 1'), findsOneWidget);
    expect(find.text('Água'), findsOneWidget);
    expect(find.textContaining('Beber ao longo do dia.'), findsOneWidget);
  });

  group('PlanScreen opened from a reminder', () {
    Future<_RecordingMealQueueNotifier> pump(
      WidgetTester tester, {
      required String location,
      List<Meal> today = const [],
      DateTime? now,
    }) async {
      final recorder = _RecordingMealQueueNotifier();
      final record = MealPlan()
        ..id = 1
        ..planId = 'exemplo'
        ..revision = 1
        ..name = 'Plano de exemplo'
        ..schemaVersion = 1
        ..sourceJson = File(
          'test/fixtures/meal_plan_sample.json',
        ).readAsStringSync()
        ..importedAt = DateTime(2026, 12, 28, 7)
        ..isActive = true;
      final router = GoRouter(
        initialLocation: location,
        routes: [
          GoRoute(
            path: '/plan',
            builder: (_, state) => PlanScreen(
              initialSlotId: state.uri.queryParameters['slot'],
              ateOn: state.uri.queryParameters['ate'],
            ),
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
            clockProvider.overrideWithValue(
              () => now ?? DateTime(2026, 12, 28, 8, 5),
            ),
            mealQueueNotifierProvider.overrideWith(() => recorder),
            activePlanRecordProvider.overrideWith(
              (ref) => Stream.value(record),
            ),
            activeGoalProvider.overrideWith((ref) async => null),
            todayMealsProvider.overrideWith((ref) => Stream.value(today)),
            planHistoricalMealsProvider.overrideWith(
              (ref) => Stream.value(<Meal>[]),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      return recorder;
    }

    testWidgets('a meal logged after its window starts at its own time', (
      tester,
    ) async {
      await pump(
        tester,
        location: '/plan?slot=cafe',
        now: DateTime(2026, 12, 28, 21, 40),
      );
      expect(find.text('21:40'), findsNothing);
      expect(
        find.widgetWithText(TextButton, _sampleDoc().slotById('cafe')!.time),
        findsOneWidget,
      );
    });

    testWidgets('"Comi" records once and lands on Home with undo', (
      tester,
    ) async {
      final recorder = await pump(
        tester,
        location: '/plan?slot=cafe&ate=2026-12-28',
      );
      expect(recorder.loggedSlots, ['cafe']);
      expect(find.text('HOME'), findsOneWidget);
      expect(find.text('Desfazer'), findsOneWidget);
    });

    testWidgets('"Comi" from another day only opens the meal', (tester) async {
      final recorder = await pump(
        tester,
        location: '/plan?slot=cafe&ate=2026-12-27',
      );
      expect(recorder.loggedSlots, isEmpty);
      expect(find.byType(PlanSlotSheet), findsOneWidget);
    });

    testWidgets('"Comi" does not record a meal twice', (tester) async {
      final now = DateTime(2026, 12, 28, 8);
      final recorder = await pump(
        tester,
        location: '/plan?slot=cafe&ate=2026-12-28',
        today: [
          Meal()
            ..capturedAt = now
            ..source = MealSource.plan
            ..status = MealStatus.done
            ..planSlotId = 'cafe'
            ..createdAt = now
            ..updatedAt = now,
        ],
      );
      expect(recorder.loggedSlots, isEmpty);
      expect(find.byType(PlanSlotSheet), findsOneWidget);
    });

    testWidgets('the reminder itself opens the meal, ready to register', (
      tester,
    ) async {
      await pump(tester, location: '/plan?slot=cafe');
      // Hit-testable without scrolling.
      expect(find.text('Registrar').hitTestable(), findsOneWidget);
    });
  });

  testWidgets(
    'ImportPlanSheet lists validation errors without saving and previews valid JSON',
    (tester) async {
      final validRaw = File(
        'test/fixtures/meal_plan_sample.json',
      ).readAsStringSync();
      var clipboardPayload = '{"format": "errado", "schema_version": 9}';

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: ImportPlanSheet(
                readClipboard: () async => clipboardPayload,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Colar JSON'));
      await tester.pumpAndSettle();

      expect(find.textContaining('atualize o app'), findsOneWidget);
      expect(find.text('Ativar plano'), findsNothing);

      clipboardPayload = validRaw;
      await tester.tap(find.text('Colar JSON'));
      await tester.pumpAndSettle();

      expect(find.text('Plano de exemplo'), findsOneWidget);
      expect(find.text('Rev. 1'), findsOneWidget);
      expect(find.text('2 refeições · 6 opções'), findsOneWidget);
      expect(find.text('Ativar plano'), findsOneWidget);
    },
  );

  group('MealDetailSheet with Isar-linked MealSource.plan', () {
    late Directory tempDir;

    setUpAll(() async {
      await ensureIsarCoreInitialized();
    });

    setUp(() async {
      tempDir = await openTestIsar(prefix: 'gema_meal_detail_plan_test_');
    });

    tearDown(() async {
      await closeTestIsar(tempDir);
    });

    testWidgets(
      'shows Plano chip (never Baixa confiança), ~ kcal, oil note, and linked components',
      (tester) async {
        final savedMeal = (await tester.runAsync(() async {
          final container = ProviderContainer();
          try {
            final doc = _sampleDoc();
            final mealId = await container
                .read(mealQueueNotifierProvider.notifier)
                .logPlanMeal(
                  plan: doc,
                  slotId: 'cafe',
                  variantId: 'padrao',
                  selection: const {
                    'carbo': ['pao'],
                    'proteina': ['ovos'],
                  },
                  eatenAt: DateTime(2026, 12, 28, 8, 10),
                );
            return await db.isar.meals.get(mealId);
          } finally {
            container.dispose();
          }
        }))!;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activePlanRecordProvider.overrideWith(
                (ref) => Stream.value(null),
              ),
              // A live Isar watch hangs inside testWidgets.
              mealByIdProvider(
                savedMeal.id,
              ).overrideWith((ref) => Stream.value(savedMeal)),
            ],
            child: MaterialApp(
              home: Scaffold(body: MealDetailSheet(meal: savedMeal)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('📋 Plano'), findsOneWidget);
        expect(find.textContaining('Baixa confiança'), findsNothing);
        expect(find.text('~296'), findsOneWidget);
        expect(
          find.textContaining('Óleo de preparo e temperos'),
          findsOneWidget,
        );
        expect(find.text('Pão francês'), findsOneWidget);
        expect(find.text('Ovo'), findsOneWidget);
      },
    );
  });
}
