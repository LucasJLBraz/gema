import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';
import '../../plan/widgets/portion_input.dart';

/// "This looks like your plan": the AI recognizes the foods and only guesses
/// their size, so each portion can be corrected here. The screen pins the button
/// that records it, so it never needs a scroll.
class PlanSuggestionCard extends StatelessWidget {
  const PlanSuggestionCard({
    super.key,
    required this.slot,
    required this.variant,
    required this.selection,
    required this.kcal,
    required this.kcalMin,
    required this.kcalMax,
    required this.detail,
    required this.hasPhoto,
    required this.refining,
    required this.onPortion,
    required this.onRemoveExtra,
    required this.onAdjust,
    required this.onOtherSlot,
    required this.onReject,
  });

  final PlanSlot slot;
  final PlanVariant variant;
  final Map<String, List<String>> selection;
  final int kcal;
  final int kcalMin;
  final int kcalMax;
  final PlanDetail detail;
  final bool hasPhoto;

  /// The second analysis is still running.
  final bool refining;
  final void Function(String groupId, PlanPortion portion)? onPortion;
  final ValueChanged<PlanExtra>? onRemoveExtra;
  final VoidCallback? onAdjust;

  /// Right plan, wrong meal of it. `null` hides the button.
  final VoidCallback? onOtherSlot;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final bodySub = GemaTextStyles.body.copyWith(color: textSub);

    final notSeen = [
      for (final g in variant.groups)
        if (g.min > 0 && (selection[g.id] ?? const []).isEmpty) g.label,
    ];
    final nothingSeen = !hasPlanSelection(selection);
    final offPlan = detail.offPlan || detail.extras.isNotEmpty;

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
                  nothingSeen
                      ? 'Não reconheci os alimentos'
                      : offPlan
                      ? 'Quase tudo do seu plano'
                      : 'Parece o seu plano',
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
                if (kcalMin != kcalMax)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      kcalRangeText(kcalMin, kcalMax),
                      style: GemaTextStyles.micro.copyWith(
                        color: textSub,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                for (final group in variant.groups)
                  if (selectedInGroup(group, selection).isNotEmpty)
                    _FoodRow(
                      options: selectedInGroup(group, selection),
                      portion: detail.portions[group.id],
                      hasPhoto: hasPhoto,
                      onPortion: onPortion == null
                          ? null
                          : (portion) => onPortion!(group.id, portion),
                    ),
                if (detail.extras.isNotEmpty) ...[
                  const Divider(height: 16),
                  Text(
                    'Fora do plano',
                    style: GemaTextStyles.caption.copyWith(color: textSub),
                  ),
                  for (final extra in detail.extras)
                    PlanExtraRow(
                      extra: extra,
                      onRemove: onRemoveExtra == null
                          ? null
                          : () => onRemoveExtra!(extra),
                    ),
                ],
                if (refining) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Conferindo porções e itens fora do plano…',
                          style: bodySub,
                        ),
                      ),
                    ],
                  ),
                ] else if (detail.offPlan) ...[
                  const SizedBox(height: 8),
                  Text(offPlanUnknownText, style: bodySub),
                ],
                if (nothingSeen) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Nenhum alimento desta refeição do plano foi reconhecido. '
                    'Toque em Ajustar para marcar o que comeu.',
                    style: bodySub,
                  ),
                ] else if (notSeen.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Não identifiquei: ${notSeen.join(', ')}. '
                    'Se comeu, toque em Ajustar.',
                    style: bodySub,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onAdjust,
                style: _halfButton,
                child: const Text('Ajustar'),
              ),
            ),
            if (onOtherSlot != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: onOtherSlot,
                  style: _halfButton,
                  child: const Text(
                    'É outra refeição',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ],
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

final _halfButton = OutlinedButton.styleFrom(
  minimumSize: const Size.fromHeight(48),
  padding: const EdgeInsets.symmetric(horizontal: 8),
);

/// One recognized food with its portion: a chip applies on the first tap.
class _FoodRow extends StatelessWidget {
  const _FoodRow({
    required this.options,
    required this.portion,
    required this.hasPhoto,
    required this.onPortion,
  });

  final List<PlanOption> options;
  final PlanPortion? portion;
  final bool hasPhoto;
  final ValueChanged<PlanPortion>? onPortion;

  @override
  Widget build(BuildContext context) {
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
    final sub = GemaTextStyles.micro.copyWith(color: textSub, letterSpacing: 0);

    final name = options.map((o) => o.label).join(' + ');
    final level = portion?.level ?? PortionLevel.planned;
    final weighed = portion?.basis == PortionBasis.weighed;

    ChoiceChip chip(String label, bool selected, VoidCallback onTap) =>
        ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          selectedColor: primaryCont,
          // Tight enough for the four chips to share a line at 360 px.
          padding: const EdgeInsets.all(4),
          labelPadding: const EdgeInsets.symmetric(horizontal: 3),
          labelStyle: GemaTextStyles.label.copyWith(
            color: selected ? onPrimCont : text,
          ),
          onSelected: onPortion == null ? null : (_) => onTap(),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check, size: 18, color: primary),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: GemaTextStyles.button.copyWith(color: text),
                    ),
                    Text(options.map((o) => o.measure).join(' + '), style: sub),
                    if (portion?.basis == PortionBasis.photo)
                      Text(
                        hasPhoto
                            ? 'Porção estimada pela foto'
                            : 'Porção estimada pela descrição',
                        style: sub.copyWith(fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final candidate in PortionLevel.values)
                chip(
                  portionLevelLabels[candidate]!,
                  !weighed && level == candidate,
                  () => onPortion!(PlanPortion(level: candidate)),
                ),
              chip(
                weighed ? '${formatGrams(portion!.grams!)} g' : 'Pesei',
                weighed,
                () async {
                  final grams = await showWeighedDialog(
                    context,
                    food: name,
                    plannedGrams: plannedGrams(options),
                  );
                  if (grams != null) onPortion!(PlanPortion.weighed(grams));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
