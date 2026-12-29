import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/analytics/analytics_screen.dart';
import 'package:gema/features/weight/models/weight_entry.dart';
import 'package:gema/features/weight/providers/weight_provider.dart';
import 'package:gema/features/weight/widgets/log_weight_dialog.dart';
import 'package:gema/features/weight/widgets/morning_weight_card.dart';

WeightEntry _entry(int day, {double? watch, double? scale}) => WeightEntry()
  ..measuredOn = DateTime(2026, 12, day)
  ..weightKg = 80
  ..bodyFatWatchPct = watch
  ..bodyFatScalePct = scale;

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required List<WeightEntry> entries,
  DateTime Function()? clock,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(
          clock ?? () => DateTime(2026, 12, 28, 8),
        ),
        weightHistoryProvider.overrideWith((ref) async => entries),
        smoothedWeightsProvider.overrideWith(
          (ref) async => [for (final e in entries) (e.measuredOn, e.weightKg)],
        ),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  group('LogWeightDialog', () {
    testWidgets('shows mean and difference while typing', (tester) async {
      await _pump(tester, const LogWeightDialog(), entries: []);

      await tester.enterText(_field('Gordura no relógio (%)'), '22,3');
      await tester.enterText(_field('Gordura na balança (%)'), '20.5');
      await tester.pump();

      expect(find.text('Média 21,4% · diferença 1,8 p.p.'), findsOneWidget);
    });

    testWidgets('explains the correction of a single reading', (tester) async {
      await _pump(
        tester,
        const LogWeightDialog(),
        entries: [for (var d = 1; d <= 5; d++) _entry(d, watch: 22, scale: 20)],
      );

      await tester.enterText(_field('Gordura na balança (%)'), '20');
      await tester.pump();

      expect(find.textContaining('Será salvo 21,0%'), findsOneWidget);
    });

    testWidgets('shows nothing for a single reading without bias', (
      tester,
    ) async {
      await _pump(tester, const LogWeightDialog(), entries: []);

      await tester.enterText(_field('Gordura na balança (%)'), '20');
      await tester.pump();

      expect(find.textContaining('Será salvo'), findsNothing);
      expect(find.textContaining('Média'), findsNothing);
    });

    testWidgets("prefills from today's entry", (tester) async {
      await _pump(
        tester,
        const LogWeightDialog(),
        entries: [_entry(28, watch: 22.5, scale: 20)],
      );

      expect(find.text('80,0'), findsOneWidget);
      expect(find.text('22,5'), findsOneWidget);
      expect(find.text('20,0'), findsOneWidget);
    });
  });

  group('MorningWeightCard', () {
    testWidgets('visible in the morning with last weight', (tester) async {
      await _pump(tester, const MorningWeightCard(), entries: [_entry(27)]);

      expect(find.text('Peso de hoje'), findsOneWidget);
      expect(find.text('Último: 80,0 kg · ontem'), findsOneWidget);
    });

    testWidgets('hidden in the afternoon', (tester) async {
      await _pump(
        tester,
        const MorningWeightCard(),
        entries: [],
        clock: () => DateTime(2026, 12, 28, 12),
      );

      expect(find.text('Peso de hoje'), findsNothing);
    });

    testWidgets('hidden when already weighed today', (tester) async {
      await _pump(tester, const MorningWeightCard(), entries: [_entry(28)]);

      expect(find.text('Peso de hoje'), findsNothing);
    });

    testWidgets('dismissed until tomorrow', (tester) async {
      await _pump(tester, const MorningWeightCard(), entries: []);

      await tester.tap(find.text('Agora não'));
      await tester.pump();

      expect(find.text('Peso de hoje'), findsNothing);
    });

    testWidgets('appears on a same-day resume into the window', (tester) async {
      var now = DateTime(2026, 12, 28, 1);
      await _pump(
        tester,
        const MorningWeightCard(),
        entries: [],
        clock: () => now,
      );
      expect(find.text('Peso de hoje'), findsNothing);

      now = DateTime(2026, 12, 28, 7);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();

      expect(find.text('Peso de hoje'), findsOneWidget);
      // Cancels the midnight rollover timer of currentDayProvider.
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('BodyFatSection', () {
    testWidgets('hidden without body fat', (tester) async {
      await _pump(tester, const BodyFatSection(), entries: [_entry(28)]);

      expect(find.text('GORDURA CORPORAL'), findsNothing);
    });

    testWidgets('shows value, masses and device bias', (tester) async {
      await _pump(
        tester,
        const SingleChildScrollView(child: BodyFatSection()),
        entries: [for (var d = 1; d <= 5; d++) _entry(d, watch: 21, scale: 19)],
      );

      expect(find.text('20,0%'), findsOneWidget);
      expect(
        find.text('Massa gorda 16,0 kg · massa magra 64,0 kg'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Relógio marca 2,0 p.p. a mais que a balança (± 0,0, 5 medições)',
        ),
        findsOneWidget,
      );
    });
  });
}
