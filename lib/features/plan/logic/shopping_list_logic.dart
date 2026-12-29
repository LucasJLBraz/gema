import 'dart:convert';

import '../../../core/utils/text_normalization.dart';
import '../models/meal_plan.dart';
import '../models/shopping_list.dart';
import 'market_catalog.dart';
import 'plan_logic.dart';

const int minShoppingDays = 1;
const int maxShoppingDays = 14;
const int defaultShoppingDays = 7;
const double shoppingFloatTolerance = 1e-6;

const List<String> shoppingAisleOrder = [
  'padaria',
  'hortifruti',
  'acougue',
  'laticinios',
  'mercearia',
  'outros',
];

const Map<String, String> shoppingAisleLabels = {
  'padaria': 'Padaria',
  'hortifruti': 'Hortifruti',
  'acougue': 'Açougue',
  'laticinios': 'Laticínios',
  'mercearia': 'Mercearia',
  'outros': 'Outros',
};

const _nonPluralizedUnitAbbrevs = <String>{
  'un',
  'un.',
  'g',
  'kg',
  'mg',
  'ml',
  'l',
  'cx',
  'pct',
  'dz',
};

const _irregularUnitPlurals = <String, String>{
  'pão': 'pães',
  'colher': 'colheres',
  'limão': 'limões',
  'mamão': 'mamões',
  'melão': 'melões',
};

String normalizeAisle(String aisle) =>
    shoppingAisleLabels.containsKey(aisle) ? aisle : 'outros';

String aisleLabel(String aisle) => shoppingAisleLabels[aisle] ?? 'Outros';

DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

DateTime defaultShoppingStartsOn(DateTime now) =>
    DateTime(now.year, now.month, now.day + 1);

class ShoppingGroupConfig {
  const ShoppingGroupConfig({
    required this.optionIds,
    this.days,
    this.optionDays,
  });

  final List<String> optionIds;

  /// Only set for optional groups (`min == 0`); mandatory groups use the
  /// parent variant's day count.
  final int? days;

  /// Days per chosen option (option id -> days). Only set with 2+ options,
  /// each at least 1, summing to the group's days. Null splits evenly.
  final Map<String, int>? optionDays;

  ShoppingGroupConfig copyWith({
    List<String>? optionIds,
    int? days,
    bool clearDays = false,
    Map<String, int>? optionDays,
    bool clearOptionDays = false,
  }) {
    return ShoppingGroupConfig(
      optionIds: optionIds ?? this.optionIds,
      days: clearDays ? null : (days ?? this.days),
      optionDays: clearOptionDays ? null : (optionDays ?? this.optionDays),
    );
  }

  /// This config, with [optionDays] dropped unless they still split
  /// [groupDays] across the chosen options.
  ShoppingGroupConfig withValidOptionDays(int groupDays) {
    if (optionDays == null ||
        _optionDaysValid(optionDays, optionIds, groupDays)) {
      return this;
    }
    return copyWith(clearOptionDays: true);
  }

  Map<String, dynamic> toJson() => {
    'optionIds': optionIds,
    if (days != null) 'days': days,
    if (optionDays != null) 'optionDays': optionDays,
  };
}

bool _optionDaysValid(
  Map<String, int>? optionDays,
  List<String> optionIds,
  int groupDays,
) {
  if (optionDays == null) return false;
  final ids = optionIds.toSet();
  if (ids.length < 2 || optionDays.length != ids.length) return false;
  var sum = 0;
  for (final id in ids) {
    final d = optionDays[id];
    if (d == null || d < 1) return false;
    sum += d;
  }
  return sum == groupDays;
}

class ShoppingSlotConfig {
  const ShoppingSlotConfig({
    required this.variantDays,
    required this.groupsByVariant,
  });

  final Map<String, int> variantDays;
  final Map<String, Map<String, ShoppingGroupConfig>> groupsByVariant;

  int daysForVariant(String variantId) => variantDays[variantId] ?? 0;

  ShoppingSlotConfig copyWith({
    Map<String, int>? variantDays,
    Map<String, Map<String, ShoppingGroupConfig>>? groupsByVariant,
  }) {
    return ShoppingSlotConfig(
      variantDays: variantDays ?? this.variantDays,
      groupsByVariant: groupsByVariant ?? this.groupsByVariant,
    );
  }

  Map<String, dynamic> toJson() => {
    'variantDays': variantDays,
    'groupsByVariant': {
      for (final entry in groupsByVariant.entries)
        entry.key: {
          for (final g in entry.value.entries) g.key: g.value.toJson(),
        },
    },
  };
}

class ShoppingConfig {
  const ShoppingConfig({
    required this.startsOn,
    required this.days,
    required this.slots,
    this.marketChoices = const {},
  });

  final DateTime startsOn;
  final int days;
  final Map<String, ShoppingSlotConfig> slots;

  /// Generic plan food id -> chosen market product ids. Absent foods use the
  /// defaults from [defaultMarketChoices].
  final Map<String, List<String>> marketChoices;

  ShoppingConfig copyWith({
    DateTime? startsOn,
    int? days,
    Map<String, ShoppingSlotConfig>? slots,
    Map<String, List<String>>? marketChoices,
  }) {
    return ShoppingConfig(
      startsOn: startsOn ?? this.startsOn,
      days: days ?? this.days,
      slots: slots ?? this.slots,
      marketChoices: marketChoices ?? this.marketChoices,
    );
  }

  /// This config with [productIds] chosen for generic food [foodId].
  ShoppingConfig withMarketChoice(String foodId, List<String> productIds) {
    return copyWith(
      marketChoices: Map.unmodifiable({
        ...marketChoices,
        foodId: List<String>.unmodifiable(productIds),
      }),
    );
  }

  Map<String, dynamic> toJson() => {
    'startsOn': _formatIsoDate(startsOn),
    'days': days,
    'slots': {
      for (final entry in slots.entries) entry.key: entry.value.toJson(),
    },
    if (marketChoices.isNotEmpty) 'marketChoices': marketChoices,
  };

  String toJsonString() => jsonEncode(toJson());
}

class ShoppingConfigSuggestion {
  const ShoppingConfigSuggestion({
    required this.config,
    required this.reusedPrevious,
  });

  final ShoppingConfig config;
  final bool reusedPrevious;
}

class IndexedShoppingItem {
  const IndexedShoppingItem({required this.index, required this.item});

  final int index;
  final ShoppingItem item;
}

class ShoppingAisleGroup {
  const ShoppingAisleGroup({
    required this.aisle,
    required this.label,
    required this.items,
  });

  final String aisle;
  final String label;
  final List<IndexedShoppingItem> items;
}

