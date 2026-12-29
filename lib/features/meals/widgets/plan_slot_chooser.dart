import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/models/meal_plan.dart';

/// Asks which of [slots] a meal was. Returns `null` when dismissed.
Future<PlanSlot?> showPlanSlotChooser(
  BuildContext context,
  List<PlanSlot> slots,
) => showModalBottomSheet<PlanSlot>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
  ),
  builder: (ctx) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Qual refeição foi?',
                    style: GemaTextStyles.title.copyWith(color: text),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'As porções são avaliadas de novo, só com os alimentos '
                    'dela. Você confirma no fim.',
                    style: GemaTextStyles.body.copyWith(color: textSub),
                  ),
                ],
              ),
            ),
            for (final slot in slots)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: Text(slot.emoji, style: const TextStyle(fontSize: 22)),
                title: Text(slot.label),
                trailing: Text(slot.time),
                onTap: () => Navigator.of(ctx).pop(slot),
              ),
          ],
        ),
      ),
    );
  },
);
