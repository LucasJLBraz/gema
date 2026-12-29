// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plan_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$activePlanRecordHash() => r'329f62f79fcebd9c117e2c8162637bb7cf6578bb';

/// See also [activePlanRecord].
@ProviderFor(activePlanRecord)
final activePlanRecordProvider = AutoDisposeStreamProvider<MealPlan?>.internal(
  activePlanRecord,
  name: r'activePlanRecordProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$activePlanRecordHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef ActivePlanRecordRef = AutoDisposeStreamProviderRef<MealPlan?>;
String _$activePlanBaseDocHash() => r'9d9e7b1faba761bc886ed8ef8b6b114f12cb46dc';

/// The active plan as imported, with the times written in it.
///
/// Copied from [activePlanBaseDoc].
@ProviderFor(activePlanBaseDoc)
final activePlanBaseDocProvider = AutoDisposeProvider<PlanDoc?>.internal(
  activePlanBaseDoc,
  name: r'activePlanBaseDocProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$activePlanBaseDocHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef ActivePlanBaseDocRef = AutoDisposeProviderRef<PlanDoc?>;
String _$activePlanDocHash() => r'd54dedae8bbf47fc19828136a0ffca47aa4141c9';

/// The active plan with the user's own meal times applied (slots ordered by
/// time). Screens, "Agora/Próxima", recognition and reminders all read this.
///
/// Copied from [activePlanDoc].
@ProviderFor(activePlanDoc)
final activePlanDocProvider = AutoDisposeProvider<PlanDoc?>.internal(
  activePlanDoc,
  name: r'activePlanDocProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$activePlanDocHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef ActivePlanDocRef = AutoDisposeProviderRef<PlanDoc?>;
String _$planHistoryHash() => r'2832898ffa6dc496008886bef62758fe4e64c985';

/// See also [planHistory].
@ProviderFor(planHistory)
final planHistoryProvider = AutoDisposeStreamProvider<List<MealPlan>>.internal(
  planHistory,
  name: r'planHistoryProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$planHistoryHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef PlanHistoryRef = AutoDisposeStreamProviderRef<List<MealPlan>>;
String _$planHistoricalMealsHash() =>
    r'6eb36dd5056a0f7ae8ed66425317d410de53c7b7';

/// See also [planHistoricalMeals].
@ProviderFor(planHistoricalMeals)
final planHistoricalMealsProvider =
    AutoDisposeStreamProvider<List<Meal>>.internal(
  planHistoricalMeals,
  name: r'planHistoricalMealsProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$planHistoricalMealsHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef PlanHistoricalMealsRef = AutoDisposeStreamProviderRef<List<Meal>>;
String _$todayPlanSlotsHash() => r'ab8e638e75eef86f254a2bc521e3a953b5d02c43';

/// See also [todayPlanSlots].
@ProviderFor(todayPlanSlots)
final todayPlanSlotsProvider =
    AutoDisposeProvider<List<ResolvedSlotState>>.internal(
  todayPlanSlots,
  name: r'todayPlanSlotsProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$todayPlanSlotsHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef TodayPlanSlotsRef = AutoDisposeProviderRef<List<ResolvedSlotState>>;
String _$homeHighlightSlotHash() => r'6a6d80f987ab6b26da5332ceaae8df2bbbbea9bd';

/// See also [homeHighlightSlot].
@ProviderFor(homeHighlightSlot)
final homeHighlightSlotProvider =
    AutoDisposeProvider<ResolvedSlotState?>.internal(
  homeHighlightSlot,
  name: r'homeHighlightSlotProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$homeHighlightSlotHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef HomeHighlightSlotRef = AutoDisposeProviderRef<ResolvedSlotState?>;
String _$planNotifierHash() => r'9e2636a760ff61f7b91c7e7893f0c31039992c7f';

/// See also [PlanNotifier].
@ProviderFor(PlanNotifier)
final planNotifierProvider =
    AutoDisposeAsyncNotifierProvider<PlanNotifier, MealPlan?>.internal(
  PlanNotifier.new,
  name: r'planNotifierProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$planNotifierHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef _$PlanNotifier = AutoDisposeAsyncNotifier<MealPlan?>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member
