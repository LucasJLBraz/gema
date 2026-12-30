import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:isar/isar.dart';

import '../../../core/db/database.dart';
import '../../../core/gemini/api_key_storage.dart' as gemini;
import '../../../core/gemini/decision_service.dart';
import '../../../core/gemini/gemini_service.dart' as gemini;
import '../../../core/gemini/plan_refine_service.dart';
import '../../../core/utils/text_normalization.dart';
import '../../plan/logic/active_plan_loader.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/logic/plan_recognition.dart';
import '../../plan/models/meal_plan.dart';
import '../logic/plan_meal_store.dart';
import '../models/meal.dart';

typedef ApiKeyLoader = Future<String?> Function();
typedef MealEstimator =
    Future<gemini.GeminiResult> Function({
      required String? apiKey,
      required String? photoPath,
      List<String> photoPaths,
      required String userNote,
      required int retryCount,
    });

typedef PlanRecognizer =
    Future<PlanMatch?> Function({
      required Isar db,
      required String apiKey,
      required Meal meal,
    });

typedef PlanRefiner =
    Future<PlanRefinement> Function({
      required String apiKey,
      required List<PlanRefineComponent> components,
      required String? photoPath,
      List<String> photoPaths,
      required String userNote,
      required int retryCount,
    });

/// Singleton that watches Isar for queued meals and processes them
/// automatically in the foreground. Start once from main().
///
/// It is the only caller of the AI: screens just watch the meal's status.
/// A meal first goes through the plan check (Gemini Decision 2). A match stops
/// at [MealStatus.provisional] until the user confirms it. Anything else gets
/// the generative estimate and ends at [MealStatus.done].
///
/// A match that holds off-plan food or an unsure portion gets a second, slower
/// analysis (`planRefining`) once no meal is queued. It never changes the meal's
/// status.
///
/// A queued meal with a `planSlotId` and no `planFollowed` was assigned to that
/// slot by the user: the plan check only looks inside it and always suggests it.
class QueueProcessor {
  QueueProcessor._({
    Isar Function()? isarProvider,
    ApiKeyLoader? apiKeyLoader,
    MealEstimator? mealEstimator,
    PlanRecognizer? planRecognizer,
    PlanRefiner? planRefiner,
    this.interCallDelay = const Duration(seconds: 5),
    this.offlineRetryDelay = const Duration(seconds: 30),
    this.planMatchDelay = const Duration(seconds: 1),
  }) : _isarProvider = isarProvider ?? _defaultIsar,
       _apiKeyLoader = apiKeyLoader ?? gemini.loadApiKey,
       _mealEstimator = mealEstimator ?? _defaultMealEstimator,
       _planRecognizer = planRecognizer ?? _defaultPlanRecognizer,
       _planRefiner = planRefiner ?? _defaultPlanRefiner;

  @visibleForTesting
  factory QueueProcessor.forTest({
    Isar Function()? isarProvider,
    ApiKeyLoader? apiKeyLoader,
    MealEstimator? mealEstimator,
    PlanRecognizer? planRecognizer,
    PlanRefiner? planRefiner,
    Duration interCallDelay = Duration.zero,
    Duration offlineRetryDelay = const Duration(milliseconds: 10),
  }) => QueueProcessor._(
    isarProvider: isarProvider,
    apiKeyLoader: apiKeyLoader,
    mealEstimator: mealEstimator,
    planRecognizer: planRecognizer,
    planRefiner: planRefiner,
    interCallDelay: interCallDelay,
    offlineRetryDelay: offlineRetryDelay,
    planMatchDelay: Duration.zero,
  );

  static final instance = QueueProcessor._();
  static const _maxTimeouts = 5;
  static const _maxRateLimits = 8;

  static Isar _defaultIsar() => isar;

  static Future<gemini.GeminiResult> _defaultMealEstimator({
    required String? apiKey,
    required String? photoPath,
    List<String> photoPaths = const [],
    required String userNote,
    required int retryCount,
  }) {
    return gemini.estimateMeal(
      apiKey: apiKey,
      photoPath: photoPath,
      photoPaths: photoPaths,
      userNote: userNote,
      retryCount: retryCount,
    );
  }

  static Future<PlanRefinement> _defaultPlanRefiner({
    required String apiKey,
    required List<PlanRefineComponent> components,
    required String? photoPath,
    List<String> photoPaths = const [],
    required String userNote,
    required int retryCount,
  }) {
    return refinePlanMeal(
      apiKey: apiKey,
      components: components,
      photoPath: photoPath,
      photoPaths: photoPaths,
      userNote: userNote,
      retryCount: retryCount,
    );
  }

