// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'current_day_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$currentDayHash() => r'116a1625b48222dd81f84542af0e27a96aa813c5';

/// Emits the current local calendar day (00:00:00), automatically rolls over
/// at local midnight, and revalidates whenever the app resumes.
///
/// Copied from [CurrentDay].
@ProviderFor(CurrentDay)
final currentDayProvider =
    AutoDisposeNotifierProvider<CurrentDay, DateTime>.internal(
  CurrentDay.new,
  name: r'currentDayProvider',
  debugGetCreateSourceHash:
      const bool.fromEnvironment('dart.vm.product') ? null : _$currentDayHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef _$CurrentDay = AutoDisposeNotifier<DateTime>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member
