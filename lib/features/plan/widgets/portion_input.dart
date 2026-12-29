import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/plan_portions.dart';

/// Pieces shared by the suggestion card and the plan sheet.

const portionLevelLabels = {
  PortionLevel.less: 'Menos',
  PortionLevel.planned: 'No plano',
  PortionLevel.more: 'Mais',
};

const offPlanUnknownText =
    'Há algo fora do plano que não consegui estimar. Não entrou no total.';

String formatGrams(double grams) => grams == grams.roundToDouble()
    ? grams.toStringAsFixed(0)
    : grams.toStringAsFixed(1).replaceAll('.', ',');

String kcalRangeText(int min, int max) => 'entre $min e $max kcal';

/// One gram field, pre-filled with the planned mass.
Future<double?> showWeighedDialog(
  BuildContext context, {
  required String food,
  required double plannedGrams,
}) => showDialog<double>(
  context: context,
  builder: (_) => _WeighedDialog(food: food, plannedGrams: plannedGrams),
);

class _WeighedDialog extends StatefulWidget {
  const _WeighedDialog({required this.food, required this.plannedGrams});

  final String food;
  final double plannedGrams;

  @override
  State<_WeighedDialog> createState() => _WeighedDialogState();
}

class _WeighedDialogState extends State<_WeighedDialog> {
  late final _controller = TextEditingController.fromValue(_initial());
  String? _error;

  /// Selected, so typing replaces the planned mass.
  TextEditingValue _initial() {
    final text = formatGrams(widget.plannedGrams);
    return TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final grams = double.tryParse(_controller.text.replaceAll(',', '.'));
    if (!isValidPortionGrams(grams)) {
      setState(
        () => _error =
            'Use um valor acima de 0 até ${formatGrams(maxPortionGrams)} g.',
      );
      return;
    }
    Navigator.of(context).pop(grams);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Quanto pesou?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.food, style: GemaTextStyles.body),
        const SizedBox(height: 12),
        TextField(
          key: const Key('weighed-grams-field'),
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
            LengthLimitingTextInputFormatter(6),
          ],
          decoration: InputDecoration(
            labelText: 'Peso no prato',
            suffixText: 'g',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _save(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton(onPressed: _save, child: const Text('Salvar')),
    ],
  );
}

/// Food outside the plan, with its own estimate and a way to drop it.
class PlanExtraRow extends StatelessWidget {
  const PlanExtraRow({super.key, required this.extra, required this.onRemove});

  final PlanExtra extra;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final grams = extra.grams;
    final kcal = extra.kcalMin == extra.kcalMax
        ? '${extra.kcalPoint} kcal'
        : '${extra.kcalMin}–${extra.kcalMax} kcal';

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                extra.name,
                style: GemaTextStyles.body.copyWith(color: text),
              ),
              Text(
                grams == null ? kcal : '~${grams.round()} g · $kcal',
                style: GemaTextStyles.micro.copyWith(
                  color: textSub,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onRemove,
          icon: const Icon(Icons.close, size: 20),
          tooltip: 'Remover ${extra.name}',
        ),
      ],
    );
  }
}
