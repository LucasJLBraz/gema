import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';
import '../../plan/providers/plan_provider.dart';
import '../../plan/widgets/log_plan_slot.dart';
import '../../plan/widgets/plan_slot_sheet.dart';

class NextMealPlanCard extends ConsumerStatefulWidget {
  const NextMealPlanCard({super.key});

  @override
  ConsumerState<NextMealPlanCard> createState() => _NextMealPlanCardState();
}

class _NextMealPlanCardState extends ConsumerState<NextMealPlanCard> {
  bool _saving = false;

  Future<void> _quickLog(PlanDoc plan, ResolvedSlotState slotState) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await logPlanSlot(context, ref, plan: plan, slotState: slotState);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(activePlanDocProvider);
    if (plan == null) return const SizedBox.shrink();

    final highlight = ref.watch(homeHighlightSlotProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;

    if (highlight == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(Icons.task_alt, size: 20, color: textSub),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Plano de hoje encerrado',
                    style: GemaTextStyles.label.copyWith(color: textSub),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final slot = highlight.slot;
    final variant =
        slot.variantById(highlight.initialSelection.variantId) ??
        slot.variants.first;
    final options = selectedOptionsForVariant(
      variant: variant,
      selection: highlight.initialSelection.groups,
    );
    final eyebrow = highlight.status == PlanSlotStatus.now
        ? 'AGORA · ${slot.time}'
        : 'PRÓXIMA · ${slot.time}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: GemaTextStyles.caption.copyWith(
                  color: highlight.status == PlanSlotStatus.now
                      ? primary
                      : textSub,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(slot.emoji, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      slot.label,
                      style: GemaTextStyles.title.copyWith(color: text),
                    ),
                  ),
                  Text(
                    '~${highlight.totals.kcal} kcal',
                    style: GemaTextStyles.dataMono.copyWith(color: primary),
                  ),
                ],
              ),
              if (options.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final opt in options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${opt.label} · ${_keepUnits(opt.measure)}',
                      style: GemaTextStyles.body.copyWith(
                        color: textSub,
                        fontSize: 13,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _quickLog(plan, highlight),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Comi'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Comi, avaliar pela foto',
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    onPressed: _saving
                        ? null
                        : () => context.push(
                            judgePhotoRoute(plan, slot, returnTo: '/home'),
                          ),
                    icon: const Icon(Icons.photo_camera_outlined, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: _saving
                          ? null
                          : () => showPlanSlotSheet(
                              context,
                              plan: plan,
                              slot: slot,
                              initialSelection: highlight.initialSelection,
                              alreadyLoggedToday: highlight.isLogged,
                              returnTo: '/home',
                            ),
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryCont,
                        foregroundColor: onPrimCont,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      child: const Text('Trocar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "150 g" never breaks between the number and its unit.
String _keepUnits(String measure) => measure.replaceAllMapped(
  RegExp(r'(\d) (g|ml|kg)\b'),
  (m) => '${m[1]}\u00A0${m[2]}',
);
