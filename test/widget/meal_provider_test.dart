import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gema/core/db/database.dart' as db;
import 'package:gema/core/time/current_day_provider.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';

import '../helpers/isar_test_helper.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    await ensureIsarCoreInitialized();
  });

  setUp(() async {
    tempDir = await openTestIsar(
      schemas: [MealSchema, MealComponentSchema],
      prefix: 'gema_meal_provider_test_',
    );
  });

  tearDown(() async {
    await closeTestIsar(tempDir);
  });

  test(
    'deleteMeal removes the Isar record and the associated photo file',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(mealQueueNotifierProvider.notifier);

      final photoFile = File('${tempDir.path}/meal_test.jpg')
        ..writeAsStringSync('fake-jpeg-bytes');

      final mealId = await notifier.createMeal(
        source: MealSource.aiPhoto,
        photoPath: photoFile.path,
      );

      expect(await db.isar.meals.get(mealId), isNotNull);
      expect(await photoFile.exists(), isTrue);

      await notifier.deleteMeal(mealId);

      expect(await db.isar.meals.get(mealId), isNull);
      expect(await photoFile.exists(), isFalse);
    },
  );

  test('deleteMeal does not throw when photoPath is null', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(mealQueueNotifierProvider.notifier);

    final mealId = await notifier.createMeal(
      source: MealSource.manual,
      photoPath: null,
    );

    await notifier.deleteMeal(mealId);

    expect(await db.isar.meals.get(mealId), isNull);
  });

  test(
    'duplicateMeal copies fields, resets state, and creates new components',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(mealQueueNotifierProvider.notifier);

      final photoFile = File('${tempDir.path}/original_meal.jpg')
        ..writeAsStringSync('fake-jpeg-bytes');

      final originalId = await notifier.createMeal(
        source: MealSource.aiPhoto,
        photoPath: photoFile.path,
        userNote: 'café com leite e pão',
        kcalPoint: 400,
        proteinPoint: 15,
        carbPoint: 50,
        fatPoint: 10,
      );

      final original = (await db.isar.meals.get(originalId))!;
      await db.isar.writeTxn(() async {
        original
          ..status = MealStatus.done
          ..retryCount = 2
          ..userEditedKcal = true
          ..aiConfidence = 'alta'
          ..aiEmoji = '☕';
        await db.isar.meals.put(original);

        final component = MealComponent()
          ..name = 'Pão'
          ..normalizedTag = 'pao'
          ..kcalPoint = 150
          ..grupoAlimentar = 'carboidrato'
          ..metodoPreparo = 'assado'
          ..estimatedMassG = 60;
        await db.isar.mealComponents.put(component);
        await original.components.load();
        original.components.add(component);
        await original.components.save();
      });

      final newMealId = await notifier.duplicateMeal(originalId);
      final duplicated = (await db.isar.meals.get(newMealId))!;

      expect(duplicated.id, isNot(originalId));
      expect(duplicated.userNote, 'café com leite e pão');
      expect(duplicated.kcalPoint, 400);
      expect(duplicated.proteinPoint, 15);
      expect(duplicated.carbPoint, 50);
      expect(duplicated.fatPoint, 10);
      expect(duplicated.status, MealStatus.done);
      expect(duplicated.source, MealSource.quickAdd);
      expect(duplicated.retryCount, 0);
      expect(duplicated.userEditedKcal, isFalse);
      expect(duplicated.photoPath, isNull);
      expect(duplicated.photoDeletedAt, isNull);

      await duplicated.components.load();
      expect(duplicated.components.length, 1);
      expect(duplicated.components.first.name, 'Pão');
      expect(duplicated.components.first.grupoAlimentar, 'carboidrato');

      await original.components.load();
      expect(
        duplicated.components.first.id,
        isNot(original.components.first.id),
      );

      // Original photo must survive untouched.
      expect(await photoFile.exists(), isTrue);
    },
  );

  test(
    'duplicateMeal never copies a photo even when the original has one',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(mealQueueNotifierProvider.notifier);

      final originalId = await notifier.createMeal(
        source: MealSource.manual,
        userNote: 'refeição sem foto',
        kcalPoint: 200,
      );

      final newMealId = await notifier.duplicateMeal(originalId);
      final duplicated = (await db.isar.meals.get(newMealId))!;

      expect(duplicated.photoPath, isNull);
    },
  );

  group('updateCapturedAt', () {
    final now = DateTime(2026, 12, 28, 14, 30);

    ProviderContainer containerAt(DateTime clock) {
      final container = ProviderContainer(
        overrides: [clockProvider.overrideWithValue(() => clock)],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('sets the time and leaves every other field alone', () async {
      final container = containerAt(now);
      final notifier = container.read(mealQueueNotifierProvider.notifier);
      final id = await notifier.createMeal(
        source: MealSource.quickAdd,
        userNote: 'arroz',
        kcalPoint: 300,
        capturedAt: DateTime(2026, 12, 28, 9),
      );

      final ok = await notifier.updateCapturedAt(
        id,
        DateTime(2026, 12, 28, 13, 5),
      );

      final stored = (await db.isar.meals.get(id))!;
      expect(ok, isTrue);
      expect(stored.capturedAt, DateTime(2026, 12, 28, 13, 5));
      expect(stored.userNote, 'arroz');
      expect(stored.kcalPoint, 300);
    });

    test('rejects a future time and keeps the stored one', () async {
      final container = containerAt(now);
      final notifier = container.read(mealQueueNotifierProvider.notifier);
      final id = await notifier.createMeal(
        source: MealSource.manual,
        capturedAt: DateTime(2026, 12, 28, 9),
      );

      final ok = await notifier.updateCapturedAt(
        id,
        now.add(const Duration(minutes: 1)),
      );

      expect(ok, isFalse);
      expect(
        (await db.isar.meals.get(id))!.capturedAt,
        DateTime(2026, 12, 28, 9),
      );
    });

    test('a missing meal returns false and creates nothing', () async {
      final container = containerAt(now);
      final notifier = container.read(mealQueueNotifierProvider.notifier);

      expect(
        await notifier.updateCapturedAt(999, DateTime(2026, 12, 1)),
        false,
      );
      expect(await db.isar.meals.count(), 0);
    });

    test(
      'does not write back a copy loaded before a concurrent change',
      () async {
        final container = containerAt(now);
        final notifier = container.read(mealQueueNotifierProvider.notifier);
        final id = await notifier.createMeal(
          source: MealSource.aiPhoto,
          photoPath: '/tmp/x.jpg',
          capturedAt: DateTime(2026, 12, 28, 9),
        );
        // The queue finishes the estimate while the user edits the time.
        final queued = (await db.isar.meals.get(id))!;
        await db.isar.writeTxn(() async {
          queued
            ..status = MealStatus.done
            ..kcalPoint = 640
            ..userNote = 'frango com arroz';
          await db.isar.meals.put(queued);
        });

        await notifier.updateCapturedAt(id, DateTime(2026, 12, 28, 12, 15));

        final stored = (await db.isar.meals.get(id))!;
        expect(stored.capturedAt, DateTime(2026, 12, 28, 12, 15));
        expect(stored.status, MealStatus.done);
        expect(stored.kcalPoint, 640);
        expect(stored.userNote, 'frango com arroz');
      },
    );

    test('changing the day moves the meal between day lists', () async {
      final container = containerAt(now);
      final notifier = container.read(mealQueueNotifierProvider.notifier);
      final today = DateTime(2026, 12, 28);
      final yesterday = DateTime(2026, 12, 27);
      final id = await notifier.createMeal(
        source: MealSource.manual,
        capturedAt: DateTime(2026, 12, 28, 9),
      );
      expect(
        (await container.read(mealsForDayProvider(today).future)).length,
        1,
      );

      await notifier.updateCapturedAt(id, DateTime(2026, 12, 27, 21, 40));

      final fresh = containerAt(now);
      expect(await fresh.read(mealsForDayProvider(today).future), isEmpty);
      final moved = await fresh.read(mealsForDayProvider(yesterday).future);
      expect(moved.map((m) => m.id), [id]);
    });
  });

  test('a day lists meals by time of day, ties by creation', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(mealQueueNotifierProvider.notifier);
    final day = DateTime(2026, 12, 28);
    final dinner = await notifier.createMeal(
      source: MealSource.manual,
      capturedAt: DateTime(2026, 12, 28, 20, 10),
    );
    final lunchA = await notifier.createMeal(
      source: MealSource.manual,
      capturedAt: DateTime(2026, 12, 28, 13, 5),
    );
    final breakfast = await notifier.createMeal(
      source: MealSource.manual,
      capturedAt: DateTime(2026, 12, 28, 7, 30),
    );
    final lunchB = await notifier.createMeal(
      source: MealSource.manual,
      capturedAt: DateTime(2026, 12, 28, 13, 5),
    );

    final listed = await container.read(mealsForDayProvider(day).future);

    expect(listed.map((m) => m.id), [breakfast, lunchA, lunchB, dinner]);
  });

  test(
    'createMeal stores multiple photoPaths and deleteMeal deletes every photo file',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(mealQueueNotifierProvider.notifier);

      final photo1 = File('${tempDir.path}/meal_1.jpg')
        ..writeAsStringSync('img-1');
      final photo2 = File('${tempDir.path}/meal_2.jpg')
        ..writeAsStringSync('img-2');

      final mealId = await notifier.createMeal(
        source: MealSource.aiPhoto,
        photoPaths: [photo1.path, photo2.path],
      );

      final stored = (await db.isar.meals.get(mealId))!;
      expect(stored.photoPath, photo1.path);
      expect(stored.photoPaths, [photo1.path, photo2.path]);
      expect(stored.allPhotoPaths, [photo1.path, photo2.path]);

      await notifier.deleteMeal(mealId);

      expect(await db.isar.meals.get(mealId), isNull);
      expect(await photo1.exists(), isFalse);
      expect(await photo2.exists(), isFalse);
    },
  );

  test(
    'updateKcalPoint scales per-component kcal and macros proportionally',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(mealQueueNotifierProvider.notifier);

      final mealId = await notifier.createMeal(
        source: MealSource.aiPhoto,
        userNote: 'prato feito',
        kcalPoint: 500,
        proteinPoint: 40,
        carbPoint: 50,
        fatPoint: 15,
      );

      final meal = (await db.isar.meals.get(mealId))!;
      await db.isar.writeTxn(() async {
        final carne = MealComponent()
          ..name = 'Carne'
          ..normalizedTag = 'carne'
          ..kcalPoint = 300
          ..proteinPoint = 36
          ..carbPoint = 0
          ..fatPoint = 14
          ..grupoAlimentar = 'proteina_animal'
          ..metodoPreparo = 'grelhado'
          ..estimatedMassG = 150;
        final arroz = MealComponent()
          ..name = 'Arroz'
          ..normalizedTag = 'arroz'
          ..kcalPoint = 200
          ..proteinPoint = 4
          ..carbPoint = 50
          ..fatPoint = 1
          ..grupoAlimentar = 'graos_cereais'
          ..metodoPreparo = 'cozido'
          ..estimatedMassG = 150;
        await db.isar.mealComponents.putAll([carne, arroz]);
        await meal.components.load();
        meal.components.addAll([carne, arroz]);
        await meal.components.save();
      });

      await notifier.updateKcalPoint(mealId, 1000);

      final updated = (await db.isar.meals.get(mealId))!;
      await updated.components.load();
      final byName = {for (final c in updated.components) c.name: c};
      expect(byName['Carne']!.kcalPoint, 600);
      expect(byName['Carne']!.proteinPoint, 72);
      expect(byName['Arroz']!.carbPoint, 100);
    },
  );
}
