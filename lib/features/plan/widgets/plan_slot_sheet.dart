import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../../meals/models/meal.dart';
import '../../meals/providers/meal_provider.dart';
import '../../meals/screens/describe_meal_sheet.dart';
import '../../meals/widgets/quick_add_sheet.dart';
import '../../reminders/widgets/slot_time_control.dart';
import '../logic/food_swap.dart';
import '../logic/plan_logic.dart';
import '../models/meal_plan.dart';
import 'log_plan_slot.dart';
import 'plan_group_picker.dart';
import 'portion_input.dart';

/// Returns `true` when a meal was recorded. With [editing], the sheet edits
/// that meal (an AI suggestion or an earlier record) in place of creating one.
Future<bool?> showPlanSlotSheet(
  BuildContext context, {
  required PlanDoc plan,
  required PlanSlot slot,
  required PlanSelection initialSelection,
  required bool alreadyLoggedToday,
  String returnTo = '/plan',
  Meal? editing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => PlanSlotSheet(
      plan: plan,
      slot: slot,
      initialSelection: initialSelection,
      alreadyLoggedToday: alreadyLoggedToday,
      returnTo: returnTo,
      editing: editing,
    ),
  );
}

/// Opens a slot of the day: to correct today's record when there is one,
/// otherwise to register it.
Future<bool?> openPlanSlot(
  BuildContext context, {
  required PlanDoc plan,
  required ResolvedSlotState slotState,
}) {
  final slot = slotState.slot;
  final recorded = slotState.loggedMeals
      .where(
        (m) =>
            m.planFollowed == true &&
            m.planRef == plan.ref &&
            slot.variantById(m.planVariantId ?? '') != null,
      )
      .lastOrNull;
  return showPlanSlotSheet(
    context,
    plan: plan,
    // The state's slot may carry today's swap as an extra option.
    slot: plan.slotById(slot.id) ?? slot,
    initialSelection: recorded == null
        ? slotState.initialSelection
        : PlanSelection(
            variantId: recorded.planVariantId!,
            groups: decodePlanSelection(recorded.planSelectionJson),
          ),
    alreadyLoggedToday: slotState.isLogged,
    editing: recorded,
  );
}

class PlanSlotSheet extends ConsumerStatefulWidget {
  const PlanSlotSheet({
    super.key,
    required this.plan,
    required this.slot,
    required this.initialSelection,
    required this.alreadyLoggedToday,
    this.returnTo = '/plan',
    this.editing,
  });

  final PlanDoc plan;
  final PlanSlot slot;
  final PlanSelection initialSelection;
  final bool alreadyLoggedToday;
  final String returnTo;
  final Meal? editing;

  @override
  ConsumerState<PlanSlotSheet> createState() => _PlanSlotSheetState();
}

class _PlanSlotSheetState extends ConsumerState<PlanSlotSheet> {
  late String _variantId;
  late Map<String, Map<String, List<String>>> _selectionsByVariant;
  late DateTime _eatenAt;
  String? _timeError;
  bool _saving = false;

  /// Group whose alternatives are showing; one at a time keeps the meal on
  /// screen.
  String? _openGroupId;

  /// Portions per variant and group, and the food eaten outside the plan.
  late Map<String, Map<String, PlanPortion>> _portionsByVariant;
  late List<PlanExtra> _extras;

  /// Something outside the plan was seen and is not estimated yet.
  late bool _offPlan;
  late bool _refining;

  /// Last plan option chosen per variant/group: what a swap stands in for.
  final _referenceIds = <String, String>{};

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _eatenAt = widget.editing?.capturedAt ?? _defaultTime(now);

    _variantId =
        widget.slot.variantById(widget.initialSelection.variantId)?.id ??
        widget.slot.variants.first.id;

