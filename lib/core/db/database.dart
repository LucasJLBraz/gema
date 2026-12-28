import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/gamification/models/xp_event.dart';
import '../../features/goals/models/goal.dart';
import '../../features/meals/models/meal.dart';
import '../../features/plan/models/meal_plan.dart';
import '../../features/plan/models/shopping_list.dart';
import '../../features/products/models/product.dart';
import '../../features/reminders/models/reminder_settings.dart';
import '../../features/summary/models/daily_summary.dart';
import '../../features/water/models/water_log.dart';
import '../../features/weight/models/weight_entry.dart';
import '../utils/text_normalization.dart';

const gemaSchemas = <CollectionSchema<dynamic>>[
  MealSchema,
  MealComponentSchema,
  WeightEntrySchema,
  GoalSchema,
  DailySummarySchema,
  XpEventSchema,
  ProductSchema,
  WaterLogSchema,
  MealPlanSchema,
  ShoppingListSchema,
  PlanReminderSettingSchema,
  WaterReminderSettingSchema,
];

late Isar isar;

Future<void> initDatabase() async {
  final dir = await getApplicationDocumentsDirectory();
  isar = await Isar.open(gemaSchemas, directory: dir.path);
  await repairMisdecodedPlans(isar);
}

/// Repairs plans that v1.2.0 imported from a file with broken accents and
/// emojis, plus the meals and shopping lists created from them. Does nothing
/// when no stored plan is damaged.
Future<void> repairMisdecodedPlans(Isar db) => db.writeTxn(() async {
  final repairedRefs = <String>{};
  for (final plan in await db.mealPlans.where().findAll()) {
    final repaired = repairMisdecodedUtf8(plan.sourceJson);
    if (repaired == null) continue;
    plan
      ..sourceJson = repaired
      ..name = repairMisdecodedUtf8(plan.name) ?? plan.name;
    await db.mealPlans.put(plan);
    repairedRefs.add(plan.ref);
  }

  for (final ref in repairedRefs) {
    for (final meal in await db.meals.filter().planRefEqualTo(ref).findAll()) {
      final emoji = meal.aiEmoji;
      meal
        ..userNote = repairMisdecodedUtf8(meal.userNote) ?? meal.userNote
        ..aiEmoji = emoji == null ? null : repairMisdecodedUtf8(emoji) ?? emoji;
      await db.meals.put(meal);
      await meal.components.load();
      for (final component in meal.components) {
        final name = repairMisdecodedUtf8(component.name);
        if (name == null) continue;
        component
          ..name = name
          ..normalizedTag = normalizeText(name);
        await db.mealComponents.put(component);
      }
    }
    for (final list
        in await db.shoppingLists.filter().planRefEqualTo(ref).findAll()) {
      for (final item in list.items) {
        item.name = repairMisdecodedUtf8(item.name) ?? item.name;
      }
      await db.shoppingLists.put(list);
    }
  }
});