/// Builds a fresh default configuration from [plan] and optional per-slot
/// [initialSelections]:
/// - 7 days starting tomorrow;
/// - all days on the initial variant of each slot;
/// - initial selection option per group;
/// - optional groups (`min == 0`): all variant days if `default` is non-empty,
///   otherwise 0.
ShoppingConfig buildDefaultShoppingConfig({
  required PlanDoc plan,
  required DateTime now,
  Map<String, PlanSelection>? initialSelections,
  int days = defaultShoppingDays,
}) {
  final clampedDays = days.clamp(minShoppingDays, maxShoppingDays);
  final startsOn = defaultShoppingStartsOn(now);
  final slotsMap = <String, ShoppingSlotConfig>{};

  for (final slot in plan.slots) {
    final initialSel =
        initialSelections?[slot.id] ??
        defaultSelectionForVariant(slot.variants.first);
    final initialVariant =
        slot.variantById(initialSel.variantId) ?? slot.variants.first;

    final variantDays = <String, int>{
      for (final v in slot.variants)
        v.id: v.id == initialVariant.id ? clampedDays : 0,
    };

    final groupsByVariant = <String, Map<String, ShoppingGroupConfig>>{};
    for (final variant in slot.variants) {
      final isInitialVariant = variant.id == initialVariant.id;
      final vDays = variantDays[variant.id]!;
      final groupsMap = <String, ShoppingGroupConfig>{};

      for (final group in variant.groups) {
        final rawInitial = isInitialVariant
            ? (initialSel.groups[group.id] ?? const <String>[])
            : const <String>[];
        var chosen = [
          for (final id in rawInitial)
            if (group.optionById(id) != null) id,
        ];
        if (chosen.isEmpty) {
          chosen = [
            for (final id in group.defaultOptionIds)
              if (group.optionById(id) != null) id,
          ];
        }
        if (chosen.isEmpty && group.min >= 1 && group.options.isNotEmpty) {
          chosen = [group.options.first.id];
        }

        if (group.min == 0) {
          final optDays = group.defaultOptionIds.isNotEmpty ? vDays : 0;
          if (optDays > 0 && chosen.isEmpty && group.options.isNotEmpty) {
            chosen = [group.options.first.id];
          }
          groupsMap[group.id] = ShoppingGroupConfig(
            optionIds: List.unmodifiable(chosen),
            days: optDays,
          );
        } else {
          groupsMap[group.id] = ShoppingGroupConfig(
            optionIds: List.unmodifiable(chosen),
          );
        }
      }

      groupsByVariant[variant.id] = Map.unmodifiable(groupsMap);
    }

    slotsMap[slot.id] = ShoppingSlotConfig(
      variantDays: Map.unmodifiable(variantDays),
      groupsByVariant: Map.unmodifiable(groupsByVariant),
    );
  }

  return ShoppingConfig(
    startsOn: startsOn,
    days: clampedDays,
    slots: Map.unmodifiable(slotsMap),
  );
}

/// Attempts to parse and reuse [previousList]'s `configJson` if it is still
/// structurally compatible with [plan]. Updates `startsOn` to tomorrow
/// relative to [now]. Returns `null` when incompatible or malformed.
ShoppingConfig? tryReusePreviousShoppingConfig({
  required PlanDoc plan,
  required ShoppingList? previousList,
  required DateTime now,
}) {
  if (previousList == null) return null;
  return parseShoppingConfigJson(
    plan: plan,
    configJson: previousList.configJson,
    startsOn: defaultShoppingStartsOn(now),
  );
}

/// The configuration a saved list was generated from, or `null` when the list
/// belongs to another plan or its `configJson` is malformed.
ShoppingConfig? shoppingConfigForList({
  required PlanDoc plan,
  required ShoppingList list,
}) {
  if (list.planRef != plan.ref) return null;
  return parseShoppingConfigJson(
    plan: plan,
    configJson: list.configJson,
    startsOn: list.startsOn,
  );
}

