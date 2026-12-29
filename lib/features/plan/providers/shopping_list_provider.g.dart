// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shopping_list_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$latestShoppingListHash() =>
    r'006864b42038191e9dd8015d2092ad426dbbd8d8';

/// See also [latestShoppingList].
@ProviderFor(latestShoppingList)
final latestShoppingListProvider =
    AutoDisposeStreamProvider<ShoppingList?>.internal(
  latestShoppingList,
  name: r'latestShoppingListProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$latestShoppingListHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef LatestShoppingListRef = AutoDisposeStreamProviderRef<ShoppingList?>;
String _$shoppingListNotifierHash() =>
    r'6b2f1b8398a45c5fd4a2d553c48d1e58218b8ca8';

/// See also [ShoppingListNotifier].
@ProviderFor(ShoppingListNotifier)
final shoppingListNotifierProvider = AutoDisposeAsyncNotifierProvider<
    ShoppingListNotifier, ShoppingList?>.internal(
  ShoppingListNotifier.new,
  name: r'shoppingListNotifierProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$shoppingListNotifierHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef _$ShoppingListNotifier = AutoDisposeAsyncNotifier<ShoppingList?>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member
