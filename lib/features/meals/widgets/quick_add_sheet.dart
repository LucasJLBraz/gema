import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/meal.dart';
import '../providers/meal_provider.dart';
import 'recurring_meal_suggestions.dart';

/// Returns `true` when a meal was recorded.
Future<bool?> showQuickAddSheet(
  BuildContext context, {
  DateTime? eatenAt,
  String? planRef,
  String? planSlotId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => QuickAddSheet(
      eatenAt: eatenAt,
      planRef: planRef,
      planSlotId: planSlotId,
    ),
  );
}

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key, this.eatenAt, this.planRef, this.planSlotId});

  final DateTime? eatenAt;
  final String? planRef;
  final String? planSlotId;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final _kcalCtrl = TextEditingController();
  final _proteinCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _kcalCtrl.dispose();
    _proteinCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final kcal = int.tryParse(_kcalCtrl.text) ?? 0;
    if (kcal <= 0 || _saving) return;
    setState(() => _saving = true);
    await ref
        .read(mealQueueNotifierProvider.notifier)
        .createMeal(
          source: MealSource.quickAdd,
          userNote: _noteCtrl.text,
          kcalPoint: kcal,
          proteinPoint: int.tryParse(_proteinCtrl.text) ?? 0,
          capturedAt: widget.eatenAt,
          planRef: widget.planRef,
          planSlotId: widget.planSlotId,
          planFollowed: widget.planSlotId != null ? false : null,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Digitar calorias',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 20),
          // Duplicating records "now", so not when a time or slot is set.
          if (widget.eatenAt == null && widget.planSlotId == null)
            const RecurringMealSuggestions(),
          TextField(
            controller: _kcalCtrl,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Calorias (kcal)',
              hintText: 'Ex.: 500',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _proteinCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Proteína (g, opcional)',
              hintText: 'Ex.: 30',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Descrição (opcional)',
              hintText: 'Ex.: arroz com frango',
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: const Text('Adicionar'),
            ),
          ),
        ],
      ),
    );
  }
}
