import 'package:isar/isar.dart';

part 'meal_plan.g.dart';

@collection
class MealPlan {
  Id id = Isar.autoIncrement;

  @Index(unique: true, composite: [CompositeIndex('revision')])
  late String planId;
  late int revision;

  late String name;
  late int schemaVersion;
  late String sourceJson; // documento validado, imutável
  late DateTime importedAt;

  @Index()
  late bool isActive; // no máximo um true

  @ignore
  String get ref => '$planId@$revision';
}

class PlanDoc {
  const PlanDoc({
    required this.format,
    required this.schemaVersion,
    required this.planId,
    required this.revision,
    required this.name,
    required this.foods,
    required this.slots,
    required this.guidelines,
  });

  final String format;
  final int schemaVersion;
  final String planId;
  final int revision;
  final String name;
  final Map<String, PlanFood> foods;
  final List<PlanSlot> slots;
  final List<PlanGuideline> guidelines;

  String get ref => '$planId@$revision';

  int get totalOptions {
    var count = 0;
    for (final slot in slots) {
      for (final variant in slot.variants) {
        for (final group in variant.groups) {
          count += group.options.length;
        }
      }
    }
    return count;
  }

  PlanSlot? slotById(String id) {
    for (final slot in slots) {
      if (slot.id == id) return slot;
    }
    return null;
  }
}

class PlanFood {
  const PlanFood({
    required this.id,
    required this.name,
    required this.foodGroup,
    required this.prep,
    required this.per100g,
    required this.source,
    required this.purchase,
    this.note,
  });

  final String id;
  final String name;
  final String foodGroup;
  final String prep;
  final PlanMacrosPer100g per100g;
  final String source;
  final String? note;
  final PlanPurchase purchase;
}

class PlanMacrosPer100g {
  const PlanMacrosPer100g({
    required this.kcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
  });

  final double kcal;
  final double proteinG;
  final double carbG;
  final double fatG;
}

class PlanPurchase {
  const PlanPurchase({
    required this.aisle,
    required this.rawFactor,
    this.unit,
    this.gramsPerUnit,
    this.adLibitum = false,
  });

  final String aisle;
  final String? unit;
  final double? gramsPerUnit;
  final double rawFactor;
  final bool adLibitum;
}

class PlanSlot {
  const PlanSlot({
    required this.id,
    required this.label,
    required this.time,
    required this.timeMinutes,
    required this.emoji,
    required this.variants,
    required this.notes,
  });

  final String id;
  final String label;
  final String time;
  final int timeMinutes;
  final String emoji;
  final List<PlanVariant> variants;
  final List<String> notes;

  int get hour => timeMinutes ~/ 60;
  int get minute => timeMinutes % 60;

  PlanVariant? variantById(String id) {
    for (final v in variants) {
      if (v.id == id) return v;
    }
    return null;
  }
}

class PlanVariant {
  const PlanVariant({
    required this.id,
    required this.label,
    required this.groups,
  });

  final String id;
  final String label;
  final List<PlanGroup> groups;

  PlanGroup? groupById(String id) {
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }
}

class PlanGroup {
  const PlanGroup({
    required this.id,
    required this.label,
    required this.min,
    required this.max,
    required this.defaultOptionIds,
    required this.options,
  });

  final String id;
  final String label;
  final int min;
  final int max;
  final List<String> defaultOptionIds;
  final List<PlanOption> options;

  bool get isFixed => min == 1 && max == 1 && options.length == 1;

  PlanOption? optionById(String id) {
    for (final o in options) {
      if (o.id == id) return o;
    }
    return null;
  }
}

class PlanOption {
  const PlanOption({
    required this.id,
    required this.label,
    required this.measure,
    required this.items,
    this.gramsEstimated = false,
  });

  final String id;
  final String label;
  final String measure;
  final List<PlanOptionItem> items;
  final bool gramsEstimated;
}

class PlanOptionItem {
  const PlanOptionItem({required this.foodId, required this.grams});

  final String foodId;
  final double grams;
}

class PlanGuideline {
  const PlanGuideline({required this.title, required this.items});

  final String title;
  final List<String> items;
}