/// Parses [configJson] against [plan]. Returns `null` when malformed or
/// structurally incompatible. An inconsistent `optionDays` is dropped for its
/// group only; unknown market product ids are ignored.
ShoppingConfig? parseShoppingConfigJson({
  required PlanDoc plan,
  required String configJson,
  required DateTime startsOn,
}) {
  if (configJson.trim().isEmpty) return null;

  final Object? decoded;
  try {
    decoded = jsonDecode(configJson);
  } catch (_) {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;

  final days = decoded['days'];
  if (days is! int || days < minShoppingDays || days > maxShoppingDays) {
    return null;
  }

  final rawSlots = decoded['slots'];
  if (rawSlots is! Map<String, dynamic>) return null;

  final expectedSlotIds = {for (final s in plan.slots) s.id};
  if (rawSlots.keys.toSet().length != expectedSlotIds.length ||
      !rawSlots.keys.toSet().containsAll(expectedSlotIds)) {
    return null;
  }

  final parsedSlots = <String, ShoppingSlotConfig>{};
  for (final slot in plan.slots) {
    final rawSlot = rawSlots[slot.id];
    if (rawSlot is! Map<String, dynamic>) return null;

    final rawVariantDays = rawSlot['variantDays'];
    final rawGroupsByVariant = rawSlot['groupsByVariant'];
    if (rawVariantDays is! Map<String, dynamic> ||
        rawGroupsByVariant is! Map<String, dynamic>) {
      return null;
    }

    final expectedVariantIds = {for (final v in slot.variants) v.id};
    if (rawVariantDays.keys.toSet().length != expectedVariantIds.length ||
        !rawVariantDays.keys.toSet().containsAll(expectedVariantIds) ||
        rawGroupsByVariant.keys.toSet().length != expectedVariantIds.length ||
        !rawGroupsByVariant.keys.toSet().containsAll(expectedVariantIds)) {
      return null;
    }

    final variantDays = <String, int>{};
    var sumDays = 0;
    for (final variant in slot.variants) {
      final vDays = rawVariantDays[variant.id];
      if (vDays is! int || vDays < 0 || vDays > days) return null;
      variantDays[variant.id] = vDays;
      sumDays += vDays;
    }
    if (sumDays != days) return null;

    final groupsByVariant = <String, Map<String, ShoppingGroupConfig>>{};
    for (final variant in slot.variants) {
      final vDays = variantDays[variant.id]!;
      final rawGroups = rawGroupsByVariant[variant.id];
      if (rawGroups is! Map<String, dynamic>) return null;

      final expectedGroupIds = {for (final g in variant.groups) g.id};
      if (rawGroups.keys.toSet().length != expectedGroupIds.length ||
          !rawGroups.keys.toSet().containsAll(expectedGroupIds)) {
        return null;
      }

      final parsedGroups = <String, ShoppingGroupConfig>{};
      for (final group in variant.groups) {
        final rawGroup = rawGroups[group.id];
        if (rawGroup is! Map<String, dynamic>) return null;

        final rawOptionIds = rawGroup['optionIds'];
        if (rawOptionIds is! List) return null;

        final validOptionIds = <String>[];
        for (final rawId in rawOptionIds) {
          if (rawId is! String || group.optionById(rawId) == null) {
            return null;
          }
          if (!validOptionIds.contains(rawId)) {
            validOptionIds.add(rawId);
          }
        }

        final rawOptionDays = rawGroup['optionDays'];
        Map<String, int>? optionDays;
        if (rawOptionDays is Map<String, dynamic> &&
            rawOptionDays.values.every((v) => v is int)) {
          optionDays = {
            for (final e in rawOptionDays.entries) e.key: e.value as int,
          };
        }

        if (group.min >= 1) {
          if (vDays > 0 && validOptionIds.isEmpty) return null;
          parsedGroups[group.id] = ShoppingGroupConfig(
            optionIds: List.unmodifiable(validOptionIds),
          ).copyWith(optionDays: optionDays).withValidOptionDays(vDays);
        } else {
          final optDays = rawGroup['days'];
          if (optDays is! int || optDays < 0 || optDays > vDays) return null;
          if (optDays > 0 && validOptionIds.isEmpty) return null;
          parsedGroups[group.id] = ShoppingGroupConfig(
            optionIds: List.unmodifiable(validOptionIds),
            days: optDays,
          ).copyWith(optionDays: optionDays).withValidOptionDays(optDays);
        }
      }
      groupsByVariant[variant.id] = Map.unmodifiable(parsedGroups);
    }

    parsedSlots[slot.id] = ShoppingSlotConfig(
      variantDays: Map.unmodifiable(variantDays),
      groupsByVariant: Map.unmodifiable(groupsByVariant),
    );
  }

  final marketChoices = <String, List<String>>{};
  final rawMarket = decoded['marketChoices'];
  if (rawMarket is Map<String, dynamic>) {
    for (final entry in rawMarket.entries) {
      final food = plan.foods[entry.key];
      final family = food == null ? null : detectMarketFamily(food);
      final raw = entry.value;
      if (family == null || raw is! List) continue;
      final allowed = marketFamilies[family]!.productIds;
      final ids = [
        for (final id in allowed)
          if (raw.contains(id)) id,
      ];
      if (ids.isNotEmpty) marketChoices[entry.key] = List.unmodifiable(ids);
    }
  }

  return ShoppingConfig(
    startsOn: startsOn,
    days: days,
    slots: Map.unmodifiable(parsedSlots),
    marketChoices: Map.unmodifiable(marketChoices),
  );
}

/// Suggests an initial [ShoppingConfig], reusing [previousList]'s
/// configuration when it is still compatible with [plan], or falling back to
/// defaults derived from [plan] and [initialSelections].
ShoppingConfigSuggestion suggestShoppingConfig({
  required PlanDoc plan,
  required DateTime now,
  Map<String, PlanSelection>? initialSelections,
  ShoppingList? previousList,
}) {
  final reused = tryReusePreviousShoppingConfig(
    plan: plan,
    previousList: previousList,
    now: now,
  );
  if (reused != null) {
    return ShoppingConfigSuggestion(config: reused, reusedPrevious: true);
  }
  return ShoppingConfigSuggestion(
    config: applyVariety(
      buildDefaultShoppingConfig(
        plan: plan,
        now: now,
        initialSelections: initialSelections,
      ),
      plan,
      2,
    ),
    reusedPrevious: false,
  );
}

/// Updates the total [newDays] (1..14) while preserving variant day sums and
/// keeping optional group day counts within each variant's days.
ShoppingConfig updateShoppingConfigDays({
  required ShoppingConfig config,
  required PlanDoc plan,
  required int newDays,
}) {
  final clampedDays = newDays.clamp(minShoppingDays, maxShoppingDays);
  if (clampedDays == config.days) return config;

  final updatedSlots = <String, ShoppingSlotConfig>{};
  for (final slot in plan.slots) {
    final slotCfg = config.slots[slot.id];
    if (slotCfg == null) continue;

    final nextVariantDays = Map<String, int>.of(slotCfg.variantDays);
    if (slot.variants.length == 1) {
      nextVariantDays[slot.variants.first.id] = clampedDays;
    } else {
      var currentSum = 0;
      for (final v in slot.variants) {
        currentSum += nextVariantDays[v.id] ?? 0;
      }
      final diff = clampedDays - currentSum;
      if (diff > 0) {
        // Add extra days to the first variant that already has days (or first variant).
        final target = slot.variants.firstWhere(
          (v) => (nextVariantDays[v.id] ?? 0) > 0,
          orElse: () => slot.variants.first,
        );
        nextVariantDays[target.id] = (nextVariantDays[target.id] ?? 0) + diff;
      } else if (diff < 0) {
        var remainingToRemove = -diff;
        for (var i = slot.variants.length - 1; i >= 0; i--) {
          if (remainingToRemove == 0) break;
          final vId = slot.variants[i].id;
          final current = nextVariantDays[vId] ?? 0;
          if (current <= 0) continue;
          final take = current < remainingToRemove
              ? current
              : remainingToRemove;
          nextVariantDays[vId] = current - take;
          remainingToRemove -= take;
        }
      }
    }

    final nextGroupsByVariant = <String, Map<String, ShoppingGroupConfig>>{};
    for (final variant in slot.variants) {
      final oldVDays = slotCfg.daysForVariant(variant.id);
      final newVDays = nextVariantDays[variant.id] ?? 0;
      final existingGroups = slotCfg.groupsByVariant[variant.id] ?? const {};
      final updatedGroups = <String, ShoppingGroupConfig>{};

      for (final group in variant.groups) {
        final gCfg = existingGroups[group.id];
        if (gCfg == null) continue;
        if (group.min == 0) {
          final oldOptDays = gCfg.days ?? 0;
          // If optional group was previously set to all variant days, keep it
          // aligned when expanding; always clamp to [0, newVDays].
          final int nextOptDays;
          if (oldVDays > 0 && oldOptDays == oldVDays) {
            nextOptDays = newVDays;
          } else {
            nextOptDays = oldOptDays.clamp(0, newVDays);
          }
          updatedGroups[group.id] = gCfg
              .copyWith(days: nextOptDays)
              .withValidOptionDays(nextOptDays);
        } else {
          updatedGroups[group.id] = gCfg.withValidOptionDays(newVDays);
        }
      }
      nextGroupsByVariant[variant.id] = Map.unmodifiable(updatedGroups);
    }

    updatedSlots[slot.id] = ShoppingSlotConfig(
      variantDays: Map.unmodifiable(nextVariantDays),
      groupsByVariant: Map.unmodifiable(nextGroupsByVariant),
    );
  }

  return config.copyWith(
    days: clampedDays,
    slots: Map.unmodifiable(updatedSlots),
  );
}

/// Adjusts [targetVariantId]'s days by [delta] (+1 or -1) within [slot],
/// balancing against another variant so the sum stays equal to `config.days`.
ShoppingConfig adjustSlotVariantDays({
  required ShoppingConfig config,
  required PlanSlot slot,
  required String targetVariantId,
  required int delta,
}) {
  if (slot.variants.length <= 1 || delta == 0) return config;
  final slotCfg = config.slots[slot.id];
  if (slotCfg == null) return config;

  final current = slotCfg.daysForVariant(targetVariantId);
  final nextTarget = current + delta;
  if (nextTarget < 0 || nextTarget > config.days) return config;

  final nextVariantDays = Map<String, int>.of(slotCfg.variantDays);
  if (delta > 0) {
    // Borrow `delta` days from other variants with > 0 days (from last to first).
    var need = delta;
    for (var i = slot.variants.length - 1; i >= 0 && need > 0; i--) {
      final vId = slot.variants[i].id;
      if (vId == targetVariantId) continue;
      final avail = nextVariantDays[vId] ?? 0;
      if (avail <= 0) continue;
      final take = avail < need ? avail : need;
      nextVariantDays[vId] = avail - take;
      need -= take;
    }
    if (need > 0) return config;
    nextVariantDays[targetVariantId] = nextTarget;
  } else {
    // Give `-delta` days to the first other variant.
    final donor = slot.variants.firstWhere((v) => v.id != targetVariantId);
    nextVariantDays[targetVariantId] = nextTarget;
    nextVariantDays[donor.id] = (nextVariantDays[donor.id] ?? 0) - delta;
  }

  final nextGroupsByVariant = <String, Map<String, ShoppingGroupConfig>>{};
  for (final variant in slot.variants) {
    final oldVDays = slotCfg.daysForVariant(variant.id);
    final newVDays = nextVariantDays[variant.id] ?? 0;
    final existingGroups = slotCfg.groupsByVariant[variant.id] ?? const {};
    final updatedGroups = <String, ShoppingGroupConfig>{};

    for (final group in variant.groups) {
      final gCfg = existingGroups[group.id];
      if (gCfg == null) continue;
      if (group.min == 0) {
        var optDays = (gCfg.days ?? 0).clamp(0, newVDays);
        var optIds = gCfg.optionIds;
        if (oldVDays == 0 &&
            newVDays > 0 &&
            group.defaultOptionIds.isNotEmpty) {
          optDays = newVDays;
          if (optIds.isEmpty) {
            optIds = List.unmodifiable(group.defaultOptionIds);
          }
        }
        updatedGroups[group.id] = gCfg
            .copyWith(optionIds: optIds, days: optDays)
            .withValidOptionDays(optDays);
      } else {
        var optIds = gCfg.optionIds;
        if (newVDays > 0 && optIds.isEmpty) {
          optIds = group.defaultOptionIds.isNotEmpty
              ? List.unmodifiable(group.defaultOptionIds)
              : (group.options.isNotEmpty
                    ? [group.options.first.id]
                    : const []);
        }
        updatedGroups[group.id] = gCfg
            .copyWith(optionIds: optIds)
            .withValidOptionDays(newVDays);
      }
    }
    nextGroupsByVariant[variant.id] = Map.unmodifiable(updatedGroups);
  }

  final nextSlots = Map<String, ShoppingSlotConfig>.of(config.slots);
  nextSlots[slot.id] = ShoppingSlotConfig(
    variantDays: Map.unmodifiable(nextVariantDays),
    groupsByVariant: Map.unmodifiable(nextGroupsByVariant),
  );
  return config.copyWith(slots: Map.unmodifiable(nextSlots));
}

/// Chosen options of [group] in plan order.
List<PlanOption> _chosenOptions(PlanGroup group, ShoppingGroupConfig config) {
  final chosen = config.optionIds.toSet();
  return [
    for (final opt in group.options)
      if (chosen.contains(opt.id)) opt,
  ];
}

/// Identifies what an option is made of. "2 porções" and "3 porções" of fruit
/// share it: they differ in amount, so alternating them adds no variety.
String _optionFoods(PlanOption option) =>
    (option.items.map((i) => i.foodId).toList()..sort()).join('|');

int _distinctFoods(Iterable<PlanOption> options) =>
    options.map(_optionFoods).toSet().length;

/// Days of each chosen option of [group] (plan order): the explicit
/// `optionDays` when they still add up to [groupDays], an even split otherwise.
List<int> groupOptionDays({
  required PlanGroup group,
  required ShoppingGroupConfig config,
  required int groupDays,
}) {
  final chosen = _chosenOptions(group, config);
  if (_optionDaysValid(config.optionDays, [
    for (final o in chosen) o.id,
  ], groupDays)) {
    return [for (final o in chosen) config.optionDays![o.id]!];
  }
  return distributeDaysAcrossOptions(groupDays, chosen.length);
}

/// Moves one day between the chosen options of [group]. `+1` takes it from the
/// option with most days (it keeps at least 1); `-1` gives it to the next
/// chosen option. Returns [config] unchanged when the move is not possible.
ShoppingGroupConfig adjustGroupOptionDays({
  required PlanGroup group,
  required ShoppingGroupConfig config,
  required int groupDays,
  required String optionId,
  required int delta,
}) {
  final chosen = _chosenOptions(group, config);
  final index = chosen.indexWhere((o) => o.id == optionId);
  if (chosen.length < 2 || index < 0 || delta == 0) return config;
  final days = groupOptionDays(
    group: group,
    config: config,
    groupDays: groupDays,
  );
  if (days.length != chosen.length ||
      days.fold(0, (a, b) => a + b) != groupDays) {
    return config;
  }

  if (delta > 0) {
    var donor = -1;
    for (var i = 0; i < days.length; i++) {
      if (i == index || days[i] <= 1) continue;
      if (donor < 0 || days[i] > days[donor]) donor = i;
    }
    if (donor < 0) return config;
    days[donor]--;
    days[index]++;
  } else {
    if (days[index] <= 1) return config;
    days[index]--;
    days[(index + 1) % days.length]++;
  }
  return config.copyWith(
    optionDays: {for (var i = 0; i < chosen.length; i++) chosen[i].id: days[i]},
  );
}

/// Applies a variety level of [n] options per mandatory group with 2+ options:
/// keeps the first option currently chosen and completes in plan order, up to
/// [n] (limited by the group's days and number of options).
ShoppingConfig applyVariety(ShoppingConfig config, PlanDoc plan, int n) {
  final nextSlots = <String, ShoppingSlotConfig>{};
  for (final slot in plan.slots) {
    final slotCfg = config.slots[slot.id];
    if (slotCfg == null) continue;
    final nextGroupsByVariant = <String, Map<String, ShoppingGroupConfig>>{};
    for (final variant in slot.variants) {
      final vDays = slotCfg.daysForVariant(variant.id);
      final groups = Map<String, ShoppingGroupConfig>.of(
        slotCfg.groupsByVariant[variant.id] ?? const {},
      );
      if (vDays > 0) {
        for (final group in variant.groups) {
          final gCfg = groups[group.id];
          final distinct = _distinctFoods(group.options);
          if (gCfg == null || group.min < 1 || distinct < 2) continue;
          final count = [n, vDays, distinct].reduce((a, b) => a < b ? a : b);
          final current = _chosenOptions(group, gCfg);
          final first = current.isEmpty ? group.options.first : current.first;
          final picked = <String>{first.id};
          final foods = <String>{_optionFoods(first)};
          for (final opt in group.options) {
            if (picked.length >= count) break;
            if (foods.add(_optionFoods(opt))) picked.add(opt.id);
          }
          groups[group.id] = ShoppingGroupConfig(
            optionIds: List.unmodifiable([
              for (final opt in group.options)
                if (picked.contains(opt.id)) opt.id,
            ]),
          );
        }
      }
      nextGroupsByVariant[variant.id] = Map.unmodifiable(groups);
    }
    nextSlots[slot.id] = slotCfg.copyWith(
      groupsByVariant: Map.unmodifiable(nextGroupsByVariant),
    );
  }
  return config.copyWith(slots: Map.unmodifiable(nextSlots));
}

/// Variety level (1 to 3) of [config]: [level] is the one every mandatory
/// group with 2+ options is at, or null when mixed. [available] is false
/// when the plan has no such group in use.
({bool available, int? level}) shoppingVariety(
  ShoppingConfig config,
  PlanDoc plan,
) {
  final counts = <(int, int, int)>[]; // chosen, group days, options
  for (final slot in plan.slots) {
    final slotCfg = config.slots[slot.id];
    if (slotCfg == null) continue;
    for (final variant in slot.variants) {
      final vDays = slotCfg.daysForVariant(variant.id);
      if (vDays <= 0) continue;
      for (final group in variant.groups) {
        final gCfg = slotCfg.groupsByVariant[variant.id]?[group.id];
        final distinct = _distinctFoods(group.options);
        if (gCfg == null || group.min < 1 || distinct < 2) continue;
        counts.add((
          _distinctFoods(_chosenOptions(group, gCfg)),
          vDays,
          distinct,
        ));
      }
    }
  }
  if (counts.isEmpty) return (available: false, level: null);
  for (var n = 1; n <= 3; n++) {
    if (counts.every((c) {
      final want = [n, c.$2, c.$3].reduce((a, b) => a < b ? a : b);
      return c.$1 == want;
    })) {
      return (available: true, level: n);
    }
  }
  return (available: true, level: null);
}

/// Validates [config] against [plan]. Returns `null` when valid, or a
/// descriptive Portuguese error string.
String? validateShoppingConfig({
  required ShoppingConfig config,
  required PlanDoc plan,
}) {
  if (config.days < minShoppingDays || config.days > maxShoppingDays) {
    return 'O período deve ser entre $minShoppingDays e $maxShoppingDays dias.';
  }

  for (final slot in plan.slots) {
    final slotCfg = config.slots[slot.id];
    if (slotCfg == null) {
      return 'Configuração ausente para ${slot.label}.';
    }
    var sum = 0;
    for (final variant in slot.variants) {
      final vDays = slotCfg.daysForVariant(variant.id);
      if (vDays < 0) {
        return 'Dias inválidos em ${slot.label}.';
      }
      sum += vDays;
      if (vDays == 0) continue;

      final groups = slotCfg.groupsByVariant[variant.id] ?? const {};
      for (final group in variant.groups) {
        final gCfg = groups[group.id];
        if (gCfg == null) {
          return 'Grupo ${group.label} ausente em ${slot.label}.';
        }
        if (group.min >= 1 && gCfg.optionIds.isEmpty) {
          return 'Escolha ao menos uma opção em ${slot.label} · ${group.label}.';
        }
        if (group.min == 0) {
          final optDays = gCfg.days ?? 0;
          if (optDays < 0 || optDays > vDays) {
            return 'Dias inválidos em ${slot.label} · ${group.label}.';
          }
          if (optDays > 0 && gCfg.optionIds.isEmpty) {
            return 'Escolha ao menos uma opção para ${slot.label} · ${group.label} ou zere os dias.';
          }
        }
      }
    }
    if (sum != config.days) {
      return 'Os dias das versões de ${slot.label} devem somar ${config.days}.';
    }
  }
  return null;
}

/// Distributes [totalDays] across [optionCount] options in JSON order:
/// option `i` receives `totalDays ~/ optionCount + (i < totalDays % optionCount ? 1 : 0)`.
List<int> distributeDaysAcrossOptions(int totalDays, int optionCount) {
  if (totalDays <= 0 || optionCount <= 0) return const [];
  final base = totalDays ~/ optionCount;
  final rem = totalDays % optionCount;
  return List<int>.generate(
    optionCount,
    (i) => base + (i < rem ? 1 : 0),
    growable: false,
  );
}

/// Food consumption of a configuration, before any rounding.
class _Consumption {
  final grams = <String, double>{};
  final adLibitumDays = <String, int>{};
}

/// Generic plan foods and their families.
Map<String, MarketFamily> _genericFoods(PlanDoc plan) {
  final out = <String, MarketFamily>{};
  for (final food in plan.foods.values) {
    final family = detectMarketFamily(food);
    if (family != null) out[food.id] = family;
  }
  return out;
}

/// Distributes each group's days across its chosen options and sums
/// `days * grams` per food. A generic food keeps its estimated grams even
/// when the plan marks it `ad libitum`.
_Consumption _collectConsumption(
  PlanDoc plan,
  ShoppingConfig config,
  Map<String, MarketFamily> generic,
) {
  final out = _Consumption();
  for (final slot in plan.slots) {
    final slotCfg = config.slots[slot.id];
    if (slotCfg == null) continue;

    for (final variant in slot.variants) {
      final vDays = slotCfg.daysForVariant(variant.id);
      if (vDays <= 0) continue;

      final groupsCfg = slotCfg.groupsByVariant[variant.id] ?? const {};
      for (final group in variant.groups) {
        final gCfg = groupsCfg[group.id];
        if (gCfg == null) continue;

        final groupDays = group.min == 0
            ? (gCfg.days ?? 0).clamp(0, vDays)
            : vDays;
        if (groupDays <= 0) continue;

        final chosenOptions = _chosenOptions(group, gCfg);
        if (chosenOptions.isEmpty) continue;

        final distribution = groupOptionDays(
          group: group,
          config: gCfg,
          groupDays: groupDays,
        );
        for (var i = 0; i < chosenOptions.length; i++) {
          final optDays = distribution[i];
          if (optDays <= 0) continue;
          for (final item in chosenOptions[i].items) {
            final food = plan.foods[item.foodId];
            if (food == null) continue;
            if (food.purchase.adLibitum && !generic.containsKey(food.id)) {
              out.adLibitumDays[food.id] =
                  (out.adLibitumDays[food.id] ?? 0) + optDays;
            } else {
              out.grams[food.id] =
                  (out.grams[food.id] ?? 0.0) + optDays * item.grams;
            }
          }
        }
      }
    }
  }
  return out;
}

/// Products chosen for generic [food]: the saved choice (unknown ids ignored)
/// or the defaults. Empty for a concrete food.
List<String> resolveMarketChoices({
  required PlanDoc plan,
  required ShoppingConfig config,
  required PlanFood food,
}) {
  final family = detectMarketFamily(food);
  if (family == null) return const [];
  final saved = config.marketChoices[food.id];
  if (saved != null) {
    final ids = [
      for (final id in marketFamilies[family]!.productIds)
        if (saved.contains(id)) id,
    ];
    if (ids.isNotEmpty) return ids;
  }
  return defaultMarketChoices(plan, food, family);
}

/// A generic plan food the configuration consumes.
class MarketFoodNeed {
  const MarketFoodNeed({
    required this.food,
    required this.family,
    required this.consumedGrams,
    required this.choices,
  });

  final PlanFood food;
  final MarketFamily family;

  /// Total grams (ml for juice) the plan eats over the period.
  final double consumedGrams;
  final List<String> choices;
}

/// Generic foods consumed by [config], in plan food order.
List<MarketFoodNeed> marketFoodsInUse({
  required PlanDoc plan,
  required ShoppingConfig config,
}) {
  final generic = _genericFoods(plan);
  final consumption = _collectConsumption(plan, config, generic);
  return [
    for (final entry in generic.entries)
      if ((consumption.grams[entry.key] ?? 0) > 0)
        MarketFoodNeed(
          food: plan.foods[entry.key]!,
          family: entry.value,
          consumedGrams: consumption.grams[entry.key]!,
          choices: resolveMarketChoices(
            plan: plan,
            config: config,
            food: plan.foods[entry.key]!,
          ),
        ),
  ];
}

double _portionGrams(PlanFood food) {
  final purchase = food.purchase;
  if (normalizeText(purchase.unit ?? '') == 'porcao' &&
      (purchase.gramsPerUnit ?? 0) > 0) {
    return purchase.gramsPerUnit!;
  }
  return marketDefaultPortionGrams;
}

int _ceilPositive(double value) {
  final n = (value - shoppingFloatTolerance).ceil();
  return n < 1 ? 1 : n;
}

/// Adds the need of generic [food] to [need], in each product's own measure
/// (units when the product is counted, grams when bought by weight).
void _allocateMarket({
  required PlanFood food,
  required MarketFamily family,
  required double consumed,
  required List<String> choices,
  required Map<String, double> need,
}) {
  if (choices.isEmpty || consumed <= 0) return;
  final products = [for (final id in choices) marketProducts[id]!];
  void addGrams(MarketProduct p, double grams) {
    need[p.id] =
        (need[p.id] ?? 0) + (p.isUnit ? grams / p.gramsPerUnit! : grams);
  }

  switch (family) {
    case MarketFamily.fruta:
      final portions = _ceilPositive(consumed / _portionGrams(food));
      final split = distributeDaysAcrossOptions(portions, products.length);
      for (var i = 0; i < products.length; i++) {
        final p = products[i];
        final share = split[i];
        if (share <= 0) continue;
        need[p.id] =
            (need[p.id] ?? 0) +
            (p.isUnit
                ? share * (p.unitsPerPortion ?? 1)
                : share * (p.gramsPerPortion ?? marketDefaultPortionGrams));
      }
    case MarketFamily.suco:
      for (final p in products) {
        addGrams(p, consumed / products.length * (p.juiceGramsPerMl ?? 1));
      }
    case MarketFamily.legumes:
    case MarketFamily.salada:
    case MarketFamily.boi:
    case MarketFamily.peixe:
      final each = consumed * food.purchase.rawFactor / products.length;
      for (final p in products) {
        addGrams(p, each);
      }
  }
}

ShoppingItem _marketItem(MarketProduct p, double need, String aisle) {
  final item = ShoppingItem()
    ..foodId = '$marketIdPrefix${p.id}'
    ..name = p.name
    ..aisle = aisle
    ..adLibitum = false
    ..checked = false;
  if (p.isUnit) {
    final units = _ceilPositive(need);
    item
      ..quantity = units.toDouble()
      ..unit = p.unit
      ..grams = units * p.gramsPerUnit!;
  } else {
    item.grams = (_ceilPositive(need / 50.0) * 50).toDouble();
  }
  return item;
}

int _compareShoppingItems(ShoppingItem a, ShoppingItem b) {
  final aisleCmp = shoppingAisleOrder
      .indexOf(normalizeAisle(a.aisle))
      .compareTo(shoppingAisleOrder.indexOf(normalizeAisle(b.aisle)));
  if (aisleCmp != 0) return aisleCmp;
  return normalizeText(a.name).compareTo(normalizeText(b.name));
}

/// Pure calculation of shopping list items per spec §7.3:
/// 1. Distributes each group's days across chosen options (evenly, or by the
///    group's `optionDays`).
/// 2. Sums consumption `dias * grams` per food across all meals (omitting 0).
/// 3. Generic foods ("Fruta", "Legumes") become concrete products, summed per
///    product across foods (`market:<id>` items).
/// 4. Multiplies summed consumption by `raw_factor` only after summing.
/// 5. Applies unit ceiling (with `1e-6` float tolerance), 50 g step ceiling,
///    package ceiling, or `ad_libitum` (no quantity when consumed in >= 1 day).
List<ShoppingItem> buildShoppingItems({
  required PlanDoc plan,
  required ShoppingConfig config,
}) {
  final generic = _genericFoods(plan);
  final consumption = _collectConsumption(plan, config, generic);
  final consumptionGrams = consumption.grams;
  final adLibitumDays = consumption.adLibitumDays;

  final items = <ShoppingItem>[];
  final marketNeed = <String, double>{};
  final marketAisle = <String, String>{};
  final involvedFoodIds = <String>{
    ...consumptionGrams.keys,
    ...adLibitumDays.keys,
  };

  for (final foodId in involvedFoodIds) {
    final food = plan.foods[foodId];
    if (food == null) continue;
    final purchase = food.purchase;
    final aisle = normalizeAisle(purchase.aisle);
    final family = generic[foodId];

    if (family != null) {
      final choices = resolveMarketChoices(
        plan: plan,
        config: config,
        food: food,
      );
      _allocateMarket(
        food: food,
        family: family,
        consumed: consumptionGrams[foodId] ?? 0.0,
        choices: choices,
        need: marketNeed,
      );
      for (final id in choices) {
        marketAisle.putIfAbsent(
          id,
          () => marketFamilies[family]!.aisle ?? aisle,
        );
      }
      continue;
    }

    if (purchase.adLibitum) {
      if ((adLibitumDays[foodId] ?? 0) < 1) continue;
      items.add(
        ShoppingItem()
          ..foodId = food.id
          ..name = food.name
          ..aisle = aisle
          ..grams = null
          ..quantity = null
          ..unit = null
          ..adLibitum = true
          ..checked = false,
      );
      continue;
    }

    final consumed = consumptionGrams[foodId] ?? 0.0;
    if (consumed <= 0) continue;

    final purchaseGrams = consumed * purchase.rawFactor;
    final pack = marketPackFor(food);
    if (pack != null) {
      final double needGrams;
      final int packs;
      if (pack.eggs) {
        final eggs = _ceilPositive(purchaseGrams / purchase.gramsPerUnit!);
        packs = _ceilPositive(eggs * marketEggGrams / pack.grams);
        needGrams = eggs * marketEggGrams;
      } else {
        packs = _ceilPositive(purchaseGrams / pack.grams);
        needGrams = purchaseGrams;
      }
      items.add(
        ShoppingItem()
          ..foodId = food.id
          ..name = pack.name ?? food.name
          ..aisle = aisle
          ..grams = needGrams
          ..quantity = packs.toDouble()
          ..unit = pack.unit
          ..adLibitum = false
          ..checked = false,
      );
    } else if (purchase.unit != null && purchase.gramsPerUnit != null) {
      final rawUnits = purchaseGrams / purchase.gramsPerUnit!;
      final finalUnits = _ceilPositive(rawUnits);
      items.add(
        ShoppingItem()
          ..foodId = food.id
          ..name = food.name
          ..aisle = aisle
          ..grams = purchaseGrams
          ..quantity = finalUnits.toDouble()
          ..unit = purchase.unit
          ..adLibitum = false
          ..checked = false,
      );
    } else {
      final roundedGrams = (_ceilPositive(purchaseGrams / 50.0) * 50)
          .toDouble();
      items.add(
        ShoppingItem()
          ..foodId = food.id
          ..name = food.name
          ..aisle = aisle
          ..grams = roundedGrams
          ..quantity = null
          ..unit = null
          ..adLibitum = false
          ..checked = false,
      );
    }
  }

  for (final entry in marketNeed.entries) {
    if (entry.value <= 0) continue;
    items.add(
      _marketItem(
        marketProducts[entry.key]!,
        entry.value,
        marketAisle[entry.key] ?? 'hortifruti',
      ),
    );
  }

  items.sort(_compareShoppingItems);
  return items;
}

/// Recalculates a saved list after the market choices changed from
/// [oldConfig] to [newConfig], without losing the rest of [items]:
/// manual items stay, recalculated plan items keep `checked`, plan items the
/// new calculation drops leave, and new ones enter unless the old calculation
/// already had them (the user removed those from the list).
List<ShoppingItem> replaceMarketChoices({
  required PlanDoc plan,
  required ShoppingConfig oldConfig,
  required ShoppingConfig newConfig,
  required List<ShoppingItem> items,
}) {
  final oldIds = {
    for (final i in buildShoppingItems(plan: plan, config: oldConfig)) i.foodId,
  };
  // A list saved before the catalog still has the generic food itself: it never
  // had market items, so none of them counts as removed by the user.
  final generic = _genericFoods(plan);
  if (items.any((i) => generic.containsKey(i.foodId))) {
    oldIds.removeWhere((id) => id!.startsWith(marketIdPrefix));
  }
  final checkedById = <String, bool>{
    for (final i in items)
      if (i.foodId != null) i.foodId!: i.checked,
  };

  final result = <ShoppingItem>[];
  for (final item in buildShoppingItems(plan: plan, config: newConfig)) {
    final id = item.foodId!;
    final inList = checkedById.containsKey(id);
    if (!inList && oldIds.contains(id)) continue;
    item.checked = checkedById[id] ?? false;
    result.add(item);
  }
  for (final item in items) {
    if (item.foodId != null) continue;
    result.add(
      ShoppingItem()
        ..foodId = null
        ..name = item.name
        ..aisle = item.aisle
        ..grams = item.grams
        ..quantity = item.quantity
        ..unit = item.unit
        ..adLibitum = item.adLibitum
        ..checked = item.checked,
    );
  }
  return result;
}

/// What the plan asks of generic food [foodId], e.g. `28 porções em 7 dias,
/// 4 por dia` or `2,1 kg em 7 dias`. Null when the food is not consumed.
String? describeMarketNeed({
  required PlanDoc plan,
  required ShoppingConfig config,
  required String foodId,
}) {
  final food = plan.foods[foodId];
  final family = food == null ? null : detectMarketFamily(food);
  final consumed = _collectConsumption(
    plan,
    config,
    _genericFoods(plan),
  ).grams[foodId];
  if (food == null || family == null || consumed == null || consumed <= 0) {
    return null;
  }
  final period = '${config.days} ${config.days == 1 ? 'dia' : 'dias'}';
  switch (family) {
    case MarketFamily.fruta:
      final portions = _ceilPositive(consumed / _portionGrams(food));
      final label = '$portions ${portions == 1 ? 'porção' : 'porções'}';
      if (config.days == 1) return '$label em $period';
      return '$label em $period, ${_formatNumberPt(portions / config.days)} por dia';
    case MarketFamily.suco:
      return '${_formatMl(consumed)} em $period';
    case MarketFamily.legumes:
    case MarketFamily.salada:
    case MarketFamily.boi:
    case MarketFamily.peixe:
      return '${formatGramsForShopping(consumed * food.purchase.rawFactor)} em $period';
  }
}

/// Quantity label (e.g. `7 unidades`) per product id in [productIds] if
/// generic food [foodId] used exactly those products, with the rest of
/// [config] unchanged.
Map<String, String> previewMarketQuantities({
  required PlanDoc plan,
  required ShoppingConfig config,
  required String foodId,
  required List<String> productIds,
}) {
  final items = buildShoppingItems(
    plan: plan,
    config: config.withMarketChoice(foodId, productIds),
  );
  return {
    for (final item in items)
      if (item.foodId!.startsWith(marketIdPrefix))
        item.foodId!.substring(marketIdPrefix.length):
            formatShoppingItemQuantity(item),
  };
}

/// Clones manual items (`foodId == null`) from [previousList] with
/// `checked = false` so they are preserved when regenerating a shopping list.
List<ShoppingItem> extractPreservedManualItems(ShoppingList? previousList) {
  if (previousList == null) return const [];
  return [
    for (final item in previousList.items)
      if (item.foodId == null)
        ShoppingItem()
          ..foodId = null
          ..name = item.name
          ..aisle = normalizeAisle(item.aisle)
          ..grams = item.grams
          ..quantity = item.quantity
          ..unit = item.unit
          ..adLibitum = item.adLibitum
          ..checked = false,
  ];
}

/// Groups [items] by canonical aisle order, placing unchecked items first and
/// checked items at the end of each aisle group while keeping original indices.
List<ShoppingAisleGroup> groupShoppingItemsByAisle(List<ShoppingItem> items) {
  final buckets = <String, List<IndexedShoppingItem>>{};
  for (var i = 0; i < items.length; i++) {
    final aisle = normalizeAisle(items[i].aisle);
    buckets
        .putIfAbsent(aisle, () => <IndexedShoppingItem>[])
        .add(IndexedShoppingItem(index: i, item: items[i]));
  }

  final groups = <ShoppingAisleGroup>[];
  for (final aisle in shoppingAisleOrder) {
    final bucket = buckets[aisle];
    if (bucket == null || bucket.isEmpty) continue;
    final unchecked = [
      for (final entry in bucket)
        if (!entry.item.checked) entry,
    ];
    final checked = [
      for (final entry in bucket)
        if (entry.item.checked) entry,
    ];
    groups.add(
      ShoppingAisleGroup(
        aisle: aisle,
        label: aisleLabel(aisle),
        items: List.unmodifiable([...unchecked, ...checked]),
      ),
    );
  }
  return List.unmodifiable(groups);
}

/// Formats grams: `< 1000 g` as integer grams (e.g. `450 g`),
/// `>= 1000 g` in kg with Portuguese decimal comma (e.g. `1 kg`, `1,3 kg`).
String formatGramsForShopping(double grams) {
  final rounded = grams.round();
  if (rounded >= 1000) {
    final kg = rounded / 1000.0;
    var text = kg.toStringAsFixed(2);
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) {
      text = text.substring(0, text.length - 1);
    }
    return '${text.replaceAll('.', ',')} kg';
  }
  return '$rounded g';
}

