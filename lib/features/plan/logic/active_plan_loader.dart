import 'package:isar/isar.dart';

import '../../reminders/models/reminder_settings.dart';
import '../models/meal_plan.dart';
import 'plan_logic.dart';
import 'plan_parser.dart';

/// Own meal times (slot id -> minutes since midnight) from the per-slot
/// reminder rows.
Map<String, int> customSlotTimes(Iterable<PlanReminderSetting> rows) => {
  for (final row in rows)
    if (row.slotId != planReminderGlobalSlotId && row.customTimeMinutes != null)
      row.slotId: row.customTimeMinutes!,
};

/// The active plan with the user's own meal times applied, or null when there
/// is no valid active plan. Every non-widget reader of the plan goes through
/// here so reminders and recognition agree with the screens.
Future<PlanDoc?> loadActivePlanDoc(Isar db) async {
  final record = await db.mealPlans.filter().isActiveEqualTo(true).findFirst();
  if (record == null) return null;
  final doc = parsePlanJson(record.sourceJson).doc;
  if (doc == null) return null;
  final rows = await db.planReminderSettings.where().findAll();
  return applySlotTimes(doc, customSlotTimes(rows));
}
