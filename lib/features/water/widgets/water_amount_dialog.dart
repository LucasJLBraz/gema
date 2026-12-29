import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../reminders/models/reminder_settings.dart';

/// Asks for a whole amount in ml between [min] and [max]. The field starts with
/// [initial] (empty when null); [shortcuts] only fill it.
Future<int?> showMlDialog(
  BuildContext context, {
  required String title,
  required int min,
  required int max,
  int? initial,
  List<int> shortcuts = const [],
}) => showDialog<int>(
  context: context,
  builder: (_) => _MlDialog(
    title: title,
    min: min,
    max: max,
    initial: initial,
    shortcuts: shortcuts,
  ),
);

/// Any size is valid; the common ones are shortcuts.
Future<int?> showBottleSizeDialog(BuildContext context, int? current) =>
    showMlDialog(
      context,
      title: 'Tamanho da garrafa',
      min: minBottleMl,
      max: maxBottleMl,
      initial: current,
      shortcuts: const [500, 650, 750, 1000],
    );

class _MlDialog extends StatefulWidget {
  const _MlDialog({
    required this.title,
    required this.min,
    required this.max,
    required this.initial,
    required this.shortcuts,
  });

  final String title;
  final int min;
  final int max;
  final int? initial;
  final List<int> shortcuts;

  @override
  State<_MlDialog> createState() => _MlDialogState();
}

class _MlDialogState extends State<_MlDialog> {
  late final _controller = TextEditingController(
    text: widget.initial?.toString() ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final ml = int.tryParse(_controller.text);
    if (ml == null || ml < widget.min || ml > widget.max) {
      setState(
        () => _error = 'Use um valor de ${widget.min} a ${widget.max} ml.',
      );
      return;
    }
    Navigator.of(context).pop(ml);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const Key('ml-dialog-field'),
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(
            suffixText: 'ml',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _save(),
        ),
        if (widget.shortcuts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final ml in widget.shortcuts)
                ActionChip(
                  label: Text('$ml ml'),
                  onPressed: () => setState(() {
                    _controller.text = '$ml';
                    _error = null;
                  }),
                ),
            ],
          ),
        ],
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
