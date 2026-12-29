import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/current_day_provider.dart';
import '../../meals/providers/meal_provider.dart';
import '../logic/plan_logic.dart';
import '../models/meal_plan.dart';

/// Records [slotState] with its current selection, eaten now, and offers undo.
Future<void> logPlanSlot(
  BuildContext context,
  WidgetRef ref, {
  required PlanDoc plan,
  required ResolvedSlotState slotState,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final notifier = ref.read(mealQueueNotifierProvider.notifier);
  final mealId = await notifier.logPlanMeal(
    plan: plan,
    slotId: slotState.slot.id,
    variantId: slotState.initialSelection.variantId,
    selection: slotState.initialSelection.groups,
    eatenAt: ref.read(clockProvider)(),
  );
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      planLoggedSnackBar(slotState.slot, () => notifier.deleteMeal(mealId)),
    );
}

/// Camera route that records [slot] with the portions judged from the photo.
String judgePhotoRoute(
  PlanDoc plan,
  PlanSlot slot, {
  required String returnTo,
  DateTime? eatenAt,
}) => Uri(
  path: '/capture',
  queryParameters: {
    'planRef': plan.ref,
    'planSlotId': slot.id,
    'judge': '1',
    if (eatenAt != null) 'eatenAtMs': '${eatenAt.millisecondsSinceEpoch}',
    'returnTo': returnTo,
  },
).toString();

SnackBar planLoggedSnackBar(PlanSlot slot, VoidCallback onUndo) => SnackBar(
  content: Text('${slot.label}: registro feito.'),
  duration: const Duration(seconds: 6),
  // By default a snack bar with an action stays until dismissed.
  persist: false,
  action: SnackBarAction(label: 'Desfazer', onPressed: onUndo),
);
