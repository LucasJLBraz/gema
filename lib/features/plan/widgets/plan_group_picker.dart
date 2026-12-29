import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/plan_logic.dart';
import '../models/meal_plan.dart';

/// One group of a plan meal: shows what is on the plate and, when open, the
/// alternatives with what each one changes in the meal.
class PlanGroupPicker extends StatelessWidget {
  const PlanGroupPicker({
    super.key,
    required this.plan,
    required this.group,
    required this.selectedId,
    required this.open,
    required this.noteFor,
    required this.onToggleOpen,
    required this.onChoose,
  });

  final PlanDoc plan;
  final PlanGroup group;
  final String? selectedId;
  final bool open;
  final String? Function(PlanOption option) noteFor;
  final VoidCallback onToggleOpen;

  /// `null` means the user did not eat anything from this group.
  final ValueChanged<String?> onChoose;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final divider = isDark
        ? GemaColors.darkOutline
        : GemaColors.lightOutlineVar;

    final selected = selectedId == null ? null : group.optionById(selectedId!);
    // A single option has nothing to swap: the row itself marks it as eaten.
    final single = group.options.length == 1;
    final shown = selected ?? (single ? group.options.first : null);
    final totals = selected == null
        ? PlanTotals.zero
        : computeOptionTotals(plan: plan, option: selected);

    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: open ? surfaceVar : surfaceVar.withValues(alpha: 0),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: single ? null : open,
            checked: single ? selected != null : null,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: single
                  ? () => onChoose(
                      selected == null ? group.options.first.id : null,
                    )
                  : onToggleOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.label,
                            style: GemaTextStyles.caption.copyWith(
                              color: textSub,
                              letterSpacing: 0,
                            ),
                          ),
                          // Open, the list below already shows the choice.
                          if (!open) ...[
                            const SizedBox(height: 2),
                            Text(
                              shown?.label ?? 'Não comi',
                              style: GemaTextStyles.option.copyWith(
                                color: selected == null ? textSub : text,
                                decoration: selected == null && single
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ],
                          if (shown != null && !open)
                            Text(
                              shown.measure,
                              style: GemaTextStyles.caption.copyWith(
                                color: textSub,
                                letterSpacing: 0,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (single)
                      Icon(
                        selected == null
                            ? Icons.radio_button_unchecked
                            : Icons.check_circle,
                        color: selected == null ? textSub : primary,
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (selected != null && !open)
                            Text(
                              '~${totals.kcal} kcal',
                              style: GemaTextStyles.dataMono.copyWith(
                                color: textSub,
                              ),
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                open ? 'Fechar' : 'Trocar',
                                style: GemaTextStyles.label.copyWith(
                                  color: primary,
                                ),
                              ),
                              Icon(
                                open ? Icons.expand_less : Icons.expand_more,
                                size: 20,
                                color: primary,
                              ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (open) ...[
            for (final option in group.options)
              _OptionRow(
                label: option.label,
                measure: option.measure,
                note: noteFor(option),
                selected: option.id == selectedId,
                change: option.id == selectedId
                    ? null
                    : _change(
                        computeOptionTotals(plan: plan, option: option),
                        totals,
                      ),
                onTap: () => onChoose(option.id),
              ),
            _OptionRow(
              label: 'Não comi',
              selected: selected == null,
              onTap: () => onChoose(null),
            ),
            const SizedBox(height: 6),
          ] else
            Divider(height: 1, color: divider),
        ],
      ),
    );
  }

  static (String, String) _change(PlanTotals option, PlanTotals current) => (
    _signed(option.kcal - current.kcal, 'kcal'),
    _signed(option.protein - current.protein, 'g prot.'),
  );

  static String _signed(int value, String unit) => value == 0
      ? '= $unit'
      : '${value > 0 ? '+' : '\u2212'}${value.abs()} $unit';
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.measure,
    this.note,
    this.change,
  });

  final String label;
  final String? measure;
  final String? note;
  final bool selected;
  final (String, String)? change;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final detail = GemaTextStyles.caption.copyWith(
      color: textSub,
      letterSpacing: 0,
    );

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                  color: selected ? primary : textSub,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: GemaTextStyles.button.copyWith(color: text),
                      ),
                      if (measure != null) Text(measure!, style: detail),
                      if (note != null) Text(note!, style: detail),
                    ],
                  ),
                ),
                if (change case (final kcal, final protein)) ...[
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        kcal,
                        style: GemaTextStyles.label.copyWith(color: text),
                      ),
                      Text(protein, style: detail),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
