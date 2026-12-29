import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/food_search.dart';
import '../models/meal.dart';
import '../providers/food_history_provider.dart';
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
  final _gramsCtrl = TextEditingController();
  bool _saving = false;
  bool _searching = false;

  /// The search result the fields came from, scaled by [_factor]. Its carb and
  /// fat are saved along.
  FoodHit? _hit;
  double _factor = 1;

  /// The grams field still drives the numbers (a product not edited by hand).
  bool _byGrams = false;

  @override
  void dispose() {
    _kcalCtrl.dispose();
    _proteinCtrl.dispose();
    _noteCtrl.dispose();
    _gramsCtrl.dispose();
    super.dispose();
  }

  void _pick(FoodHit hit) {
    FocusScope.of(context).unfocus();
    setState(() {
      _hit = hit;
      _byGrams = hit.isProduct;
      _searching = false;
      _noteCtrl.text = hit.name;
      _gramsCtrl.text = '100';
      _fill(1);
    });
  }

  void _fill(double factor) {
    _factor = factor;
    final hit = _hit!;
    _kcalCtrl.text = factor > 0 ? '${(hit.kcal * factor).round()}' : '';
    _proteinCtrl.text = factor > 0 ? '${(hit.protein * factor).round()}' : '';
  }

  double get _grams =>
      double.tryParse(_gramsCtrl.text.replaceAll(',', '.')) ?? 0;

  String? _kcalError;

  Future<void> _save() async {
    final kcal = int.tryParse(_kcalCtrl.text) ?? 0;
    if (_saving) return;
    if (kcal <= 0) {
      setState(() => _kcalError = 'Informe as calorias');
      return;
    }
    setState(() => _saving = true);
    final hit = _hit;
    var carb = 0;
    var fat = 0;
    if (hit != null) {
      // A kcal typed by hand scales carb and fat with it.
      final base = (hit.kcal * _factor).round();
      final scale = _factor * (base > 0 ? kcal / base : 1);
      carb = (hit.carb * scale).round();
      fat = (hit.fat * scale).round();
    }
    await ref
        .read(mealQueueNotifierProvider.notifier)
        .createMeal(
          source: _byGrams ? MealSource.barcode : MealSource.quickAdd,
          // Same note as a meal recorded by the barcode screen.
          userNote: _byGrams
              ? '${_noteCtrl.text} — ${_grams.round()}g'
              : _noteCtrl.text,
          kcalPoint: kcal,
          proteinPoint: int.tryParse(_proteinCtrl.text) ?? 0,
          carbPoint: carb,
          fatPoint: fat,
          capturedAt: widget.eatenAt,
          planRef: widget.planRef,
          planSlotId: widget.planSlotId,
          planFollowed: widget.planSlotId != null ? false : null,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(foodHistoryProvider).valueOrNull ?? const [];
    final hits = _searching
        ? searchFoodHits(history, _noteCtrl.text)
        : const <FoodHit>[];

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
          TextField(
            controller: _noteCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'O que você comeu?',
              hintText: 'Ex.: arroz com frango',
            ),
            onChanged: (text) => setState(() {
              _searching = true;
              // Another food: the carb and fat of the result no longer apply.
              if (_hit != null && !text.startsWith(_hit!.name)) {
                _hit = null;
                _byGrams = false;
              }
            }),
          ),
          for (final hit in hits)
            ListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              leading: Icon(
                hit.isProduct ? Icons.qr_code_scanner : Icons.history,
              ),
              title: Text(
                hit.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                hit.isProduct
                    ? '${hit.kcal.round()} kcal por 100 g'
                    : '${hit.kcal.round()} kcal · '
                          '${hit.protein.round()} g de proteína',
              ),
              onTap: () => _pick(hit),
            ),
          const SizedBox(height: 14),
          // Duplicating records "now", so not when a time or slot is set.
          if (_noteCtrl.text.isEmpty &&
              widget.eatenAt == null &&
              widget.planSlotId == null)
            const RecurringMealSuggestions(),
          if (_byGrams) ...[
            TextField(
              controller: _gramsCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Gramas',
                suffixText: 'g',
              ),
              onChanged: (_) => setState(() => _fill(_grams / 100)),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _kcalCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Calorias (kcal)',
              hintText: 'Ex.: 500',
            ).copyWith(errorText: _kcalError),
            onChanged: (_) {
              if (_byGrams || _kcalError != null) {
                setState(() {
                  _byGrams = false;
                  _kcalError = null;
                });
              }
            },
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
