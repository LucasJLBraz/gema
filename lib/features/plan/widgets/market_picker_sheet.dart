import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/market_catalog.dart';
import '../logic/shopping_list_logic.dart';
import '../models/meal_plan.dart';

/// "Banana, maçã, laranja" for the chosen product [ids].
String marketChoiceNames(List<String> ids) {
  final names = [for (final id in ids) marketProducts[id]!.name];
  if (names.isEmpty) return '';
  return [names.first, ...names.skip(1).map((n) => n.toLowerCase())].join(', ');
}

/// Picks the products bought for generic [food]. Returns the chosen ids in
/// catalog order, or null when dismissed. The caller applies them.
Future<List<String>?> showMarketPickerSheet(
  BuildContext context, {
  required PlanDoc plan,
  required ShoppingConfig config,
  required PlanFood food,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _MarketPickerSheet(plan: plan, config: config, food: food),
  );
}

class _MarketPickerSheet extends StatefulWidget {
  const _MarketPickerSheet({
    required this.plan,
    required this.config,
    required this.food,
  });

  final PlanDoc plan;
  final ShoppingConfig config;
  final PlanFood food;

  @override
  State<_MarketPickerSheet> createState() => _MarketPickerSheetState();
}

class _MarketPickerSheetState extends State<_MarketPickerSheet> {
  late final MarketFamily _family = detectMarketFamily(widget.food)!;
  late final Set<String> _chosen = resolveMarketChoices(
    plan: widget.plan,
    config: widget.config,
    food: widget.food,
  ).toSet();

  /// Cited in notes or guidelines, or named by the food itself.
  late final Set<String> _cited = {
    ...marketCitedProductIds(widget.plan, _family),
    ...marketNamedProductIds(widget.food, _family),
  };

  List<String> get _ordered => [
    for (final id in marketFamilies[_family]!.productIds)
      if (_chosen.contains(id)) id,
  ];

  void _toggle(String id) {
    // At least one product stays chosen.
    if (_chosen.length == 1 && _chosen.contains(id)) return;
    setState(() {
      if (!_chosen.remove(id)) _chosen.add(id);
    });
  }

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

    final info = marketFamilies[_family]!;
    final need = describeMarketNeed(
      plan: widget.plan,
      config: widget.config,
      foodId: widget.food.id,
    );
    final quantities = previewMarketQuantities(
      plan: widget.plan,
      config: widget.config,
      foodId: widget.food.id,
      productIds: _ordered,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            info.title,
            style: GemaTextStyles.headline.copyWith(color: text),
          ),
          const SizedBox(height: 4),
          Text(
            need ?? widget.food.name,
            style: GemaTextStyles.body.copyWith(color: textSub),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final id in info.productIds)
                  Semantics(
                    checked: _chosen.contains(id),
                    child: InkWell(
                      onTap: () => _toggle(id),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                _chosen.contains(id)
                                    ? Icons.check_box
                                    : Icons.check_box_outline_blank,
                                color: _chosen.contains(id) ? primary : textSub,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      marketProducts[id]!.name,
                                      style: GemaTextStyles.button.copyWith(
                                        color: text,
                                      ),
                                    ),
                                    if (_cited.contains(id))
                                      Container(
                                        margin: const EdgeInsets.only(top: 2),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: primaryCont,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          'Indicado no seu plano',
                                          style: GemaTextStyles.micro.copyWith(
                                            color: onPrimCont,
                                            letterSpacing: 0,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (_chosen.contains(id) &&
                                  quantities[id] != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  quantities[id]!,
                                  style: GemaTextStyles.dataMono.copyWith(
                                    color: primary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(_ordered),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}
