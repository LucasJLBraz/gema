import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../logic/market_catalog.dart';
import '../logic/plan_logic.dart';
import '../logic/shopping_list_logic.dart';
import '../models/meal_plan.dart';
import '../models/shopping_list.dart';
import '../providers/shopping_list_provider.dart';
import 'market_picker_sheet.dart';
import 'shopping_wish_field.dart';

Future<bool?> showShoppingConfigSheet(
  BuildContext context, {
  required PlanDoc plan,
  required List<ResolvedSlotState> slots,
  ShoppingList? previousList,
  bool preserveManualItems = false,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => ShoppingConfigSheet(
      plan: plan,
      slots: slots,
      previousList: previousList,
      preserveManualItems: preserveManualItems,
    ),
  );
}

class ShoppingConfigSheet extends ConsumerStatefulWidget {
  const ShoppingConfigSheet({
    super.key,
    required this.plan,
    required this.slots,
    this.previousList,
    this.preserveManualItems = false,
  });

  final PlanDoc plan;
  final List<ResolvedSlotState> slots;
  final ShoppingList? previousList;
  final bool preserveManualItems;

  @override
  ConsumerState<ShoppingConfigSheet> createState() =>
      _ShoppingConfigSheetState();
}

class _ShoppingConfigSheetState extends ConsumerState<ShoppingConfigSheet> {
  late ShoppingConfig _config;
  late bool _reusedPrevious;
  late DateTime _today;
  bool _saving = false;
  String? _openSlotId;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _today = dateOnly(now);
    final initialSelections = {
      for (final s in widget.slots) s.slot.id: s.initialSelection,
    };
    final suggestion = suggestShoppingConfig(
      plan: widget.plan,
      now: now,
      initialSelections: initialSelections,
      previousList: widget.previousList,
    );
    _config = suggestion.config;
    _reusedPrevious = suggestion.reusedPrevious;
  }

  void _setDays(int newDays) {
    setState(() {
      _config = updateShoppingConfigDays(
        config: _config,
        plan: widget.plan,
        newDays: newDays,
      );
    });
  }

  Future<void> _pickStartDate() async {
    final firstDate = _today.subtract(const Duration(days: 7));
    final lastDate = _today.add(const Duration(days: 60));
    final initial = _config.startsOn.isBefore(firstDate)
        ? firstDate
        : (_config.startsOn.isAfter(lastDate) ? lastDate : _config.startsOn);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Data inicial das compras',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _config = _config.copyWith(startsOn: dateOnly(picked));
    });
  }

  void _stepVariantDays(PlanSlot slot, String variantId, int delta) {
    setState(() {
      _config = adjustSlotVariantDays(
        config: _config,
        slot: slot,
        targetVariantId: variantId,
        delta: delta,
      );
    });
  }

  void _toggleGroupOption({
    required PlanSlot slot,
    required PlanVariant variant,
    required PlanGroup group,
    required String optionId,
  }) {
    final slotCfg = _config.slots[slot.id];
    if (slotCfg == null) return;
    final vDays = slotCfg.daysForVariant(variant.id);
    final variantGroups = Map<String, ShoppingGroupConfig>.of(
      slotCfg.groupsByVariant[variant.id] ?? const {},
    );
    final currentCfg =
        variantGroups[group.id] ??
        ShoppingGroupConfig(
          optionIds: const [],
          days: group.min == 0 ? 0 : null,
        );

    final nextIds = List<String>.of(currentCfg.optionIds);
    var nextOptDays = currentCfg.days;

    if (nextIds.contains(optionId)) {
      if (group.min >= 1 && nextIds.length <= 1) {
        // Mandatory group keeps at least one selected option.
        return;
      }
      nextIds.remove(optionId);
      if (group.min == 0 && nextIds.isEmpty) {
        nextOptDays = 0;
      }
    } else {
      nextIds.add(optionId);
      if (group.min == 0 && (nextOptDays == null || nextOptDays == 0)) {
        nextOptDays = vDays;
      }
    }

    // Keep optionIds in canonical JSON order.
    final orderedIds = [
      for (final opt in group.options)
        if (nextIds.contains(opt.id)) opt.id,
    ];

    variantGroups[group.id] = ShoppingGroupConfig(
      optionIds: List.unmodifiable(orderedIds),
      days: group.min == 0 ? (nextOptDays ?? 0) : null,
    );

    _updateVariantGroups(slot.id, variant.id, variantGroups);
  }

  void _stepOptionalGroupDays({
    required PlanSlot slot,
    required PlanVariant variant,
    required PlanGroup group,
    required int delta,
  }) {
    final slotCfg = _config.slots[slot.id];
    if (slotCfg == null) return;
    final vDays = slotCfg.daysForVariant(variant.id);
    final variantGroups = Map<String, ShoppingGroupConfig>.of(
      slotCfg.groupsByVariant[variant.id] ?? const {},
    );
    final currentCfg =
        variantGroups[group.id] ??
        const ShoppingGroupConfig(optionIds: [], days: 0);

    final nextDays = ((currentCfg.days ?? 0) + delta).clamp(0, vDays);
    var nextIds = currentCfg.optionIds;
    if (nextDays > 0 && nextIds.isEmpty && group.options.isNotEmpty) {
      nextIds = group.defaultOptionIds.isNotEmpty
          ? List.unmodifiable(group.defaultOptionIds)
          : [group.options.first.id];
    }

    variantGroups[group.id] = ShoppingGroupConfig(
      optionIds: nextIds,
      days: nextDays,
    );
    _updateVariantGroups(slot.id, variant.id, variantGroups);
  }

  void _updateVariantGroups(
    String slotId,
    String variantId,
    Map<String, ShoppingGroupConfig> updatedGroups,
  ) {
    final slotCfg = _config.slots[slotId];
    if (slotCfg == null) return;
    final nextGroupsByVariant =
        Map<String, Map<String, ShoppingGroupConfig>>.of(
          slotCfg.groupsByVariant,
        )..[variantId] = Map.unmodifiable(updatedGroups);

    final nextSlots = Map<String, ShoppingSlotConfig>.of(_config.slots)
      ..[slotId] = slotCfg.copyWith(
        groupsByVariant: Map.unmodifiable(nextGroupsByVariant),
      );

    setState(() {
      _config = _config.copyWith(slots: Map.unmodifiable(nextSlots));
    });
  }

  void _stepOptionDays({
    required PlanSlot slot,
    required PlanVariant variant,
    required PlanGroup group,
    required ShoppingGroupConfig groupCfg,
    required int groupDays,
    required String optionId,
    required int delta,
  }) {
    _updateVariantGroups(slot.id, variant.id, {
      ...?_config.slots[slot.id]?.groupsByVariant[variant.id],
      group.id: adjustGroupOptionDays(
        group: group,
        config: groupCfg,
        groupDays: groupDays,
        optionId: optionId,
        delta: delta,
      ),
    });
  }

  Future<void> _pickProducts(PlanFood food) async {
    final ids = await showMarketPickerSheet(
      context,
      plan: widget.plan,
      config: _config,
      food: food,
    );
    if (ids == null || !mounted) return;
    setState(() => _config = _config.withMarketChoice(food.id, ids));
  }

  /// Chosen products of each generic food in [option], with the picker action.
  List<Widget> _marketRows(PlanOption option, Color textSub) => [
    for (final item in option.items)
      if (widget.plan.foods[item.foodId] case final food?)
        if (detectMarketFamily(food) != null)
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    marketChoiceNames(
                      resolveMarketChoices(
                        plan: widget.plan,
                        config: _config,
                        food: food,
                      ),
                    ),
                    style: GemaTextStyles.caption.copyWith(
                      color: textSub,
                      letterSpacing: 0,
                      height: 1.4,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _pickProducts(food),
                  child: const Text('Escolher'),
                ),
              ],
            ),
          ),
  ];

  Future<void> _submit() async {
    if (_saving) return;
    final error = validateShoppingConfig(config: _config, plan: widget.plan);
    if (error != null) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(shoppingListNotifierProvider.notifier)
          .generateAndSave(
            plan: widget.plan,
            config: _config,
            preserveManualItems: widget.preserveManualItems,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatDateLabel(DateTime date) {
    String pad2(int n) => n.toString().padLeft(2, '0');
    final formatted = '${pad2(date.day)}/${pad2(date.month)}/${date.year}';
    final tomorrow = DateTime(_today.year, _today.month, _today.day + 1);
    if (dateOnly(date) == tomorrow) {
      return '$formatted (amanhã)';
    }
    if (dateOnly(date) == _today) {
      return '$formatted (hoje)';
    }
    return formatted;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;
    final errorColor = isDark ? GemaColors.darkError : GemaColors.lightError;

    final validationError = validateShoppingConfig(
      config: _config,
      plan: widget.plan,
    );

    final variety = shoppingVariety(_config, widget.plan);

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (_, scrollCtrl) => Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark
                  ? GemaColors.darkOutlineVar
                  : GemaColors.lightOutlineVar,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
              children: [
                Text(
                  'Configurar lista de mercado',
                  style: GemaTextStyles.headline.copyWith(color: text),
                ),
                const SizedBox(height: 4),
                Text(
                  'A lista segue suas escolhas do plano. Edite uma refeição para variar.',
                  style: GemaTextStyles.body.copyWith(color: textSub),
                ),
                if (_reusedPrevious) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: primaryCont.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.history, size: 16, color: onPrimCont),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Usando a configuração da última lista.',
                            style: GemaTextStyles.label.copyWith(
                              color: onPrimCont,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Period card (days + start date)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: surfaceVar,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Período',
                                  style: GemaTextStyles.label.copyWith(
                                    color: text,
                                  ),
                                ),
                                Text(
                                  'Entre 1 e 14 dias',
                                  style: GemaTextStyles.micro.copyWith(
                                    color: textSub,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _StepperControl(
                            valueLabel:
                                '${_config.days} ${_config.days == 1 ? 'dia' : 'dias'}',
                            canDecrement: _config.days > minShoppingDays,
                            canIncrement: _config.days < maxShoppingDays,
                            decrementTooltip: 'Diminuir dias',
                            incrementTooltip: 'Aumentar dias',
                            onDecrement: () => _setDays(_config.days - 1),
                            onIncrement: () => _setDays(_config.days + 1),
                            primary: primary,
                            text: text,
                            textSub: textSub,
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      InkWell(
                        onTap: _pickStartDate,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                                color: textSub,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Início',
                                  style: GemaTextStyles.label.copyWith(
                                    color: text,
                                  ),
                                ),
                              ),
                              Flexible(
                                flex: 3,
                                child: Text(
                                  _formatDateLabel(_config.startsOn),
                                  textAlign: TextAlign.end,
                                  style: GemaTextStyles.dataMono.copyWith(
                                    color: primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: textSub,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                ShoppingWishField(
                  plan: widget.plan,
                  config: _config,
                  onChanged: (next) => setState(() => _config = next),
                ),
                const SizedBox(height: 16),

                if (variety.available) ...[
                  Text(
                    'Variedade',
                    style: GemaTextStyles.label.copyWith(color: text),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('Repetir')),
                        ButtonSegment(value: 2, label: Text('2 opções')),
                        ButtonSegment(value: 3, label: Text('3 opções')),
                      ],
                      selected: {if (variety.level != null) variety.level!},
                      emptySelectionAllowed: true,
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        minimumSize: WidgetStatePropertyAll(Size(48, 48)),
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 8),
                        ),
                      ),
                      // Tapping the selected segment sends an empty set.
                      onSelectionChanged: (next) {
                        if (next.isEmpty) return;
                        setState(
                          () => _config = applyVariety(
                            _config,
                            widget.plan,
                            next.first,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Per-slot configuration cards
                for (final slot in widget.plan.slots)
                  _buildSlotCard(
                    slot: slot,
                    text: text,
                    textSub: textSub,
                    surfaceVar: surfaceVar,
                    primary: primary,
                  ),

                if (validationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    validationError,
                    style: GemaTextStyles.body.copyWith(
                      color: errorColor,
                      fontSize: 13,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving || validationError != null
                      ? null
                      : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Gerar lista'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What this slot will buy, in one line per variant in use. Options that
  /// share the days show how many each one gets.
  String _slotSummary(PlanSlot slot, ShoppingSlotConfig slotCfg) {
    final lines = <String>[];
    for (final variant in slot.variants) {
      final vDays = slotCfg.daysForVariant(variant.id);
      if (vDays <= 0) continue;
      final parts = <String>[];
      for (final group in variant.groups) {
        if (group.isFixed) {
          parts.add(group.options.first.label);
          continue;
        }
        final cfg = slotCfg.groupsByVariant[variant.id]?[group.id];
        if (cfg == null) continue;
        final groupDays = group.min == 0 ? (cfg.days ?? 0) : vDays;
        final chosen = [
          for (final option in group.options)
            if (cfg.optionIds.contains(option.id)) option,
        ];
        if (groupDays <= 0 || chosen.isEmpty) continue;
        final days = groupOptionDays(
          group: group,
          config: cfg,
          groupDays: groupDays,
        );
        final showDays = chosen.length > 1 || groupDays < vDays;
        for (var i = 0; i < chosen.length; i++) {
          parts.add(
            showDays ? '${chosen[i].label} ${_days(days[i])}' : chosen[i].label,
          );
        }
      }
      lines.add(parts.join(' · '));
    }
    return lines.join('\n');
  }

  Widget _buildSlotCard({
    required PlanSlot slot,
    required Color text,
    required Color textSub,
    required Color surfaceVar,
    required Color primary,
  }) {
    final slotCfg = _config.slots[slot.id];
    if (slotCfg == null) return const SizedBox.shrink();

    final open = _openSlotId == slot.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              button: true,
              expanded: open,
              child: InkWell(
                onTap: () =>
                    setState(() => _openSlotId = open ? null : slot.id),
                child: Row(
                  children: [
                    Text(slot.emoji, style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            slot.label,
                            style: GemaTextStyles.option.copyWith(color: text),
                          ),
                          if (!open)
                            Text(
                              _slotSummary(slot, slotCfg),
                              style: GemaTextStyles.caption.copyWith(
                                color: textSub,
                                letterSpacing: 0,
                                height: 1.4,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Text(
                            open ? 'Fechar' : 'Editar',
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
                    ),
                  ],
                ),
              ),
            ),
            if (open) ...[
              // Multi-variant day split controls
              if (slot.variants.length > 1) ...[
                const SizedBox(height: 12),
                Text(
                  'DIAS POR VERSÃO (TOTAL: ${_config.days})',
                  style: GemaTextStyles.caption.copyWith(color: textSub),
                ),
                const SizedBox(height: 6),
                for (final variant in slot.variants) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            variant.label,
                            style: GemaTextStyles.body.copyWith(color: text),
                          ),
                        ),
                        _StepperControl(
                          valueLabel: _days(slotCfg.daysForVariant(variant.id)),
                          canDecrement: slotCfg.daysForVariant(variant.id) > 0,
                          canIncrement:
                              slotCfg.daysForVariant(variant.id) < _config.days,
                          decrementTooltip: 'Menos dias de ${variant.label}',
                          incrementTooltip: 'Mais dias de ${variant.label}',
                          onDecrement: () =>
                              _stepVariantDays(slot, variant.id, -1),
                          onIncrement: () =>
                              _stepVariantDays(slot, variant.id, 1),
                          primary: primary,
                          text: text,
                          textSub: textSub,
                        ),
                      ],
                    ),
                  ),
                ],
              ],

              // Groups for each active variant (vDays > 0)
              for (final variant in slot.variants)
                if (slotCfg.daysForVariant(variant.id) > 0) ...[
                  const SizedBox(height: 12),
                  if (slot.variants.length > 1) ...[
                    Text(
                      '${variant.label} · ${slotCfg.daysForVariant(variant.id)} ${slotCfg.daysForVariant(variant.id) == 1 ? 'dia' : 'dias'}',
                      style: GemaTextStyles.label.copyWith(color: primary),
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (final group in variant.groups) ...[
                    _buildGroupSection(
                      slot: slot,
                      variant: variant,
                      vDays: slotCfg.daysForVariant(variant.id),
                      group: group,
                      groupCfg:
                          slotCfg.groupsByVariant[variant.id]?[group.id] ??
                          const ShoppingGroupConfig(optionIds: []),
                      text: text,
                      textSub: textSub,
                      surfaceVar: surfaceVar,
                      primary: primary,
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGroupSection({
    required PlanSlot slot,
    required PlanVariant variant,
    required int vDays,
    required PlanGroup group,
    required ShoppingGroupConfig groupCfg,
    required Color text,
    required Color textSub,
    required Color surfaceVar,
    required Color primary,
  }) {
    if (group.isFixed) {
      final opt = group.options.first;
      final box = Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: surfaceVar,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    opt.label,
                    style: GemaTextStyles.label.copyWith(color: text),
                  ),
                  Text(
                    opt.measure,
                    style: GemaTextStyles.micro.copyWith(
                      color: textSub,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '$vDays ${vDays == 1 ? 'dia' : 'dias'}',
              style: GemaTextStyles.dataMono.copyWith(
                color: textSub,
                fontSize: 12,
              ),
            ),
          ],
        ),
      );
      return Column(children: [box, ..._marketRows(opt, textSub)]);
    }

    final isOptional = group.min == 0;
    final activeDays = isOptional ? (groupCfg.days ?? 0) : vDays;
    // Chosen options in plan order, each with its share of the group's days.
    final chosen = [
      for (final option in group.options)
        if (groupCfg.optionIds.contains(option.id)) option.id,
    ];
    final days = activeDays > 0 && chosen.length > 1
        ? groupOptionDays(group: group, config: groupCfg, groupDays: activeDays)
        : const <int>[];
    void step(String optionId, int delta) => _stepOptionDays(
      slot: slot,
      variant: variant,
      group: group,
      groupCfg: groupCfg,
      groupDays: activeDays,
      optionId: optionId,
      delta: delta,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                group.label.toUpperCase(),
                style: GemaTextStyles.caption.copyWith(color: textSub),
              ),
            ),
            if (isOptional)
              _StepperControl(
                valueLabel: '$activeDays de ${_days(vDays)}',
                canDecrement: activeDays > 0,
                canIncrement: activeDays < vDays,
                decrementTooltip: 'Menos dias de ${group.label}',
                incrementTooltip: 'Mais dias de ${group.label}',
                onDecrement: () => _stepOptionalGroupDays(
                  slot: slot,
                  variant: variant,
                  group: group,
                  delta: -1,
                ),
                onIncrement: () => _stepOptionalGroupDays(
                  slot: slot,
                  variant: variant,
                  group: group,
                  delta: 1,
                ),
                primary: primary,
                text: text,
                textSub: textSub,
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (final option in group.options) ...[
          _RotationOptionRow(
            label: option.label,
            measure: option.measure,
            selected: groupCfg.optionIds.contains(option.id),
            text: text,
            textSub: textSub,
            primary: primary,
            onTap: () => _toggleGroupOption(
              slot: slot,
              variant: variant,
              group: group,
              optionId: option.id,
            ),
          ),
          if (days.isNotEmpty && chosen.contains(option.id))
            Align(
              alignment: Alignment.centerRight,
              child: _StepperControl(
                valueLabel: _days(days[chosen.indexOf(option.id)]),
                canDecrement: days[chosen.indexOf(option.id)] > 1,
                // Another option must have a day to give.
                canIncrement: Iterable<int>.generate(
                  days.length,
                ).any((i) => i != chosen.indexOf(option.id) && days[i] > 1),
                decrementTooltip: 'Menos dias de ${option.label}',
                incrementTooltip: 'Mais dias de ${option.label}',
                onDecrement: () => step(option.id, -1),
                onIncrement: () => step(option.id, 1),
                primary: primary,
                text: text,
                textSub: textSub,
              ),
            ),
          if (groupCfg.optionIds.contains(option.id))
            ..._marketRows(option, textSub),
        ],
      ],
    );
  }
}

String _days(int n) => n == 1 ? '1 dia' : '$n dias';

class _StepperControl extends StatelessWidget {
  const _StepperControl({
    required this.valueLabel,
    required this.canDecrement,
    required this.canIncrement,
    required this.decrementTooltip,
    required this.incrementTooltip,
    required this.onDecrement,
    required this.onIncrement,
    required this.primary,
    required this.text,
    required this.textSub,
  });

  final String valueLabel;
  final bool canDecrement;
  final bool canIncrement;
  final String decrementTooltip;
  final String incrementTooltip;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final Color primary;
  final Color text;
  final Color textSub;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: canDecrement ? onDecrement : null,
          tooltip: decrementTooltip,
          icon: Icon(
            Icons.remove_circle_outline,
            color: canDecrement ? primary : textSub.withValues(alpha: 0.4),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64),
          child: Text(
            valueLabel,
            style: GemaTextStyles.dataMono.copyWith(color: text),
            textAlign: TextAlign.center,
          ),
        ),
        IconButton(
          onPressed: canIncrement ? onIncrement : null,
          tooltip: incrementTooltip,
          icon: Icon(
            Icons.add_circle_outline,
            color: canIncrement ? primary : textSub.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}

class _RotationOptionRow extends StatelessWidget {
  const _RotationOptionRow({
    required this.label,
    required this.measure,
    required this.selected,
    required this.text,
    required this.textSub,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final String measure;
  final bool selected;
  final Color text;
  final Color textSub;
  final Color primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: selected,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_box : Icons.check_box_outline_blank,
                size: 20,
                color: selected ? primary : textSub,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: GemaTextStyles.button.copyWith(color: text),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  measure,
                  textAlign: TextAlign.end,
                  style: GemaTextStyles.caption.copyWith(
                    color: textSub,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
