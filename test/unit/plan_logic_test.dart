import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/plan/logic/plan_logic.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/models/meal_plan.dart';

PlanDoc _loadFixtureDoc() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return parsePlanJson(raw).doc!;
}

Meal _planMeal({
  required int id,
  required DateTime capturedAt,
  required String slotId,
  required String variantId,
  required Map<String, List<String>> selection,
  bool planFollowed = true,
  MealStatus status = MealStatus.done,
}) {
  return Meal()
    ..id = id
    ..capturedAt = capturedAt
    ..source = planFollowed ? MealSource.plan : MealSource.quickAdd
    ..status = status
    ..planRef = 'exemplo@1'
    ..planSlotId = slotId
    ..planVariantId = variantId
    ..planSelectionJson = jsonEncode(selection)
    ..planFollowed = planFollowed
    ..createdAt = capturedAt
    ..updatedAt = capturedAt;
}

void main() {
  group('computeSelectionTotals', () {
    test('computes kcal and macros accurately for the fixture', () {
      final doc = _loadFixtureDoc();
      final cafe = doc.slotById('cafe')!;
      final variant = cafe.variants.first;

      final totals = computeSelectionTotals(
        plan: doc,
        variant: variant,
        selection: const {
          'carbo': ['pao'],
          'proteina': ['ovos'],
        },
      );

      // Pao 50g: 150 kcal, 4P, 29C, 1.5F
      // Ovo 100g: 146 kcal, 13P, 1C, 10F
      // Sum: 296 kcal, 17P, 30C, 11.5F -> 12F
      expect(
        totals,
        const PlanTotals(kcal: 296, protein: 17, carb: 30, fat: 12),
      );
    });

    test('sums in double and rounds only at the end', () {
      const plan = PlanDoc(
        format: 'gema.meal_plan',
        schemaVersion: 1,
        planId: 'round_test',
        revision: 1,
        name: 'Rounding',
        foods: {
          'a': PlanFood(
            id: 'a',
            name: 'Item A',
            foodGroup: 'outro',
            prep: 'cru',
            per100g: PlanMacrosPer100g(
              kcal: 104,
              proteinG: 4,
              carbG: 4,
              fatG: 4,
            ),
            source: 'test',
            purchase: PlanPurchase(aisle: 'outros', rawFactor: 1),
          ),
        },
        slots: [
          PlanSlot(
            id: 's1',
            label: 'S1',
            time: '08:00',
            timeMinutes: 480,
            emoji: '🍽️',
            notes: [],
            variants: [
              PlanVariant(
                id: 'v1',
                label: 'V1',
                groups: [
                  PlanGroup(
                    id: 'g1',
                    label: 'G1',
                    min: 1,
                    max: 1,
                    defaultOptionIds: ['o1'],
                    options: [
                      PlanOption(
                        id: 'o1',
                        label: 'O1',
                        measure: '10 g',
                        items: [PlanOptionItem(foodId: 'a', grams: 10)],
                      ),
                    ],
                  ),
                  PlanGroup(
                    id: 'g2',
                    label: 'G2',
                    min: 1,
                    max: 1,
                    defaultOptionIds: ['o2'],
                    options: [
                      PlanOption(
                        id: 'o2',
                        label: 'O2',
                        measure: '10 g',
                        items: [PlanOptionItem(foodId: 'a', grams: 10)],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
        guidelines: [],
      );

      // Each item: kcal=10.4, P=0.4, C=0.4, F=0.4
      // Rounding each first would give 10+10=20 kcal and 0+0=0 macros.
      // Summing in double then rounding gives 20.8 -> 21 kcal, 0.8 -> 1 each.
      final totals = computeSelectionTotals(
        plan: plan,
        variant: plan.slots.first.variants.first,
        selection: const {
          'g1': ['o1'],
          'g2': ['o2'],
        },
      );

      expect(totals, const PlanTotals(kcal: 21, protein: 1, carb: 1, fat: 1));
    });
  });

  group('computeSlotStatus and pickHomeHighlightSlot', () {
    test('respects [-30 min, next - 30 min) windows and midnight rollover', () {
      final doc = _loadFixtureDoc();
      // Slots: cafe 08:00, jantar 18:00
      // cafe window: [07:30, 17:30)
      // jantar window: [17:30, 24:00)

      // 07:29:59 -> both upcoming
      final beforeCafe = DateTime(2026, 12, 28, 7, 29, 59);
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 0,
          now: beforeCafe,
          isLogged: false,
        ),
        PlanSlotStatus.upcoming,
      );
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 1,
          now: beforeCafe,
          isLogged: false,
        ),
        PlanSlotStatus.upcoming,
      );

      // 07:30:00 -> cafe now, jantar upcoming
      final cafeStart = DateTime(2026, 12, 28, 7, 30, 0);
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 0,
          now: cafeStart,
          isLogged: false,
        ),
        PlanSlotStatus.now,
      );

      // 17:29:59 -> cafe still now, jantar still upcoming
      final cafeEndMinus1s = DateTime(2026, 12, 28, 17, 29, 59);
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 0,
          now: cafeEndMinus1s,
          isLogged: false,
        ),
        PlanSlotStatus.now,
      );
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 1,
          now: cafeEndMinus1s,
          isLogged: false,
        ),
        PlanSlotStatus.upcoming,
      );

      // 17:30:00 -> cafe unlogged, jantar now
      final jantarStart = DateTime(2026, 12, 28, 17, 30, 0);
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 0,
          now: jantarStart,
          isLogged: false,
        ),
        PlanSlotStatus.unlogged,
      );
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 1,
          now: jantarStart,
          isLogged: false,
        ),
        PlanSlotStatus.now,
      );

      // 23:59:59 -> jantar still now
      final beforeMidnight = DateTime(2026, 12, 28, 23, 59, 59);
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 1,
          now: beforeMidnight,
          isLogged: false,
        ),
        PlanSlotStatus.now,
      );

      // 00:00:00 next day -> fresh day, both upcoming
      final nextDayMidnight = DateTime(2026, 12, 29, 0, 0, 0);
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 0,
          now: nextDayMidnight,
          isLogged: false,
        ),
        PlanSlotStatus.upcoming,
      );
      expect(
        computeSlotStatus(
          slots: doc.slots,
          slotIndex: 1,
          now: nextDayMidnight,
          isLogged: false,
        ),
        PlanSlotStatus.upcoming,
      );
    });

    test('returns null highlight when all slots are logged', () {
      final doc = _loadFixtureDoc();
      final now = DateTime(2026, 12, 28, 10, 0);
      final todayMeals = [
        _planMeal(
          id: 1,
          capturedAt: DateTime(2026, 12, 28, 8, 5),
          slotId: 'cafe',
          variantId: 'padrao',
          selection: const {
            'carbo': ['pao'],
            'proteina': ['ovos'],
          },
        ),
        _planMeal(
          id: 2,
          capturedAt: DateTime(2026, 12, 28, 18, 10),
          slotId: 'jantar',
          variantId: 'prato',
          selection: const {
            'carne': ['frango'],
            'salada': ['salada'],
          },
        ),
      ];

      final resolved = resolveDaySlots(
        plan: doc,
        now: now,
        todayMeals: todayMeals,
        historicalMeals: todayMeals,
      );

      expect(resolved.every((s) => s.status == PlanSlotStatus.logged), isTrue);
      expect(pickHomeHighlightSlot(resolved), isNull);
    });

    test('picks upcoming slot when current slot is already logged', () {
      final doc = _loadFixtureDoc();
      final now = DateTime(2026, 12, 28, 9, 0);
      final todayMeals = [
        _planMeal(
          id: 1,
          capturedAt: DateTime(2026, 12, 28, 8, 5),
          slotId: 'cafe',
          variantId: 'padrao',
          selection: const {
            'carbo': ['pao'],
            'proteina': ['ovos'],
          },
        ),
      ];

      final resolved = resolveDaySlots(
        plan: doc,
        now: now,
        todayMeals: todayMeals,
        historicalMeals: todayMeals,
      );

      final highlight = pickHomeHighlightSlot(resolved);
      expect(highlight?.slot.id, 'jantar');
      expect(highlight?.status, PlanSlotStatus.upcoming);
    });
  });

  group('resolveInitialSelection', () {
    test(
      'uses most recent planFollowed==true ordered by capturedAt DESC, id DESC',
      () {
        final doc = _loadFixtureDoc();
        final cafe = doc.slotById('cafe')!;
        final sameTime = DateTime(2026, 12, 27, 8, 0);

        final resolved = resolveInitialSelection(
          slot: cafe,
          historicalMeals: [
            _planMeal(
              id: 10,
              capturedAt: sameTime,
              slotId: 'cafe',
              variantId: 'padrao',
              selection: const {
                'carbo': ['pao'],
                'proteina': ['ovos'],
              },
            ),
            _planMeal(
              id: 11,
              capturedAt: sameTime,
              slotId: 'cafe',
              variantId: 'padrao',
              selection: const {
                'carbo': ['pao'],
                'proteina': ['frango'],
              },
            ),
            // Newer meal but planFollowed == false -> must be ignored
            _planMeal(
              id: 12,
              capturedAt: DateTime(2026, 12, 28, 8, 0),
              slotId: 'cafe',
              variantId: 'padrao',
              selection: const {
                'carbo': ['pao'],
                'proteina': ['ovos'],
              },
              planFollowed: false,
            ),
          ],
        );

        expect(resolved.variantId, 'padrao');
        expect(resolved.groups['proteina'], ['frango']);
      },
    );

    test('falls back to default only for a group whose option was removed', () {
      final doc = _loadFixtureDoc();
      final cafe = doc.slotById('cafe')!;

      final resolved = resolveInitialSelection(
        slot: cafe,
        historicalMeals: [
          _planMeal(
            id: 20,
            capturedAt: DateTime(2026, 12, 27, 8, 0),
            slotId: 'cafe',
            variantId: 'padrao',
            selection: const {
              'carbo': ['tapioca_removida'],
              'proteina': ['frango'],
            },
          ),
        ],
      );

      // Removed option in carbo reverts to JSON default ['pao'],
      // while valid choice ['frango'] in proteina is preserved.
      expect(resolved.groups['carbo'], ['pao']);
      expect(resolved.groups['proteina'], ['frango']);
    });

    test(
      'falls back to default when a min:1 group was previously saved empty []',
      () {
        final doc = _loadFixtureDoc();
        final cafe = doc.slotById('cafe')!;

        final resolved = resolveInitialSelection(
          slot: cafe,
          historicalMeals: [
            _planMeal(
              id: 21,
              capturedAt: DateTime(2026, 12, 27, 8, 0),
              slotId: 'cafe',
              variantId: 'padrao',
              selection: const {
                'carbo': [],
                'proteina': ['frango'],
              },
            ),
          ],
        );

        // carbo has min: 1 so empty [] reverts to default ['pao']
        expect(resolved.groups['carbo'], ['pao']);
        expect(resolved.groups['proteina'], ['frango']);
      },
    );
  });

  group('applySlotTimes', () {
    test('returns the same plan when there is nothing to apply', () {
      final plan = _loadFixtureDoc();
      expect(identical(applySlotTimes(plan, const {}), plan), isTrue);
      expect(
        identical(applySlotTimes(plan, const {'nope': 600}), plan),
        isTrue,
      );
      expect(
        identical(applySlotTimes(plan, const {'cafe': 480}), plan),
        isTrue,
      );
    });

    test('swaps time and timeMinutes and keeps everything else', () {
      final plan = _loadFixtureDoc();
      final result = applySlotTimes(plan, const {'cafe': 9 * 60 + 5});
      final cafe = result.slotById('cafe')!;
      expect(cafe.time, '09:05');
      expect(cafe.timeMinutes, 545);
      expect(cafe.hour, 9);
      expect(cafe.minute, 5);
      expect(cafe.variants, same(plan.slotById('cafe')!.variants));
      expect(result.ref, plan.ref);
      expect(result.foods, same(plan.foods));
      // The original document stays intact.
      expect(plan.slotById('cafe')!.time, '08:00');
    });

    test('reorders by time and keeps equal times in plan order', () {
      final plan = _loadFixtureDoc();
      final moved = applySlotTimes(plan, const {'cafe': 19 * 60});
      expect(moved.slots.map((s) => s.id), ['jantar', 'cafe']);

      final tied = applySlotTimes(plan, const {'cafe': 18 * 60});
      expect(tied.slots.map((s) => s.id), ['cafe', 'jantar']);
    });

    test('ignores minutes outside the day', () {
      final plan = _loadFixtureDoc();
      final result = applySlotTimes(plan, const {'cafe': -1, 'jantar': 1440});
      expect(identical(result, plan), isTrue);
    });
  });
}
