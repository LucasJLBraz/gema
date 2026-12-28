import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:isar/isar.dart';

import '../../../core/db/database.dart';
import '../../../core/gemini/api_key_storage.dart' as gemini;
import '../../../core/gemini/gemini_service.dart' as gemini;
import '../../../core/utils/text_normalization.dart';
import '../models/meal.dart';

typedef ApiKeyLoader = Future<String?> Function();
typedef MealEstimator =
    Future<gemini.GeminiResult> Function({
      required String? apiKey,
      required String? photoPath,
      required String userNote,
      required int retryCount,
    });

/// Singleton that watches Isar for queued meals and processes them
/// automatically in the foreground. Start once from main().
class QueueProcessor {
  QueueProcessor._({
    Isar Function()? isarProvider,
    ApiKeyLoader? apiKeyLoader,
    MealEstimator? mealEstimator,
    this.interCallDelay = const Duration(seconds: 5),
  }) : _isarProvider = isarProvider ?? _defaultIsar,
       _apiKeyLoader = apiKeyLoader ?? gemini.loadApiKey,
       _mealEstimator = mealEstimator ?? _defaultMealEstimator;

  @visibleForTesting
  factory QueueProcessor.forTest({
    Isar Function()? isarProvider,
    ApiKeyLoader? apiKeyLoader,
    MealEstimator? mealEstimator,
    Duration interCallDelay = Duration.zero,
  }) => QueueProcessor._(
    isarProvider: isarProvider,
    apiKeyLoader: apiKeyLoader,
    mealEstimator: mealEstimator,
    interCallDelay: interCallDelay,
  );

  static final instance = QueueProcessor._();

  static Isar _defaultIsar() => isar;

  static Future<gemini.GeminiResult> _defaultMealEstimator({
    required String? apiKey,
    required String? photoPath,
    required String userNote,
    required int retryCount,
  }) {
    return gemini.estimateMeal(
      apiKey: apiKey,
      photoPath: photoPath,
      userNote: userNote,
      retryCount: retryCount,
    );
  }

  final Isar Function() _isarProvider;
  final ApiKeyLoader _apiKeyLoader;
  final MealEstimator _mealEstimator;
  final Duration interCallDelay;

  bool _running = false;
  bool _paused = false;
  int _epoch = 0;
  Future<void>? _activeRun;
  Completer<void>? _delayCancel;
  StreamSubscription<List<Meal>>? _sub;

  bool get isPaused => _paused;
  bool get isRunning => _running;

  /// Begin watching for queued meals. Safe to call multiple times.
  void start() {
    _sub ??= _isarProvider().meals
        .filter()
        .statusEqualTo(MealStatus.queued)
        .watch(fireImmediately: true)
        .listen((queued) {
          if (queued.isNotEmpty && !_running && !_paused) {
            _startRun();
          }
        });
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
    _epoch++;
    _cancelDelay();
  }

  /// Pauses queue processing and waits for any in-flight iteration to finish.
  ///
  /// Any HTTP response that finishes after pausing is discarded instead of
  /// being written to Isar, preventing a late response from overwriting a
  /// freshly restored database.
  Future<void> pauseAndDrain() async {
    _paused = true;
    _epoch++;
    _cancelDelay();
    final pending = _activeRun;
    if (pending != null) {
      await pending;
    }
  }

  /// Resumes queue processing after [pauseAndDrain].
  void resume() {
    if (!_paused) return;
    _paused = false;
    if (_sub != null && !_running) {
      _startRun();
    }
  }

  void _startRun() {
    if (_running || _paused) return;
    _activeRun = _processAll();
  }

  void _cancelDelay() {
    final c = _delayCancel;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
    _delayCancel = null;
  }

  Future<void> _interruptibleDelay(Duration duration, int runEpoch) async {
    if (duration <= Duration.zero || _paused || _epoch != runEpoch) return;
    final completer = Completer<void>();
    _delayCancel = completer;
    try {
      await Future.any<void>([
        Future<void>.delayed(duration),
        completer.future,
      ]);
    } finally {
      if (identical(_delayCancel, completer)) {
        _delayCancel = null;
      }
    }
  }

