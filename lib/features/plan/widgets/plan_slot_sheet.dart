import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../../meals/models/meal.dart';
import '../../meals/providers/meal_provider.dart';
import '../../meals/screens/describe_meal_sheet.dart';
import '../../meals/widgets/quick_add_sheet.dart';
import '../logic/plan_logic.dart';
import '../models/meal_plan.dart';

/// Returns `true` when a meal was recorded. With [confirming], the sheet edits
/// that AI-suggested meal in place of creating a new one.
Future<bool?> showPlanSlotSheet(
  BuildContext context, {
  required PlanDoc plan,
  required PlanSlot slot,
  required PlanSelection initialSelection,
  required bool alreadyLoggedToday,
  String returnTo = '/plan',
  Meal? confirming,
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
      confirming: confirming,
    ),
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
    this.confirming,
  });

  final PlanDoc plan;
  final PlanSlot slot;
  final PlanSelection initialSelection;
  final bool alreadyLoggedToday;
  final String returnTo;
  final Meal? confirming;

  @override
  ConsumerState<PlanSlotSheet> createState() => _PlanSlotSheetState();
}

class _PlanSlotSheetState extends ConsumerState<PlanSlotSheet> {
  late String _variantId;
  late Map<String, Map<String, List<String>>> _selectionsByVariant;
  late DateTime _eatenAt;
  String? _timeError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _eatenAt = widget.confirming?.capturedAt ?? now;

    _variantId =
        widget.slot.variantById(widget.initialSelection.variantId)?.id ??
        widget.slot.variants.first.id;