/// Formats the display quantity for a [ShoppingItem].
/// Returns `''` when a manual item has no quantity information.
String formatShoppingItemQuantity(ShoppingItem item) {
  if (item.adLibitum) return 'à vontade';

  if (item.unit != null && item.unit!.trim().isNotEmpty) {
    final unit = item.unit!.trim();
    if (item.quantity != null) {
      final qty = item.quantity!;
      final qtyText = _formatNumberPt(qty);
      final displayUnit = _pluralizeUnit(unit, qty);
      return '$qtyText $displayUnit';
    }
    return unit;
  }

  if (item.grams != null) {
    return formatGramsForShopping(item.grams!);
  }

  if (item.quantity != null) {
    return _formatNumberPt(item.quantity!);
  }

  return '';
}

/// Second line of a list row (`o plano usa 300 g`, `cerca de 900 g`), or
/// `null` for manual items, by-weight items and items counted as in the plan.
String? formatShoppingItemDetail(ShoppingItem item) {
  final id = item.foodId;
  final unit = item.unit;
  final grams = item.grams;
  if (id == null || item.adLibitum || unit == null || grams == null) {
    return null;
  }
  if (id.startsWith(marketIdPrefix)) {
    return 'cerca de ${formatGramsForShopping(grams)}';
  }
  if (unit == 'dúzia') {
    final eggs = (grams / marketEggGrams).round();
    return 'o plano usa $eggs ${eggs == 1 ? 'ovo' : 'ovos'}';
  }
  if (marketPackUnits.contains(unit)) {
    return 'o plano usa ${formatGramsForShopping(grams)}';
  }
  return null;
}

