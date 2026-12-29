import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/market_catalog.dart';
import '../logic/plan_logic.dart';
import '../logic/shopping_list_logic.dart';
import '../models/meal_plan.dart';
import '../models/shopping_list.dart';
import '../providers/shopping_list_provider.dart';
import 'market_picker_sheet.dart';
import 'shopping_config_sheet.dart';

class ShoppingListTab extends ConsumerWidget {
  const ShoppingListTab({
    super.key,
    required this.plan,
    required this.slots,
    this.onShareText,
  });

  final PlanDoc plan;
  final List<ResolvedSlotState> slots;

  /// Optional test hook overriding `SharePlus` sharing.
  final Future<void> Function(String text)? onShareText;

  Future<void> _shareList(ShoppingList list) async {
    final text = formatShoppingListForShare(list);
    if (onShareText != null) {
      await onShareText!(text);
      return;
    }
    await SharePlus.instance.share(
      ShareParams(text: text, subject: 'GEMA — Lista de mercado'),
    );
  }

  Future<void> _removeWithUndo(
    BuildContext context,
    WidgetRef ref,
    ShoppingList list,
    IndexedShoppingItem entry,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final notifier = ref.read(shoppingListNotifierProvider.notifier);
    await notifier.removeItem(entry.index, listId: list.id);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${entry.item.name}: fora da lista.'),
          duration: const Duration(seconds: 6),
          persist: false,
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () =>
                notifier.restoreItem(entry.index, entry.item, listId: list.id),
          ),
        ),
      );
  }

  Future<void> _handleRedoList(BuildContext context, ShoppingList list) async {
    final checkedCount = list.items.where((i) => i.checked).length;
    if (checkedCount > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Refazer lista?'),
          content: Text(
            'Há $checkedCount ${checkedCount == 1 ? 'item marcado' : 'itens marcados'}. '
            'Refazer a lista recalcula os itens do plano e mantém seus itens manuais.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Refazer'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }

    await showShoppingConfigSheet(
      context,
      plan: plan,
      slots: slots,
      previousList: list,
      preserveManualItems: true,
    );
  }

  Future<void> _swapProducts(
    BuildContext context,
    WidgetRef ref,
    ShoppingList list,
    ShoppingConfig config,
    PlanFood food,
  ) async {
    final ids = await showMarketPickerSheet(
      context,
      plan: plan,
      config: config,
      food: food,
    );
    if (ids == null) return;
    await ref
        .read(shoppingListNotifierProvider.notifier)
        .updateMarketChoice(
          plan: plan,
          foodId: food.id,
          productIds: ids,
          listId: list.id,
        );
  }

  Future<void> _showAddManualItemSheet(
    BuildContext context,
    WidgetRef ref,
    ShoppingList list,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddManualItemSheet(
        onSubmit:
            ({
              required String name,
              required String aisle,
              String? quantityText,
            }) {
              return ref
                  .read(shoppingListNotifierProvider.notifier)
                  .addManualItem(
                    name: name,
                    aisle: aisle,
                    quantityText: quantityText,
                    listId: list.id,
                  );
            },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final textDis = isDark ? GemaColors.darkTextDis : GemaColors.lightTextDis;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;
    final outline = isDark ? GemaColors.darkOutline : GemaColors.lightOutline;
    final success = isDark ? GemaColors.darkSuccess : GemaColors.lightSuccess;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    final listAsync = ref.watch(latestShoppingListProvider);
    final list = listAsync.valueOrNull;

    if (listAsync.isLoading && list == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (list == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🛒', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 16),
              Text(
                'Nenhuma lista de mercado',
                style: GemaTextStyles.headline.copyWith(color: text),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Configure o período e o rodízio das refeições do plano para calcular o que comprar.',
                style: GemaTextStyles.body.copyWith(color: textSub),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              ElevatedButton.icon(
                onPressed: () =>
                    showShoppingConfigSheet(context, plan: plan, slots: slots),
                icon: const Icon(Icons.shopping_cart_outlined),
                label: const Text('Configurar lista'),
              ),
            ],
          ),
        ),
      );
    }

    final groups = groupShoppingItemsByAisle(list.items);
    final totalCount = list.items.length;
    final checkedCount = list.items.where((i) => i.checked).length;

    // Generic foods of the plan this list was made from, by aisle.
    final config = shoppingConfigForList(plan: plan, list: list);
    final needs = config == null
        ? const <MarketFoodNeed>[]
        : marketFoodsInUse(plan: plan, config: config);
    String aisleOf(MarketFoodNeed need) => normalizeAisle(
      marketFamilies[need.family]!.aisle ?? need.food.purchase.aisle,
    );
    String actionLabel(MarketFoodNeed need) {
      final label = marketFamilies[need.family]!.actionLabel;
      final repeated = needs.where((n) => n.family == need.family).length > 1;
      return repeated ? '$label · ${need.food.name}' : label;
    }

    final byAisle = {for (final g in groups) g.aisle: g.items};
    final aisles = [
      for (final aisle in shoppingAisleOrder)
        if (byAisle.containsKey(aisle) || needs.any((n) => aisleOf(n) == aisle))
          aisle,
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatShoppingPeriod(list.startsOn, list.days),
                    style: GemaTextStyles.title.copyWith(color: text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$checkedCount de $totalCount marcados',
                    style: GemaTextStyles.dataMono.copyWith(
                      color: checkedCount == totalCount && totalCount > 0
                          ? success
                          : textSub,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Compartilhar',
              onPressed: () => _shareList(list),
              icon: Icon(Icons.share_outlined, color: text),
            ),
            IconButton(
              tooltip: 'Refazer lista',
              onPressed: () => _handleRedoList(context, list),
              icon: Icon(Icons.refresh, color: text),
            ),
          ],
        ),
        if (totalCount > 0) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: checkedCount / totalCount,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            color: checkedCount == totalCount ? success : primary,
          ),
        ],
        const SizedBox(height: 10),

        // Estimate disclaimer (required by §7.4)
        Text(
          'As quantidades são estimativas do plano e não descontam o que você já tem em casa.',
          style: GemaTextStyles.caption.copyWith(
            color: textSub,
            letterSpacing: 0,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _showAddManualItemSheet(context, ref, list),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Adicionar item'),
          ),
        ),
        const SizedBox(height: 8),

        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Text(
              'Nenhum item na lista. Adicione um item manual ou refaça a lista.',
              style: GemaTextStyles.body.copyWith(color: textSub),
              textAlign: TextAlign.center,
            ),
          ),
        for (final aisle in aisles) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              aisleLabel(aisle).toUpperCase(),
              style: GemaTextStyles.caption.copyWith(color: textSub),
            ),
          ),
          if (needs.any((n) => aisleOf(n) == aisle))
            // One line: the items matter more than the actions.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final need in needs)
                    if (aisleOf(need) == aisle)
                      TextButton.icon(
                        onPressed: () => _swapProducts(
                          context,
                          ref,
                          list,
                          config!,
                          need.food,
                        ),
                        icon: const Icon(Icons.swap_horiz, size: 18),
                        label: Text(actionLabel(need)),
                      ),
                ],
              ),
            ),
          if (byAisle[aisle] case final items?)
            Card(
              margin: const EdgeInsets.only(bottom: 14),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 16),
                    _ShoppingItemRow(
                      entry: items[i],
                      text: text,
                      textSub: textSub,
                      textDis: textDis,
                      primary: primary,
                      primaryCont: primaryCont,
                      onPrimCont: onPrimCont,
                      onPrimary: onPrimary,
                      outline: outline,
                      onToggle: () => ref
                          .read(shoppingListNotifierProvider.notifier)
                          .toggleItem(items[i].index, listId: list.id),
                      onRemove: () =>
                          _removeWithUndo(context, ref, list, items[i]),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _ShoppingItemRow extends StatelessWidget {
  const _ShoppingItemRow({
    required this.entry,
    required this.text,
    required this.textSub,
    required this.textDis,
    required this.primary,
    required this.primaryCont,
    required this.onPrimCont,
    required this.onPrimary,
    required this.outline,
    required this.onToggle,
    required this.onRemove,
  });

  final IndexedShoppingItem entry;
  final Color text;
  final Color textSub;
  final Color textDis;
  final Color primary;
  final Color primaryCont;
  final Color onPrimCont;
  final Color onPrimary;
  final Color outline;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final item = entry.item;
    final checked = item.checked;
    final quantityLabel = formatShoppingItemQuantity(item);
    final detail = formatShoppingItemDetail(item);

    return InkWell(
      key: ValueKey('shopping-item-${entry.index}'),
      onTap: onToggle,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              // Large touch-friendly checkbox
              Semantics(
                checked: checked,
                label: item.name,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: checked ? primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: checked ? primary : textSub,
                      width: 2,
                    ),
                  ),
                  child: checked
                      ? Icon(Icons.check, size: 20, color: onPrimary)
                      : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.name,
                            style: GemaTextStyles.body.copyWith(
                              color: checked ? textDis : text,
                              fontWeight: FontWeight.w600,
                              decoration: checked
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        if (item.foodId == null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryCont,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Manual',
                              style: GemaTextStyles.micro.copyWith(
                                color: onPrimCont,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (quantityLabel.isNotEmpty)
                      Text(
                        quantityLabel,
                        style: GemaTextStyles.dataMono.copyWith(
                          color: checked ? textDis : primary,
                          fontSize: 14,
                          decoration: checked
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    if (detail != null)
                      Text(
                        detail,
                        style: GemaTextStyles.caption.copyWith(
                          color: checked ? textDis : textSub,
                          letterSpacing: 0,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                tooltip: 'Remover ${item.name}',
                icon: Icon(Icons.delete_outline, size: 20, color: textSub),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddManualItemSheet extends StatefulWidget {
  const _AddManualItemSheet({required this.onSubmit});

  final Future<void> Function({
    required String name,
    required String aisle,
    String? quantityText,
  })
  onSubmit;

  @override
  State<_AddManualItemSheet> createState() => _AddManualItemSheetState();
}

class _AddManualItemSheetState extends State<_AddManualItemSheet> {
  final _nameCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  String _aisle = 'outros';
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.onSubmit(
        name: name,
        aisle: _aisle,
        quantityText: _qtyCtrl.text.trim().isEmpty
            ? null
            : _qtyCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Adicionar item manual',
              style: GemaTextStyles.headline.copyWith(color: text),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Item',
                hintText: 'Ex.: Azeite de oliva',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _qtyCtrl,
              decoration: const InputDecoration(
                labelText: 'Quantidade (opcional)',
                hintText: 'Ex.: 500 g, 2 caixas, 1 garrafa',
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'CORREDOR',
              style: GemaTextStyles.caption.copyWith(color: textSub),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final aisle in shoppingAisleOrder)
                  ChoiceChip(
                    label: Text(aisleLabel(aisle)),
                    selected: _aisle == aisle,
                    selectedColor: primaryCont,
                    labelStyle: GemaTextStyles.label.copyWith(
                      color: _aisle == aisle ? onPrimCont : text,
                    ),
                    onSelected: (_) => setState(() => _aisle = aisle),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving || _nameCtrl.text.trim().isEmpty
                    ? null
                    : _submit,
                child: const Text('Adicionar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
