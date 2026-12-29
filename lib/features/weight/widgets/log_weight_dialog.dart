import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/algorithms/body_fat_algorithms.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../models/weight_entry.dart';
import '../providers/weight_provider.dart';

class LogWeightDialog extends ConsumerStatefulWidget {
  const LogWeightDialog({super.key});

  @override
  ConsumerState<LogWeightDialog> createState() => _LogWeightDialogState();
}

class _LogWeightDialogState extends ConsumerState<LogWeightDialog> {
  final _kgCtrl = TextEditingController();
  final _watchCtrl = TextEditingController();
  final _scaleCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  bool _hadDeviceReadings = false;

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  Future<void> _prefill() async {
    final List<WeightEntry> entries;
    try {
      entries = await ref.read(weightHistoryProvider.future);
    } catch (_) {
      return; // Without history the dialog simply starts empty.
    }
    if (!mounted) return;
    final today = startOfLocalDay(ref.read(clockProvider)());
    for (final e in entries.where((e) => e.measuredOn == today)) {
      _fill(_kgCtrl, e.weightKg);
      _fill(_watchCtrl, e.bodyFatWatchPct);
      _fill(_scaleCtrl, e.bodyFatScalePct);
      _hadDeviceReadings =
          e.bodyFatWatchPct != null || e.bodyFatScalePct != null;
    }
    setState(() {});
  }

  /// Fills only untouched fields, keeping the full stored precision.
  void _fill(TextEditingController ctrl, double? value) {
    if (value != null && ctrl.text.isEmpty) {
      ctrl.text = value.toString().replaceAll('.', ',');
    }
  }

  @override
  void dispose() {
    _kgCtrl.dispose();
    _watchCtrl.dispose();
    _scaleCtrl.dispose();
    super.dispose();
  }

  static double? _parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  static double? _parseFat(String text) {
    final value = _parse(text);
    return value == null || value < 1 || value > 70 ? null : value;
  }

  static String? _validateFat(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return _parseFat(v) == null ? '1–70%' : null;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final watch = _parseFat(_watchCtrl.text);
    final scale = _parseFat(_scaleCtrl.text);
    await ref
        .read(weightNotifierProvider.notifier)
        .log(
          _parse(_kgCtrl.text)!,
          bodyFatWatchPct: watch,
          bodyFatScalePct: scale,
          clearBodyFat: _hadDeviceReadings && watch == null && scale == null,
        );
    if (mounted) Navigator.of(context).pop(true);
  }

  String? _bodyFatSummary(BodyFatBias? bias) {
    final watch = _parseFat(_watchCtrl.text);
    final scale = _parseFat(_scaleCtrl.text);
    final combined = combineBodyFat(watch, scale, bias);
    if (combined == null) return null;
    final value = formatDecimalPtBr(combined.value);
    if (watch != null && scale != null) {
      return 'Média $value% · diferença '
          '${formatDecimalPtBr((watch - scale).abs())} p.p.';
    }
    if (!combined.corrected) return null;
    return 'Será salvo $value%: estimativa da média dos dois aparelhos, '
        'porque só um foi informado.';
  }

  Widget _fatField(TextEditingController ctrl, String label) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: label, suffixText: '%'),
      validator: _validateFat,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;

    final entries = ref.watch(weightHistoryProvider).valueOrNull ?? [];
    final today = startOfLocalDay(ref.read(clockProvider)());
    final bias = pairedBias([
      for (final e in entries)
        if (e.measuredOn != today) (e.bodyFatWatchPct, e.bodyFatScalePct),
    ]);
    final summary = _bodyFatSummary(bias);

    return AlertDialog(
      title: const Text('Registrar peso'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _kgCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Peso (kg)',
                  suffixText: 'kg',
                  helperText: entries.isEmpty
                      ? null
                      : 'Último: '
                            '${formatDecimalPtBr(entries.last.weightKg)} kg',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Informe o peso';
                  final val = _parse(v);
                  if (val == null || val < 20 || val > 500) {
                    return 'Peso inválido';
                  }
                  return null;
                },
              ),
              _fatField(_watchCtrl, 'Gordura no relógio (%)'),
              _fatField(_scaleCtrl, 'Gordura na balança (%)'),
              if (summary != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    summary,
                    style: GemaTextStyles.body.copyWith(color: textSub),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Salvar'),
        ),
      ],
    );
  }
}
