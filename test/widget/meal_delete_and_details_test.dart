import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;

import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/home/widgets/meal_list_tile.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/widgets/meal_detail_sheet.dart';
import 'package:gema/features/plan/providers/plan_provider.dart';

class _RecordingMealQueueNotifier extends MealQueueNotifier {
  final List<int> deletedIds = [];

  @override
  Future<List<Meal>> build() async => [];

  @override
  Future<void> deleteMeal(int mealId) async {
    deletedIds.add(mealId);
  }
}

final _fixedNow = DateTime(2026, 12, 30, 12, 30);

Meal _sampleMeal({
  int id = 7,
  List<String> photoPaths = const [],
  String? aiRawJson,
}) {
  return Meal()
    ..id = id
    ..capturedAt = _fixedNow
    ..photoPath = photoPaths.isNotEmpty ? photoPaths.first : null
    ..photoPaths = photoPaths
    ..userNote = 'Prato feito'
    ..source = MealSource.aiPhoto
    ..status = MealStatus.done
    ..kcalPoint = 650
    ..kcalMin = 580
    ..kcalMax = 720
    ..proteinPoint = 45
    ..carbPoint = 72
    ..fatPoint = 18
    ..aiConfidence = 'high'
    ..aiEmoji = '🍛'
    ..aiRawJson = aiRawJson
    ..createdAt = _fixedNow
    ..updatedAt = _fixedNow;
}

String _writeTempJpeg(Directory dir, String name) {
  final image = img.Image(width: 8, height: 8);
  img.fill(image, color: img.ColorRgb8(240, 160, 40));
  final path = '${dir.path}/$name';
  File(path).writeAsBytesSync(img.encodeJpg(image));
  return path;
}

