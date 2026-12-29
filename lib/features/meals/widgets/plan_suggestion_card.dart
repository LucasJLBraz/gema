import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';

/// "This looks like your plan": one tap records it, with the plan's portions in
/// view because the AI recognizes the foods but does not measure them.
class PlanSuggestionCard extends StatelessWidget {
  const PlanSuggestionCard({
    super.key,
    required this.slot,
    required this.variant,
    required this.selection,
    required this.kcal,
    required this.onConfirm,
    required this.onAdjust,
    required this.onReject,
  });

  final PlanSlot slot;
  final PlanVariant variant;
  final Map<String, List<String>> selection;
  final int kcal;
  final VoidCallback? onConfirm;
  final VoidCallback? onAdjust;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;

    final options = selectedOptionsForVariant(
      variant: variant,
      selection: selection,
    );
    final notSeen = [
      for (final g in variant.groups)
        if (g.min > 0 && (selection[g.id] ?? const []).isEmpty) g.label,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Parece o seu plano',
                  style: GemaTextStyles.label.copyWith(color: primary),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        slot.variants.length > 1
                            ? '${slot.label} · ${variant.label}'
                            : slot.label,
                        style: GemaTextStyles.headline.copyWith(color: text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '~$kcal kcal',
                      style: GemaTextStyles.dataMono.copyWith(color: primary),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final option in options)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Icon(Icons.check, size: 18, color: primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            option.label,
                            style: GemaTextStyles.body.copyWith(color: text),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          option.measure,
                          style: GemaTextStyles.body.copyWith(color: textSub),
                        ),
                      ],
                    ),
                  ),
                if (notSeen.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Não identifiquei: ${notSeen.join(', ')}. '
                    'Se comeu, toque em Ajustar.',
                    style: GemaTextStyles.body.copyWith(color: textSub),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: onConfirm,
          icon: const Icon(Icons.check, size: 20),
          label: const Text('Foi isso, registrar'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: onAdjust,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          child: const Text('Ajustar'),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: onReject,
          style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('Não é do plano, estimar'),
        ),
      ],
    );
  }
}