    _selectionsByVariant = {
      for (final v in widget.slot.variants)
        v.id: v.id == _variantId
            ? {
                for (final g in v.groups)
                  g.id: List<String>.of(
                    widget.initialSelection.groups[g.id] ?? g.defaultOptionIds,
                  ),
              }
            : {
                for (final g in v.groups)
                  g.id: List<String>.of(g.defaultOptionIds),
              },
    };
  }

  PlanVariant get _activeVariant =>
      widget.slot.variantById(_variantId) ?? widget.slot.variants.first;

  Map<String, List<String>> get _activeSelection =>
      _selectionsByVariant[_activeVariant.id]!;

  bool get _hasAnySelection =>
      _activeSelection.values.any((list) => list.isNotEmpty);

  void _selectVariant(String variantId) {
    setState(() => _variantId = variantId);
  }

  void _toggleOption(PlanGroup group, String optionId) {
    setState(() {
      final current = _activeSelection[group.id] ?? const <String>[];
      if (current.contains(optionId)) {
        // Fixed items and optional groups can be deselected directly.
        // Multi-option min:1 groups use the secondary "Não comi este item" action.
        if (group.isFixed || group.min == 0) {
          _activeSelection[group.id] = <String>[];
        }
      } else {
        _activeSelection[group.id] = <String>[optionId];
      }
    });
  }

  void _omitGroup(PlanGroup group) {
    setState(() {
      _activeSelection[group.id] = <String>[];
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

    final day = widget.confirming?.capturedAt ?? now;
    final candidate = DateTime(
      day.year,
      day.month,
      day.day,
      picked.hour,
      picked.minute,
    );
    if (candidate.isAfter(now)) {
      setState(() {
        _timeError = 'Escolha um horário de hoje até agora.';
      });
      return;
    }

    setState(() {
      _eatenAt = candidate;
      _timeError = null;
    });
  }

  Future<void> _register() async {
    if (_saving || !_hasAnySelection) return;

    if (widget.alreadyLoggedToday) {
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
      final confirming = widget.confirming;
      if (confirming != null) {
        await ref
            .read(mealQueueNotifierProvider.notifier)
            .confirmPlanMeal(
              confirming.id,
              plan: widget.plan,
              slotId: widget.slot.id,
              variantId: _activeVariant.id,
              selection: _activeSelection,
              eatenAt: _eatenAt,
            );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      final mealId = await ref
          .read(mealQueueNotifierProvider.notifier)
          .logPlanMeal(
            plan: widget.plan,
            slotId: widget.slot.id,
            variantId: _activeVariant.id,
            selection: _activeSelection,
            eatenAt: _eatenAt,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      final notifier = ref.read(mealQueueNotifierProvider.notifier);
      Navigator.of(context).pop(true);
      messenger?.showSnackBar(
        SnackBar(
          content: Text('${widget.slot.label} registrada.'),
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () => notifier.deleteMeal(mealId),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
                title: const Text('Foto'),
                onTap: () => Navigator.of(ctx).pop('photo'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_note_outlined),
                title: const Text('Descrever'),
                onTap: () => Navigator.of(ctx).pop('describe'),
              ),
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: const Text('Quick Add'),
                onTap: () => Navigator.of(ctx).pop('quick_add'),
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_scanner_outlined),
                title: const Text('Barcode'),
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
      notes.add('Porção em gramas estimada para cálculo aproximado.');
    }
    for (final item in option.items) {
      final food = widget.plan.foods[item.foodId];
      if (food?.note != null && food!.note!.isNotEmpty) {
        notes.add('${food.name}: ${food.note}');
      }
    }
    if (notes.isEmpty) return null;
    return notes.join('\n\n');
  }

  void _showInfoDialog(String title, String body) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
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
    final outline = isDark ? GemaColors.darkOutline : GemaColors.lightOutline;

    final variant = _activeVariant;
    final totals = computeSelectionTotals(
      plan: widget.plan,
      variant: variant,
      selection: _activeSelection,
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
                // Header
                Row(
                  children: [
                    Text(
                      widget.slot.emoji,
                      style: const TextStyle(fontSize: 28),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.slot.label,
                            style: GemaTextStyles.headline.copyWith(
                              color: text,
                            ),
                          ),
                          Text(
                            'Prevista para ${widget.slot.time}',
                            style: GemaTextStyles.caption.copyWith(
                              color: textSub,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (widget.slot.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: surfaceVar,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final note in widget.slot.notes)
                          Text(
                            '• $note',
                            style: GemaTextStyles.body.copyWith(
                              color: textSub,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                // Variant selector (> 1 variant only)
                if (widget.slot.variants.length > 1) ...[
                  const SizedBox(height: 16),
                  Text(
                    'VERSÃO DA REFEIÇÃO',
                    style: GemaTextStyles.caption.copyWith(color: textSub),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final v in widget.slot.variants)
                        ChoiceChip(
                          label: Text(v.label),
                          selected: v.id == _variantId,
                          selectedColor: primaryCont,
                          labelStyle: GemaTextStyles.label.copyWith(
                            color: v.id == _variantId ? onPrimCont : text,
                          ),
                          onSelected: (_) => _selectVariant(v.id),
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 16),

                // Groups
                for (final group in variant.groups) ...[
                  _buildGroup(
                    group: group,
                    isDark: isDark,
                    text: text,
                    textSub: textSub,
                    surfaceVar: surfaceVar,
                    primary: primary,
                    primaryCont: primaryCont,
                    onPrimCont: onPrimCont,
                    outline: outline,
                  ),
                  const SizedBox(height: 14),
                ],

                // Totals summary card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: surfaceVar,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _TotalCell(
                            value: '~${totals.kcal}',
                            label: 'kcal',
                            valueColor: primary,
                            labelColor: textSub,
                          ),
                          _TotalCell(
                            value: '${totals.protein}g',
                            label: 'prot',
                            valueColor: isDark
                                ? GemaColors.chartProteinDark
                                : GemaColors.chartProteinLight,
                            labelColor: textSub,
                          ),
                          _TotalCell(
                            value: '${totals.carb}g',
                            label: 'carb',
                            valueColor: isDark
                                ? GemaColors.chartCarbsDark
                                : GemaColors.chartCarbsLight,
                            labelColor: textSub,
                          ),
                          _TotalCell(
                            value: '${totals.fat}g',
                            label: 'gord',
                            valueColor: isDark
                                ? GemaColors.chartFatDark
                                : GemaColors.chartFatLight,
                            labelColor: textSub,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Valores estimados (~). Óleo de preparo e temperos não estão incluídos.',
                        style: GemaTextStyles.micro.copyWith(
                          color: textSub,
                          letterSpacing: 0,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Horário field
                InkWell(
                  onTap: _pickTime,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: surfaceVar,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.schedule, size: 18, color: textSub),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Horário',
                            style: GemaTextStyles.label.copyWith(color: text),
                          ),
                        ),
                        Text(
                          _formatTime(_eatenAt),
                          style: GemaTextStyles.dataMono.copyWith(
                            color: primary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.chevron_right, size: 18, color: textSub),
                      ],
                    ),
                  ),
                ),
                if (_timeError != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _timeError!,
                    style: GemaTextStyles.micro.copyWith(
                      color: isDark
                          ? GemaColors.darkError
                          : GemaColors.lightError,
                      letterSpacing: 0,
                    ),
                  ),
                ],
                const SizedBox(height: 18),

                if (!_hasAnySelection) ...[
                  Text(
                    'Selecione pelo menos um item para registrar.',
                    style: GemaTextStyles.body.copyWith(
                      color: textSub,
                      fontSize: 13,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                ],

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saving || !_hasAnySelection ? null : _register,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Registrar'),
                  ),
                ),
                if (widget.confirming == null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _saving ? null : _showAteSomethingElse,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        side: BorderSide(color: outline),
                      ),
                      child: const Text('Comi outra coisa'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroup({
    required PlanGroup group,
    required bool isDark,
    required Color text,
    required Color textSub,
    required Color surfaceVar,
    required Color primary,
    required Color primaryCont,
    required Color onPrimCont,
    required Color outline,
  }) {
    final selectedIds = _activeSelection[group.id] ?? const <String>[];

    // Fixed item (single mandatory option) shown as a checkable/uncheckable row
    if (group.isFixed) {
      final option = group.options.first;
      final isSelected = selectedIds.contains(option.id);
      final infoText = _optionInfoText(option);

      return InkWell(
        onTap: () => _toggleOption(group, option.id),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? primaryCont.withValues(alpha: 0.45)
                : surfaceVar,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? primary : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected ? Icons.check_box : Icons.check_box_outline_blank,
                color: isSelected ? primary : textSub,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: GemaTextStyles.label.copyWith(
                        color: text,
                        decoration: isSelected
                            ? null
                            : TextDecoration.lineThrough,
                      ),
                    ),
                    Text(
                      option.measure,
                      style: GemaTextStyles.micro.copyWith(
                        color: textSub,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              if (infoText != null)
                IconButton(
                  icon: Icon(Icons.info_outline, size: 18, color: textSub),
                  tooltip: 'Detalhes do item',
                  onPressed: () => _showInfoDialog(option.label, infoText),
                ),
            ],
          ),
        ),
      );
    }

    // Group with multiple options or optional single option
    final isOmitted = selectedIds.isEmpty;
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
            if (group.min == 1 && group.options.length > 1)
              TextButton(
                onPressed: isOmitted ? null : () => _omitGroup(group),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  isOmitted ? 'Omitido' : 'Não comi este item',
                  style: GemaTextStyles.micro.copyWith(
                    color: isOmitted ? textSub : primary,
                    letterSpacing: 0,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in group.options)
              _buildOptionChip(
                group: group,
                option: option,
                selected: selectedIds.contains(option.id),
                text: text,
                textSub: textSub,
                surfaceVar: surfaceVar,
                primary: primary,
                primaryCont: primaryCont,
                onPrimCont: onPrimCont,
                outline: outline,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildOptionChip({
    required PlanGroup group,
    required PlanOption option,
    required bool selected,
    required Color text,
    required Color textSub,
    required Color surfaceVar,
    required Color primary,
    required Color primaryCont,
    required Color onPrimCont,
    required Color outline,
  }) {
    final infoText = _optionInfoText(option);
    return InkWell(
      onTap: () => _toggleOption(group, option.id),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? primaryCont : surfaceVar,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? primary : outline.withValues(alpha: 0.4),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  option.label,
                  style: GemaTextStyles.label.copyWith(
                    color: selected ? onPrimCont : text,
                  ),
                ),
                Text(
                  option.measure,
                  style: GemaTextStyles.micro.copyWith(
                    color: selected
                        ? onPrimCont.withValues(alpha: 0.8)
                        : textSub,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
            if (infoText != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () => _showInfoDialog(option.label, infoText),
                child: Icon(
                  Icons.info_outline,
                  size: 16,
                  color: selected ? onPrimCont : textSub,
                ),
              ),
            ],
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
    return Column(
      children: [
        Text(value, style: GemaTextStyles.title.copyWith(color: valueColor)),
        Text(
          label,
          style: GemaTextStyles.micro.copyWith(
            color: labelColor,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}