/// Formats a human-readable date range label, e.g. `29/12 a 04/01 · 7 dias`.
String formatShoppingPeriod(DateTime startsOn, int days) {
  final start = _formatDayMonth(startsOn);
  if (days <= 1) {
    return '$start · 1 dia';
  }
  final endDate = startsOn.add(Duration(days: days - 1));
  final end = _formatDayMonth(endDate);
  return '$start a $end · $days dias';
}

/// Pure text formatter for sharing a [ShoppingList] grouped by aisle.
String formatShoppingListForShare(ShoppingList list) {
  final buffer = StringBuffer();
  final period = formatShoppingPeriod(list.startsOn, list.days);
  buffer.writeln('Lista de mercado ($period)');

  final groups = groupShoppingItemsByAisle(list.items);
  for (final group in groups) {
    buffer.writeln();
    buffer.writeln(group.label);
    for (final entry in group.items) {
      final item = entry.item;
      final mark = item.checked ? 'x' : ' ';
      final qty = formatShoppingItemQuantity(item);
      final detail = formatShoppingItemDetail(item);
      if (qty.isEmpty) {
        buffer.writeln('- [$mark] ${item.name}');
      } else {
        buffer.writeln(
          '- [$mark] ${item.name} — $qty${detail == null ? '' : ' ($detail)'}',
        );
      }
    }
  }

  buffer.writeln();
  buffer.write(
    'Quantidades estimadas pelo plano; não descontam o que já há em casa.',
  );
  return buffer.toString();
}

