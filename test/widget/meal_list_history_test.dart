import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/goals/providers/goal_provider.dart';
import 'package:gema/features/history/history_screen.dart';
import 'package:gema/features/home/widgets/meal_list_tile.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';

final _day = DateTime(2026, 12, 28);

Meal _meal(int id, MealStatus status) => Meal()
  ..id = id
  ..capturedAt = _day
  ..source = MealSource.aiPhoto
  ..status = status
  ..createdAt = _day
  ..updatedAt = _day;

void main() {
  testWidgets('the history count ignores failed meals', (tester) async {
    await initializeDateFormatting('pt_BR');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => _day),
          mealsForDayProvider(_day).overrideWith(
            (ref) => Stream.value([
              _meal(1, MealStatus.done),
              _meal(2, MealStatus.error),
            ]),
          ),
          activeGoalProvider.overrideWith((ref) => null),
        ],
        child: const MaterialApp(home: HistoryScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('1 refeições'), findsOneWidget);
  });

  testWidgets('tapping a meal to review without a router does not crash', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: MealListTile(meal: _meal(1, MealStatus.error), isDark: false),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(MealListTile));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