  static Future<PlanMatch?> _defaultPlanRecognizer({
    required Isar db,
    required String apiKey,
    required Meal meal,
  }) async {
    final plan = await loadActivePlanDoc(db);
    if (plan == null) return null;
    final slotId = meal.planSlotId;
    final questions = buildPlanQuestions(plan, slotId: slotId);
    if (questions.isEmpty) return null;

    final answers = await callDecisions(
      apiKey: apiKey,
      questions: questions,
      photoPath: meal.photoPath,
      photoPaths: meal.allPhotoPaths,
      userNote: meal.userNote,
    );

    final eatenAt = meal.capturedAt;
    if (slotId != null) {
      return interpretPlanAnswers(
        plan: plan,
        answers: answers,
        eatenAt: eatenAt,
        slotId: slotId,
      );
    }
    final sameDay = await db.meals
        .filter()
        .capturedAtBetween(
          DateTime(eatenAt.year, eatenAt.month, eatenAt.day),
          DateTime(eatenAt.year, eatenAt.month, eatenAt.day + 1),
          includeUpper: false,
        )
        .planSlotIdIsNotNull()
        .not()
        .statusEqualTo(MealStatus.error)
        .findAll();
    return interpretPlanAnswers(
      plan: plan,
      answers: answers,
      eatenAt: eatenAt,
      loggedSlotIds: {
        for (final m in sameDay)
          if (!isPlanSuggestion(m)) m.planSlotId!,
      },
    );
  }

  final Isar Function() _isarProvider;
  final ApiKeyLoader _apiKeyLoader;
  final MealEstimator _mealEstimator;
  final PlanRecognizer _planRecognizer;
  final PlanRefiner _planRefiner;
  final Duration interCallDelay;
  final Duration offlineRetryDelay;
  final Duration planMatchDelay;