void main() {
  Future<(_RecordingMealQueueNotifier, GoRouter)> pumpInShellRoute(
    WidgetTester tester,
    Meal meal,
  ) async {
    final notifier = _RecordingMealQueueNotifier();
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        ShellRoute(
          builder: (_, _, child) => Scaffold(body: child),
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, _) => Scaffold(
                body: ListView(
                  children: [
                    const Text('HOME_SHELL_ANCHOR'),
                    MealListTile(meal: meal, isDark: false),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => _fixedNow),
          activePlanRecordProvider.overrideWith((ref) => Stream.value(null)),
          mealQueueNotifierProvider.overrideWith(() => notifier),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return (notifier, router);
  }

  group('Delete meal inside ShellRoute', () {
    testWidgets(
      'swipe-to-delete confirm deletes meal without popping the shell route',
      (tester) async {
        final (notifier, _) = await pumpInShellRoute(tester, _sampleMeal());

        await tester.drag(find.byType(MealListTile), const Offset(-400, 0));
        await tester.pumpAndSettle();

        expect(find.text('Excluir refeição?'), findsOneWidget);

        await tester.tap(find.text('Excluir'));
        await tester.pumpAndSettle();

        expect(find.text('Excluir refeição?'), findsNothing);
        expect(find.text('HOME_SHELL_ANCHOR'), findsOneWidget);
        expect(notifier.deletedIds, [7]);
      },
    );

    testWidgets('swipe-to-delete cancel closes dialog and keeps meal', (
      tester,
    ) async {
      final (notifier, _) = await pumpInShellRoute(tester, _sampleMeal());

      await tester.drag(find.byType(MealListTile), const Offset(-400, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(find.text('Excluir refeição?'), findsNothing);
      expect(find.text('HOME_SHELL_ANCHOR'), findsOneWidget);
      expect(find.byType(MealListTile), findsOneWidget);
      expect(notifier.deletedIds, isEmpty);
    });

    testWidgets(
      'MealDetailSheet delete confirm closes dialog, closes sheet, and deletes meal',
      (tester) async {
        final (notifier, _) = await pumpInShellRoute(tester, _sampleMeal());

        await tester.tap(find.byType(MealListTile));
        await tester.pumpAndSettle();

        expect(find.byType(MealDetailSheet), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Excluir refeição'),
          200,
          scrollable: find.descendant(
            of: find.byType(MealDetailSheet),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.tap(find.text('Excluir refeição'));
        await tester.pumpAndSettle();

        expect(find.text('Excluir refeição?'), findsOneWidget);

        await tester.tap(find.text('Excluir'));
        await tester.pumpAndSettle();

        expect(find.text('Excluir refeição?'), findsNothing);
        expect(find.byType(MealDetailSheet), findsNothing);
        expect(find.text('HOME_SHELL_ANCHOR'), findsOneWidget);
        expect(notifier.deletedIds, [7]);
      },
    );

    testWidgets(
      'MealDetailSheet delete cancel closes only dialog and keeps sheet open',
      (tester) async {
        final (notifier, _) = await pumpInShellRoute(tester, _sampleMeal());

        await tester.tap(find.byType(MealListTile));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Excluir refeição'),
          200,
          scrollable: find.descendant(
            of: find.byType(MealDetailSheet),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.tap(find.text('Excluir refeição'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();

        expect(find.text('Excluir refeição?'), findsNothing);
        expect(find.byType(MealDetailSheet), findsOneWidget);
        expect(notifier.deletedIds, isEmpty);
      },
    );
  });

  group('MealDetailSheet per-component macros & multi-photo gallery', () {
    testWidgets('shows individual P/C/G macros for each meal component', (
      tester,
    ) async {
      final rawJson = jsonEncode({
        'meal_summary': 'Prato com carne, arroz e feijão',
        'components': [
          {
            'name': 'Carne bovina grelhada',
            'estimated_mass_g': 150,
            'kcal_point': 300,
            'protein_g': 36,
            'carbohydrates_g': 0,
            'fat_g': 16,
            'grupo_alimentar': 'proteina_animal',
            'metodo_preparo': 'grelhado',
          },
          {
            'name': 'Arroz branco',
            'estimated_mass_g': 160,
            'kcal_point': 205,
            'protein_g': 4,
            'carbohydrates_g': 45,
            'fat_g': 1,
            'grupo_alimentar': 'graos_cereais',
            'metodo_preparo': 'cozido',
          },
          {
            'name': 'Feijão carioca',
            'estimated_mass_g': 120,
            'kcal_point': 145,
            'protein_g': 9,
            'carbohydrates_g': 24,
            'fat_g': 1,
            'grupo_alimentar': 'leguminosa',
            'metodo_preparo': 'cozido',
          },
        ],
      });

      final meal = _sampleMeal(aiRawJson: rawJson);
      await pumpInShellRoute(tester, meal);

      await tester.tap(find.byType(MealListTile));
      await tester.pumpAndSettle();

      expect(find.text('Carne bovina grelhada'), findsOneWidget);
      expect(find.text('36g P'), findsOneWidget);
      expect(find.text('0g C'), findsOneWidget);
      expect(find.text('16g G'), findsOneWidget);

      expect(find.text('Arroz branco'), findsOneWidget);
      expect(find.text('4g P'), findsOneWidget);
      expect(find.text('45g C'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Feijão carioca'),
        200,
        scrollable: find.descendant(
          of: find.byType(MealDetailSheet),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Feijão carioca'), findsOneWidget);
      expect(find.text('9g P'), findsOneWidget);
      expect(find.text('24g C'), findsOneWidget);
    });

    testWidgets('shows swipeable photo gallery when meal has multiple photos', (
      tester,
    ) async {
      final tempDir = Directory.systemTemp.createTempSync('gema_gallery_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final p1 = _writeTempJpeg(tempDir, 'top.jpg');
      final p2 = _writeTempJpeg(tempDir, 'side.jpg');

      final meal = _sampleMeal(photoPaths: [p1, p2]);
      await pumpInShellRoute(tester, meal);

      await tester.tap(find.byType(MealListTile));
      await tester.pumpAndSettle();

      expect(find.text('1/2'), findsOneWidget);

      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(find.text('2/2'), findsOneWidget);
    });
  });
}