/// Parses optional user-entered quantity text for manual items (e.g. `"500 g"`,
/// `"1,5 kg"`, `"2 caixas"`, `"à vontade"`).
({double? grams, double? quantity, String? unit, bool adLibitum})
parseManualQuantityInput(String? rawText) {
  if (rawText == null || rawText.trim().isEmpty) {
    return (grams: null, quantity: null, unit: null, adLibitum: false);
  }
  final trimmed = rawText.trim();
  if (normalizeText(trimmed) == 'a vontade') {
    return (grams: null, quantity: null, unit: null, adLibitum: true);
  }

  final weightMatch = RegExp(
    r'^(\d+(?:[.,]\d+)?)\s*(kg|g|gr|gramas?)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (weightMatch != null) {
    final value = double.tryParse(weightMatch.group(1)!.replaceAll(',', '.'));
    if (value != null && value > 0) {
      final unitStr = weightMatch.group(2)!.toLowerCase();
      final grams = unitStr == 'kg' ? value * 1000.0 : value;
      return (grams: grams, quantity: null, unit: null, adLibitum: false);
    }
  }

  final qtyUnitMatch = RegExp(
    r'^(\d+(?:[.,]\d+)?)\s+(.+)$',
  ).firstMatch(trimmed);
  if (qtyUnitMatch != null) {
    final value = double.tryParse(qtyUnitMatch.group(1)!.replaceAll(',', '.'));
    final unitStr = qtyUnitMatch.group(2)!.trim();
    if (value != null && value > 0 && unitStr.isNotEmpty) {
      return (grams: null, quantity: value, unit: unitStr, adLibitum: false);
    }
  }

  final bareNumberMatch = RegExp(r'^(\d+(?:[.,]\d+)?)$').firstMatch(trimmed);
  if (bareNumberMatch != null) {
    final value = double.tryParse(
      bareNumberMatch.group(1)!.replaceAll(',', '.'),
    );
    if (value != null && value > 0) {
      return (grams: null, quantity: value, unit: 'unidade', adLibitum: false);
    }
  }

  return (grams: null, quantity: null, unit: trimmed, adLibitum: false);
}