  bool _running = false;
  bool _wakeup = false;
  bool _refining = false;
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
          if (queued.isEmpty || _paused) return;
          if (_running) {
            // The run may already be past its last query.
            _wakeup = true;
            // A new meal never waits for the pause of a second analysis.
            if (_refining) _cancelDelay();
          } else {
            _startRun();
          }
        });
    // Picks up meals orphaned in `processing` by a killed app.
    _startRun();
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
    // A meal was queued during the second analysis' request.
    if (_refining && _wakeup) return;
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
    // Kept apart from `retryCount`, so rate limits do not eat this budget.
    final timeouts = <int, int>{};
    // Second analyses have their own budgets.
    final refineTimeouts = <int, int>{};
    final refineRateLimits = <int, int>{};

    try {
      await _requeueOrphans(db);
      while (!_paused && _epoch == runEpoch) {
        _wakeup = false;
        final queued = await db.meals
            .filter()
            .statusEqualTo(MealStatus.queued)
            .sortByCreatedAt()
            .findAll();
        if (_paused || _epoch != runEpoch) break;
        if (queued.isEmpty) {
          _refining = true;
          final bool refined;
          try {
            refined = await _refineNext(
              db,
              runEpoch,
              refineTimeouts,
              refineRateLimits,
            );
          } finally {
            _refining = false;
          }
          if (!refined) break;
          continue;
        }

        final meal = queued.first;

        // Meals with neither photo nor note cannot be analysed → mark error
        if (meal.allPhotoPaths.isEmpty && meal.userNote.isEmpty) {
          if (_paused || _epoch != runEpoch) break;
          await _putIfPresent(
            db,
            meal..status = MealStatus.error,
            expected: MealStatus.queued,
          );
          continue;
        }

        // Mark as processing so the UI reflects it immediately
        if (_paused || _epoch != runEpoch) break;
        final claimed = await _putIfPresent(
          db,
          meal..status = MealStatus.processing,
          expected: MealStatus.queued,
        );
        if (!claimed) continue;

        try {
          debugPrint('[QueueProcessor] analysing meal ${meal.id}');
          final apiKey = await _apiKeyLoader();
          if (_paused || _epoch != runEpoch) break;

          if (!await _isProcessing(db, meal.id)) continue;

          // The check is optional, unless the user chose the slot.
          final maxChecks = meal.planSlotId == null ? 1 : 3;
          final match = (timeouts[meal.id] ?? 0) >= maxChecks
              ? null
              : await _recognizePlan(db, apiKey, meal);
          if (_paused || _epoch != runEpoch) break;
          if (match != null) {
            await _applyPlanMatch(db, meal, match);
            await _interruptibleDelay(planMatchDelay, runEpoch);
            continue;
          }
          if (!await _isProcessing(db, meal.id)) continue;

          final result = await _mealEstimator(
            apiKey: apiKey,
            photoPath: meal.photoPath,
            photoPaths: meal.allPhotoPaths,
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
          // Bump the retry count and wait, up to a visible failure
          final attempts = meal.retryCount + 1;
          await _putIfPresent(
            db,
            meal
              ..status = attempts < _maxRateLimits
                  ? MealStatus.queued
                  : MealStatus.error
              ..retryCount = attempts
              ..updatedAt = DateTime.now(),
          );
          await _interruptibleDelay(
            Duration(seconds: e.retryAfterSeconds),
            runEpoch,
          );
        } on http.ClientException {
          if (_paused || _epoch != runEpoch) break;
          await _requeueOffline(db, meal, runEpoch);
        } on SocketException {
          if (_paused || _epoch != runEpoch) break;
          await _requeueOffline(db, meal, runEpoch);
        } on TimeoutException {
          if (_paused || _epoch != runEpoch) break;
          // Unlike a missing connection, this may be specific to the meal, so
          // it must not hold the queue forever.
          final count = timeouts[meal.id] = (timeouts[meal.id] ?? 0) + 1;
          if (count > _maxTimeouts) {
            await _putIfPresent(db, meal..status = MealStatus.error);
          } else {
            await _requeueOffline(db, meal, runEpoch);
          }
        } catch (e) {
          if (_paused || _epoch != runEpoch) break;
          debugPrint('[QueueProcessor] error for meal ${meal.id}: $e');
          await _putIfPresent(
            db,
            meal
              ..status = MealStatus.error
              ..updatedAt = DateTime.now(),
          );
        }
      }
    } finally {
      _running = false;
      _activeRun = null;
      _cancelDelay();
      debugPrint('[QueueProcessor] run complete');
      if (_wakeup && _sub != null && _epoch == runEpoch) {
        _wakeup = false;
        _startRun();
      }
    }
  }

  /// The user may discard or change a meal while its request is in flight; a
  /// late write must not bring it back. Writes only if the stored meal is still
  /// in the [expected] status, and says whether it did.
  Future<bool> _putIfPresent(
    Isar db,
    Meal meal, {
    MealStatus expected = MealStatus.processing,
  }) => db.writeTxn(() async {
    final stored = await db.meals.get(meal.id);
    if (stored == null || stored.status != expected) return false;
    // The user may have corrected the meal time meanwhile.
    meal.capturedAt = stored.capturedAt;
    await db.meals.put(meal);
    return true;
  });

  Future<bool> _isProcessing(Isar db, int id) async =>
      (await db.meals.get(id))?.status == MealStatus.processing;

  /// Nothing else sets `processing`, so any such meal at the start of a run was
  /// interrupted (app killed, or paused mid-request).
  Future<void> _requeueOrphans(Isar db) async {
    final orphans = await db.meals
        .filter()
        .statusEqualTo(MealStatus.processing)
        .findAll();
    if (orphans.isEmpty) return;
    for (final meal in orphans) {
      meal.status = MealStatus.queued;
    }
    await db.writeTxn(() => db.meals.putAll(orphans));
  }

  /// No connection is not a failure of the meal: it stays queued and is tried
  /// again while the app is open.
  // ponytail: fixed retry interval, listen to connectivity_plus if 30 s feels slow
  Future<void> _requeueOffline(Isar db, Meal meal, int runEpoch) async {
    debugPrint('[QueueProcessor] offline, meal ${meal.id} stays queued');
    await _putIfPresent(
      db,
      meal
        ..status = MealStatus.queued
        ..updatedAt = DateTime.now(),
    );
    await _interruptibleDelay(offlineRetryDelay, runEpoch);
  }

  /// Optional shortcut: failures fall back to the generative path, except being
  /// offline, which the caller handles once for both calls. Skipped when the
  /// user already said whether this meal follows the plan, and on rate-limit
  /// retries. With a slot chosen by the user it is what they asked for, so rate
  /// limits and timeouts are tried again.
  Future<PlanMatch?> _recognizePlan(Isar db, String? apiKey, Meal meal) async {
    final chosen = meal.planSlotId != null;
    if (apiKey == null ||
        apiKey.isEmpty ||
        meal.planFollowed != null ||
        (meal.retryCount > 0 && !chosen)) {
      return null;
    }
    try {
      return await _planRecognizer(db: db, apiKey: apiKey, meal: meal);
    } on http.ClientException {
      rethrow;
    } on SocketException {
      rethrow;
    } catch (e) {
      if (chosen && e is TimeoutException) rethrow;
      if (chosen && e is gemini.GeminiApiException && e.statusCode == 429) {
        throw const gemini.GeminiRateLimitException(30);
      }
      debugPrint('[QueueProcessor] plan check skipped: $e');
      return null;
    }
  }

  /// Stores [match] as an unconfirmed suggestion (see [isPlanSuggestion]).
  /// The user's note is kept so a rejected match can still use it.
  Future<void> _applyPlanMatch(Isar db, Meal meal, PlanMatch match) async {
    // A second look only helps with portions when there is a photo. It always
    // runs for a slot the user chose: they want the portions judged.
    final refine =
        match.offPlan ||
        (meal.allPhotoPaths.isNotEmpty &&
            (match.portionDoubt || meal.planSlotId != null));
    applyPlanDetail(
      meal,
      plan: match.plan,
      variant: match.variant,
      selection: match.selection,
      detail: PlanDetail(
        portions: match.portions,
        offPlan: match.offPlan,
        note: refine ? meal.userNote : null,
      ),
    );
    await _putIfPresent(
      db,
      meal
        ..aiEmoji = match.slot.emoji
        ..planRef = match.plan.ref
        ..planSlotId = match.slot.id
        ..planVariantId = match.variant.id
        ..planSelectionJson = jsonEncode(match.selection)
        ..planRefining = refine ? true : null
        ..status = MealStatus.provisional,
    );
  }

  /// Runs the second analysis of one plan meal that is owed one. Returns false
  /// when there is none (or the run was paused), which ends the run.
  Future<bool> _refineNext(
    Isar db,
    int runEpoch,
    Map<int, int> timeouts,
    Map<int, int> rateLimits,
  ) async {
    bool stopped() => _paused || _epoch != runEpoch;

    final meal = await db.meals
        .filter()
        .planRefiningEqualTo(true)
        .sortByCreatedAt()
        .findFirst();
    if (meal == null || stopped()) return false;

    try {
      final apiKey = await _apiKeyLoader();
      final plan = await loadActivePlanDoc(db);
      final variant = plan == null || plan.ref != meal.planRef
          ? null
          : plan
                .slotById(meal.planSlotId ?? '')
                ?.variantById(meal.planVariantId ?? '');
      if (stopped()) return false;
      if (apiKey == null || apiKey.isEmpty || variant == null) {
        await _endRefining(db, meal.id, runEpoch);
        return true;
      }

      debugPrint('[QueueProcessor] refining meal ${meal.id}');
      final refinement = await _planRefiner(
        apiKey: apiKey,
        components: _refineComponents(plan!, variant, meal),
        photoPath: meal.photoPath,
        photoPaths: meal.allPhotoPaths,
        userNote: PlanDetail.decode(meal.planDetailJson).note ?? '',
        retryCount: rateLimits[meal.id] ?? 0,
      );
      if (stopped()) return false;

      await _applyRefinement(db, meal, refinement, runEpoch);
      await _interruptibleDelay(interCallDelay, runEpoch);
    } on gemini.GeminiRateLimitException catch (e) {
      if (stopped()) return false;
      final count = rateLimits[meal.id] = (rateLimits[meal.id] ?? 0) + 1;
      if (count >= _maxRateLimits) {
        await _endRefining(db, meal.id, runEpoch);
      } else {
        await _interruptibleDelay(
          Duration(seconds: e.retryAfterSeconds),
          runEpoch,
        );
      }
    } on http.ClientException {
      await _interruptibleDelay(offlineRetryDelay, runEpoch);
    } on SocketException {
      await _interruptibleDelay(offlineRetryDelay, runEpoch);
    } on TimeoutException {
      if (stopped()) return false;
      final count = timeouts[meal.id] = (timeouts[meal.id] ?? 0) + 1;
      if (count > _maxTimeouts) {
        await _endRefining(db, meal.id, runEpoch);
      } else {
        await _interruptibleDelay(offlineRetryDelay, runEpoch);
      }
    } catch (e) {
      if (stopped()) return false;
      debugPrint('[QueueProcessor] refine failed for meal ${meal.id}: $e');
      await _endRefining(db, meal.id, runEpoch);
    }
    return !stopped();
  }

  List<PlanRefineComponent> _refineComponents(
    PlanDoc plan,
    PlanVariant variant,
    Meal meal,
  ) {
    final selection = decodePlanSelection(meal.planSelectionJson);
    final components = <PlanRefineComponent>[];
    for (final group in variant.groups) {
      final options = selectedInGroup(group, selection);
      if (options.isEmpty) continue;
      components.add((
        id: group.id,
        names: {
          for (final option in options) ...[
            option.label,
            for (final item in option.items) plan.foods[item.foodId]?.name,
          ],
        }.whereType<String>().toList(),
        grams: plannedGrams(options),
      ));
    }
    return components;
  }

  /// Gives up on the second analysis. `offPlan` stays, so the card can say so.
  Future<void> _endRefining(Isar db, int mealId, int runEpoch) =>
      db.writeTxn(() async {
        if (_paused || _epoch != runEpoch) return;
        final stored = await db.meals.get(mealId);
        if (stored == null || stored.planRefining != true) return;
        final detail = PlanDetail.decode(stored.planDetailJson);
        stored
          ..planRefining = null
          ..planDetailJson = PlanDetail(
            portions: detail.portions,
            extras: detail.extras,
            offPlan: detail.offPlan,
          ).encode();
        await db.meals.put(stored);
      });

  /// Writes [refinement] on the meal as it is now: still a suggestion, or
  /// confirmed as is. Portions the user corrected are kept.
  Future<void> _applyRefinement(
    Isar db,
    Meal before,
    PlanRefinement refinement,
    int runEpoch,
  ) async {
    // Read again: the plan may have changed during the request.
    final plan = await loadActivePlanDoc(db);
    await db.writeTxn(() async {
      if (_paused || _epoch != runEpoch) return;
      final meal = await db.meals.get(before.id);
      if (meal == null || meal.planRefining != true) return;
      meal.planRefining = null;

      final isRecord =
          meal.status == MealStatus.done &&
          meal.source == MealSource.plan &&
          meal.planFollowed == true;
      final variant = plan
          ?.slotById(meal.planSlotId ?? '')
          ?.variantById(meal.planVariantId ?? '');
      if (!(isPlanSuggestion(meal) || isRecord) ||
          meal.userEditedKcal ||
          plan == null ||
          plan.ref != meal.planRef ||
          variant == null ||
          meal.planVariantId != before.planVariantId ||
          meal.planSelectionJson != before.planSelectionJson) {
        await db.meals.put(meal);
        return;
      }

      final selection = decodePlanSelection(meal.planSelectionJson);
      final stored = PlanDetail.decode(meal.planDetailJson);
      final portions = {...stored.portions};
      for (final group in variant.groups) {
        final seen = refinement.grams[group.id];
        if (seen == null || portions[group.id]?.basis != PortionBasis.photo) {
          continue;
        }
        final planned = plannedGrams(selectedInGroup(group, selection));
        if (planned <= 0) continue;
        final ratio = seen / planned;
        portions[group.id] = PlanPortion(
          level: ratio < 0.8
              ? PortionLevel.less
              : ratio > 1.2
              ? PortionLevel.more
              : PortionLevel.planned,
          basis: PortionBasis.photo,
        );
      }
      final detail = PlanDetail(portions: portions, extras: refinement.extras);

      if (isRecord) {
        final components = fillPlanMeal(
          meal,
          plan: plan,
          slotId: meal.planSlotId!,
          variantId: variant.id,
          selection: selection,
          eatenAt: meal.capturedAt,
          detail: detail,
        );
        await storePlanMeal(db, meal, components);
      } else {
        applyPlanDetail(
          meal,
          plan: plan,
          variant: variant,
          selection: selection,
          detail: detail,
        );
        await db.meals.put(meal);
      }
    });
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
      // Discarded or changed meanwhile.
      final stored = await db.meals.get(meal.id);
      if (stored == null || stored.status != MealStatus.processing) return;

      meal
        // The user may have corrected the meal time meanwhile.
        ..capturedAt = stored.capturedAt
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
      // The plan check of a chosen slot failed: eaten then, but not as planned.
      if (meal.planSlotId != null) meal.planFollowed ??= false;
      await db.meals.put(meal);

      final compObjects = result.components.map((c) {
        return MealComponent()
          ..name = c['name'] as String? ?? ''
          ..normalizedTag = normalizeText(c['normalized_tag'] as String? ?? '')
          ..kcalPoint = (c['kcal_point'] as num?)?.toInt() ?? 0
          ..proteinPoint = (c['protein_g'] as num?)?.toInt()
          ..carbPoint = (c['carbohydrates_g'] as num?)?.toInt()
          ..fatPoint = (c['fat_g'] as num?)?.toInt()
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
