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
}