String _formatNumberPt(double value) {
  if ((value - value.roundToDouble()).abs() < 1e-6) {
    return value.round().toString();
  }
  var text = value.toStringAsFixed(2);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) {
    text = text.substring(0, text.length - 1);
  }
  return text.replaceAll('.', ',');
}

String _pluralizeUnit(String unit, double qty) {
  if (qty <= 1.0 + 1e-6) return unit;
  // "pacote de 1 kg" -> "pacotes de 1 kg"
  final of = unit.indexOf(' de ');
  if (of > 0) {
    return '${_pluralizeUnit(unit.substring(0, of), qty)}${unit.substring(of)}';
  }
  final lower = unit.toLowerCase();
  if (_nonPluralizedUnitAbbrevs.contains(lower)) return unit;
  if (lower.endsWith('s')) return unit;
  final irregular = _irregularUnitPlurals[lower];
  if (irregular != null) return irregular;
  if (lower.endsWith('ção')) return '${unit.substring(0, unit.length - 2)}ões';
  if (RegExp(r'[aeiouáéêóú]$').hasMatch(lower)) {
    return '${unit}s';
  }
  return unit;
}

String _formatMl(double ml) {
  final rounded = ml.round();
  if (rounded < 1000) return '$rounded ml';
  return '${_formatNumberPt(rounded / 1000)} l';
}

String _formatIsoDate(DateTime dt) {
  String pad2(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${pad2(dt.month)}-${pad2(dt.day)}';
}

String _formatDayMonth(DateTime dt) {
  String pad2(int n) => n.toString().padLeft(2, '0');
  return '${pad2(dt.day)}/${pad2(dt.month)}';
}