    _selectionsByVariant = {
      for (final v in widget.slot.variants)
        v.id: v.id == _variantId
            ? {
                for (final g in v.groups)
                  g.id: [
                    // Unknown ids (restored backup, changed plan) are dropped.
                    for (final id
                        in widget.initialSelection.groups[g.id] ??
                            g.defaultOptionIds)
                      if (resolveOption(widget.plan, g, id) != null) id,
                  ],
              }
            : {
                for (final g in v.groups)
                  g.id: List<String>.of(g.defaultOptionIds),
              },
    };
    final saved = PlanDetail.decode(widget.editing?.planDetailJson);
    _portionsByVariant = {
      for (final v in widget.slot.variants)
        v.id: v.id == _variantId ? {...saved.portions} : {},
    };
    _extras = [...saved.extras];
    _offPlan = saved.offPlan;
    _refining = widget.editing?.planRefining == true;
    // The second analysis may land while the sheet is open.
    final editing = widget.editing;
    if (editing != null && editing.planRefining == true) {
      ref.listenManual(mealByIdProvider(editing.id), (_, next) {
        final meal = next.valueOrNull;
        if (meal != null && meal.planRefining != true) _adoptRefinement(meal);
      }, fireImmediately: true);
    }
    for (final g in _activeVariant.groups) {
      final id = _activeSelection[g.id]?.firstOrNull;
      if (id != null && !isSwapId(id)) {
        _referenceIds['${_activeVariant.id}/${g.id}'] = id;
      }
    }
  }

  /// Takes in what the analysis found, keeping what the user already changed.
  void _adoptRefinement(Meal meal) {
    final found = PlanDetail.decode(meal.planDetailJson);
    final portions = _portionsByVariant[meal.planVariantId];
    setState(() {
      if (portions != null) {
        for (final MapEntry(:key, :value) in found.portions.entries) {
          if (portions[key]?.basis == PortionBasis.photo) portions[key] = value;
        }
      }
      if (_extras.isEmpty) _extras = [...found.extras];
      _refining = false;
      _offPlan = _offPlan && found.offPlan;
    });
  }

  /// The plan plus the swaps chosen in the variant on screen.
  PlanDoc get _planWithSwaps => withSwapOptions(
    widget.plan,
    widget.slot.id,
    _activeVariant.id,
    _activeSelection,
  );

  PlanOption _referenceOption(PlanGroup group) =>
      group.optionById(
        _referenceIds['${_activeVariant.id}/${group.id}'] ??
            group.defaultOptionIds.firstOrNull ??
            '',
      ) ??
      group.options.first;

  /// Now, or the slot's own time when its window is already over: someone
  /// logging lunch at night did not have lunch at night.
  DateTime _defaultTime(DateTime now) {
    final status = computeSlotStatus(
      slots: widget.plan.slots,
      slotIndex: widget.plan.slots.indexWhere((s) => s.id == widget.slot.id),
      now: now,
      isLogged: false,
    );
    if (status != PlanSlotStatus.unlogged) return now;
    return DateTime(
      now.year,
      now.month,
      now.day,
      widget.slot.hour,
      widget.slot.minute,
    );
  }

  PlanVariant get _activeVariant =>
      widget.slot.variantById(_variantId) ?? widget.slot.variants.first;

  Map<String, List<String>> get _activeSelection =>
      _selectionsByVariant[_activeVariant.id]!;

  Map<String, PlanPortion> get _activePortions =>
      _portionsByVariant[_activeVariant.id]!;

  /// What would be saved: portions of groups left empty are dropped.
  PlanDetail get _detail => PlanDetail(
    portions: {
      for (final MapEntry(:key, :value) in _activePortions.entries)
        if (_activeSelection[key]?.isNotEmpty ?? false) key: value,
    },
    extras: _extras,
    offPlan: _offPlan,
  );

  /// Correcting a meal already recorded, as opposed to an AI suggestion.
  bool get _isEditingRecord => widget.editing?.planFollowed ?? false;

  bool get _hasAnySelection =>
      _activeSelection.values.any((list) => list.isNotEmpty);

  void _selectVariant(String variantId) {
    setState(() {
      _variantId = variantId;
      _openGroupId = null;
    });
  }

  void _choose(PlanGroup group, String? optionId) {
    HapticFeedback.selectionClick();
    setState(() {
      // Another food, another portion.
      if (_activeSelection[group.id]?.firstOrNull != optionId) {
        _activePortions.remove(group.id);
        // The new choice may well be the food that did not fit the plan.
        _offPlan = false;
      }
      _activeSelection[group.id] = optionId == null ? [] : [optionId];
      if (optionId != null && !isSwapId(optionId)) {
        _referenceIds['${_activeVariant.id}/${group.id}'] = optionId;
      }
      _openGroupId = null;
    });
  }

  Future<void> _pickTime() async {
    final now = ref.read(clockProvider)();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eatenAt),
      helpText: 'Horário da refeição',
    );
    if (picked == null || !mounted) return;

    final day = widget.editing?.capturedAt ?? now;
    final candidate = DateTime(
      day.year,
      day.month,
      day.day,
      picked.hour,
      picked.minute,
    );
    if (candidate.isAfter(now)) {
      setState(() {
        _timeError = 'Escolha um horário que já passou.';
      });
      return;
    }

    setState(() {
      _eatenAt = candidate;
      _timeError = null;
    });
  }

  Future<void> _register({bool asNew = false}) async {
    if (_saving || !_hasAnySelection) return;
    final editing = asNew ? null : widget.editing;

    if (editing == null && widget.alreadyLoggedToday) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Adicionar outro registro?'),
          content: const Text(
            'Já há um registro nesta refeição. Adicionar outro?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Adicionar'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() => _saving = true);
    try {
      if (editing != null) {
        await ref
            .read(mealQueueNotifierProvider.notifier)
            .savePlanMeal(
              editing.id,
              plan: _planWithSwaps,
              slotId: widget.slot.id,
              variantId: _activeVariant.id,
              selection: _activeSelection,
              eatenAt: _eatenAt,
              detail: _detail,
            );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      final mealId = await ref
          .read(mealQueueNotifierProvider.notifier)
          .logPlanMeal(
            plan: _planWithSwaps,
            slotId: widget.slot.id,
            variantId: _activeVariant.id,
            selection: _activeSelection,
            eatenAt: _eatenAt,
            detail: _detail,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      final notifier = ref.read(mealQueueNotifierProvider.notifier);
      Navigator.of(context).pop(true);
      messenger?.showSnackBar(
        planLoggedSnackBar(widget.slot, () => notifier.deleteMeal(mealId)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _judgeByPhoto() {
    final router = GoRouter.maybeOf(context);
    final route = judgePhotoRoute(
      widget.plan,
      widget.slot,
      eatenAt: _eatenAt,
      returnTo: widget.returnTo,
    );
    Navigator.of(context).pop();
    router?.push(route);
  }

  Future<void> _showAteSomethingElse() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Comi outra coisa',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Escolha como registrar esta refeição fora do plano:',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Tirar foto'),
                onTap: () => Navigator.of(ctx).pop('photo'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_note_outlined),
                title: const Text('Descrever'),
                onTap: () => Navigator.of(ctx).pop('describe'),
              ),
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: const Text('Digitar calorias'),
                onTap: () => Navigator.of(ctx).pop('quick_add'),
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_scanner_outlined),
                title: const Text('Código de barras'),
                onTap: () => Navigator.of(ctx).pop('barcode'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null || !mounted) return;

    final planRef = widget.plan.ref;
    final slotId = widget.slot.id;
    final eatenAt = _eatenAt;
    final returnTo = widget.returnTo;

    final rootContext = Navigator.of(context, rootNavigator: false).context;
    final router = GoRouter.maybeOf(context);
    Navigator.of(context).pop();

    if (choice == 'quick_add') {
      if (rootContext.mounted) {
        await showQuickAddSheet(
          rootContext,
          eatenAt: eatenAt,
          planRef: planRef,
          planSlotId: slotId,
        );
      }
      return;
    }

    if (choice == 'describe') {
      if (rootContext.mounted) {
        await showModalBottomSheet<void>(
          context: rootContext,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => DescribeMealSheet(
            eatenAt: eatenAt,
            planRef: planRef,
            planSlotId: slotId,
            returnTo: returnTo,
          ),
        );
      }
      return;
    }

    final params = <String, String>{
      'planRef': planRef,
      'planSlotId': slotId,
      'eatenAtMs': '${eatenAt.millisecondsSinceEpoch}',
      'returnTo': returnTo,
    };

    if (choice == 'photo') {
      final uri = Uri(path: '/capture', queryParameters: params);
      router?.push(uri.toString());
    } else if (choice == 'barcode') {
      final uri = Uri(path: '/barcode', queryParameters: params);
      router?.push(uri.toString());
    }
  }

  String? _optionInfoText(PlanOption option) {
    final notes = <String>[];
    if (option.gramsEstimated) {
      notes.add('Peso da porção estimado.');
    }
    for (final item in option.items) {
      final food = widget.plan.foods[item.foodId];
      if (food?.note != null && food!.note!.isNotEmpty) {
        notes.add(food.note!);
      }
    }
    if (notes.isEmpty) return null;
    return notes.join(' ');
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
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

    final variant = _activeVariant;
    final swapped = _planWithSwaps;
    final shownVariant =
        swapped.slotById(widget.slot.id)?.variantById(variant.id) ?? variant;
    final estimate = computePlanMeal(
      plan: swapped,
      variant: shownVariant,
      selection: _activeSelection,
      detail: _detail,
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.95,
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
                Row(
                  children: [
                    Text(
                      widget.slot.emoji,
                      style: const TextStyle(fontSize: 28),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.slot.label,
                        style: GemaTextStyles.headline.copyWith(color: text),
                      ),
                    ),
                    if (widget.editing == null)
                      IconButton(
                        tooltip: 'Avaliar porções pela foto',
                        onPressed: _saving ? null : _judgeByPhoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                        color: primary,
                      ),
                    TextButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text(_formatTime(_eatenAt)),
                      style: TextButton.styleFrom(foregroundColor: primary),
                    ),
                  ],
                ),
                if (_timeError != null)
                  Text(
                    _timeError!,
                    style: GemaTextStyles.label.copyWith(
                      color: isDark
                          ? GemaColors.darkError
                          : GemaColors.lightError,
                    ),
                  ),
                SlotTimeControl(
                  slotId: widget.slot.id,
                  prefix: 'Horário no plano: ',
                ),
                if (widget.slot.variants.length > 1) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final v in widget.slot.variants)
                        ChoiceChip(
                          label: Text(v.label),
                          selected: v.id == _variantId,
                          showCheckmark: false,
                          selectedColor: primaryCont,
                          labelStyle: GemaTextStyles.button.copyWith(
                            color: v.id == _variantId ? onPrimCont : text,
                          ),
                          onSelected: (_) => _selectVariant(v.id),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                for (final group in variant.groups)
                  PlanGroupPicker(
                    key: ValueKey('${variant.id}/${group.id}'),
                    plan: widget.plan,
                    group: group,
                    selectedId: _activeSelection[group.id]?.firstOrNull,
                    reference: _referenceOption(group),
                    open: _openGroupId == group.id,
                    noteFor: _optionInfoText,
                    onToggleOpen: () => setState(
                      () => _openGroupId = _openGroupId == group.id
                          ? null
                          : group.id,
                    ),
                    onChoose: (id) => _choose(group, id),
                    footer: _portionMenu(
                      shownVariant.groupById(group.id) ?? group,
                      textSub: textSub,
                    ),
                  ),
                if (_extras.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Fora do plano',
                    style: GemaTextStyles.caption.copyWith(color: textSub),
                  ),
                  for (final extra in _extras)
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: PlanExtraRow(
                        extra: extra,
                        onRemove: () => setState(
                          () => _extras = [..._extras]..remove(extra),
                        ),
                      ),
                    ),
                ],
                if (_offPlan) ...[
                  const SizedBox(height: 12),
                  Text(
                    _refining
                        ? 'Conferindo itens fora do plano…'
                        : offPlanUnknownText,
                    style: GemaTextStyles.body.copyWith(color: textSub),
                  ),
                ],
                const SizedBox(height: 16),
                for (final note in [
                  ...widget.slot.notes,
                  'Valores estimados, sem óleo de preparo e temperos.',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      note,
                      style: GemaTextStyles.caption.copyWith(
                        color: textSub,
                        letterSpacing: 0,
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _buildFooter(isDark: isDark, estimate: estimate),
        ],
      ),
    );
  }

  /// One button per eaten group, not chips, to keep the sheet short.
  Widget _portionMenu(PlanGroup group, {required Color textSub}) {
    final options = selectedInGroup(group, _activeSelection);
    if (options.isEmpty) return const SizedBox.shrink();

    final portion = _activePortions[group.id];
    final label = portion?.basis == PortionBasis.weighed
        ? 'pesei ${formatGrams(portion!.grams!)} g'
        : portionLevelLabels[portion?.level ?? PortionLevel.planned]!
              .toLowerCase();

    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<String>(
        tooltip: 'Mudar a porção de ${group.label}',
        initialValue: portion?.basis == PortionBasis.weighed
            ? 'weighed'
            : (portion?.level ?? PortionLevel.planned).name,
        onSelected: (value) async {
          var chosen = value == 'weighed'
              ? null
              : PlanPortion(level: PortionLevel.values.byName(value));
          if (chosen == null) {
            final grams = await showWeighedDialog(
              context,
              food: options.map((o) => o.label).join(' + '),
              plannedGrams: plannedGrams(options),
            );
            if (grams != null) chosen = PlanPortion.weighed(grams);
          }
          if (chosen == null || !mounted) return;
          setState(() => _activePortions[group.id] = chosen!);
        },
        itemBuilder: (_) => [
          for (final MapEntry(:key, :value) in portionLevelLabels.entries)
            PopupMenuItem(value: key.name, child: Text(value)),
          const PopupMenuItem(value: 'weighed', child: Text('Pesei…')),
        ],
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Porção: $label',
                    style: GemaTextStyles.label.copyWith(color: textSub),
                  ),
                ),
                Icon(Icons.arrow_drop_down, color: textSub),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Always visible, so a reminder leads to a recorded meal without scrolling.
  Widget _buildFooter({required bool isDark, required PlanEstimate estimate}) {
    final totals = estimate.point;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final registerButton = ElevatedButton(
      onPressed: _saving || !_hasAnySelection ? null : _register,
      child: _saving
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(_isEditingRecord ? 'Salvar' : 'Registrar'),
    );

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: isDark ? GemaColors.darkDivider : GemaColors.lightDivider,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasAnySelection)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _TotalCell(
                    value: '~${totals.kcal}',
                    label: 'kcal',
                    valueColor: isDark
                        ? GemaColors.darkPrimary
                        : GemaColors.lightPrimary,
                    labelColor: textSub,
                  ),
                  _TotalCell(
                    value: '${totals.protein}g',
                    label: 'proteína',
                    valueColor: isDark
                        ? GemaColors.chartProteinDark
                        : GemaColors.chartProteinLight,
                    labelColor: textSub,
                  ),
                  _TotalCell(
                    value: '${totals.carb}g',
                    label: 'carboidrato',
                    valueColor: isDark
                        ? GemaColors.chartCarbsDark
                        : GemaColors.chartCarbsLight,
                    labelColor: textSub,
                  ),
                  _TotalCell(
                    value: '${totals.fat}g',
                    label: 'gordura',
                    valueColor: isDark
                        ? GemaColors.chartFatDark
                        : GemaColors.chartFatLight,
                    labelColor: textSub,
                  ),
                ],
              )
            else
              Text(
                'Selecione pelo menos um item para registrar.',
                style: GemaTextStyles.body.copyWith(color: textSub),
                textAlign: TextAlign.center,
              ),
            if (_hasAnySelection && estimate.min.kcal != estimate.max.kcal)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  kcalRangeText(estimate.min.kcal, estimate.max.kcal),
                  style: GemaTextStyles.micro.copyWith(
                    color: textSub,
                    letterSpacing: 0,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (widget.editing != null && !_isEditingRecord)
              registerButton
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : _isEditingRecord
                          ? () => _register(asNew: true)
                          : _showAteSomethingElse,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        _isEditingRecord
                            ? 'Registrar outra'
                            : 'Comi outra coisa',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: registerButton),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _TotalCell extends StatelessWidget {
  const _TotalCell({
    required this.value,
    required this.label,
    required this.valueColor,
    required this.labelColor,
  });

  final String value;
  final String label;
  final Color valueColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    // Shrinks instead of overflowing on narrow screens with large text.
    return Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          children: [
            Text(
              value,
              style: GemaTextStyles.title.copyWith(color: valueColor),
            ),
            Text(
              label,
              style: GemaTextStyles.micro.copyWith(
                color: labelColor,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