  Future<void> _processAll() async {
    if (_running || _paused) return;
    _running = true;
    final runEpoch = _epoch;
    final db = _isarProvider();
    debugPrint('[QueueProcessor] starting run');

    try {
      while (!_paused && _epoch == runEpoch) {
        final queued = await db.meals
            .filter()
            .statusEqualTo(MealStatus.queued)
            .sortByCreatedAt()
            .findAll();
        if (queued.isEmpty || _paused || _epoch != runEpoch) break;

        final meal = queued.first;

        // Meals with neither photo nor note cannot be analysed → mark error
        if (meal.photoPath == null && meal.userNote.isEmpty) {
          if (_paused || _epoch != runEpoch) break;
          await db.writeTxn(() async {
            meal.status = MealStatus.error;
            await db.meals.put(meal);
          });
          continue;
        }

        // Mark as processing so the UI reflects it immediately
        if (_paused || _epoch != runEpoch) break;
        await db.writeTxn(() async {
          meal.status = MealStatus.processing;
          await db.meals.put(meal);
        });

        try {
          debugPrint('[QueueProcessor] analysing meal ${meal.id}');
          final apiKey = await _apiKeyLoader();
          if (_paused || _epoch != runEpoch) break;

          final result = await _mealEstimator(
            apiKey: apiKey,
            photoPath: meal.photoPath,
            userNote: meal.userNote,
            retryCount: meal.retryCount,
          );

          // Discard late HTTP response if paused while request was in flight
          if (_paused || _epoch != runEpoch) {
            debugPrint(
              '[QueueProcessor] paused during request; discarding result for meal ${meal.id}',
            );
            break;
          }

          await _applyResult(db, meal, result, runEpoch: runEpoch);

          // Spec: ≥ 4–6 s between Gemini calls
          await _interruptibleDelay(interCallDelay, runEpoch);
        } on gemini.GeminiRateLimitException catch (e) {
          if (_paused || _epoch != runEpoch) break;
          debugPrint(
            '[QueueProcessor] rate-limited, waiting ${e.retryAfterSeconds}s',
          );
          // Reset to queued with bumped retry count, then wait
          await db.writeTxn(() async {
            meal
              ..status = MealStatus.queued
              ..retryCount = meal.retryCount + 1
              ..updatedAt = DateTime.now();
            await db.meals.put(meal);
          });
          await _interruptibleDelay(
            Duration(seconds: e.retryAfterSeconds),
            runEpoch,
          );
        } catch (e) {
          if (_paused || _epoch != runEpoch) break;
          debugPrint('[QueueProcessor] error for meal ${meal.id}: $e');
          await db.writeTxn(() async {
            meal
              ..status = MealStatus.error
              ..updatedAt = DateTime.now();
            await db.meals.put(meal);
          });
        }
      }
    } finally {
      _running = false;
      _activeRun = null;
      _cancelDelay();
      debugPrint('[QueueProcessor] run complete');
    }
  }

  Future<void> _applyResult(
    Isar db,
    Meal meal,
    gemini.GeminiResult result, {
    required int runEpoch,
  }) async {
    if (_paused || _epoch != runEpoch) return;

    await db.writeTxn(() async {
      if (_paused || _epoch != runEpoch) return;

      meal
        ..kcalMin = result.kcalMin
        ..kcalMax = result.kcalMax
        ..kcalPoint = result.kcalPoint
        ..proteinMin = result.proteinMin
        ..proteinMax = result.proteinMax
        ..proteinPoint = result.proteinPoint
        ..carbMin = result.carbMin
        ..carbMax = result.carbMax
        ..carbPoint = result.carbPoint
        ..fatMin = result.fatMin
        ..fatMax = result.fatMax
        ..fatPoint = result.fatPoint
        ..aiConfidence = result.aiConfidence
        ..aiRawJson = result.rawJson
        ..aiEmoji = result.mealEmoji
        ..userNote = result.mealName.isNotEmpty
            ? result.mealName
            : meal.userNote.isNotEmpty
            ? meal.userNote
            : result.mealSummary
        ..status = MealStatus.done
        ..updatedAt = DateTime.now();
      await db.meals.put(meal);

      final compObjects = result.components.map((c) {
        return MealComponent()
          ..name = c['name'] as String? ?? ''
          ..normalizedTag = normalizeText(c['normalized_tag'] as String? ?? '')
          ..kcalPoint = (c['kcal_point'] as num?)?.toInt() ?? 0
          ..grupoAlimentar = c['grupo_alimentar'] as String? ?? 'outro'
          ..metodoPreparo = c['metodo_preparo'] as String? ?? 'desconhecido'
          ..estimatedMassG = (c['estimated_mass_g'] as num?)?.toInt();
      }).toList();

      await db.mealComponents.putAll(compObjects);
      await meal.components.load();
      meal.components.addAll(compObjects);
      await meal.components.save();
    });
  }
}
