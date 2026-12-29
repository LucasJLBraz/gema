import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/plan_parser.dart';
import '../models/meal_plan.dart';
import '../providers/plan_provider.dart';

Future<PlanImportResult?> showImportPlanSheet(BuildContext context) {
  return showModalBottomSheet<PlanImportResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const ImportPlanSheet(),
  );
}

class ImportPlanSheet extends ConsumerStatefulWidget {
  const ImportPlanSheet({super.key, this.readClipboard, this.pickJsonFile});

  final Future<String?> Function()? readClipboard;
  final Future<String?> Function()? pickJsonFile;

  @override
  ConsumerState<ImportPlanSheet> createState() => _ImportPlanSheetState();
}

class _ImportPlanSheetState extends ConsumerState<ImportPlanSheet> {
  String? _rawJson;
  PlanDoc? _previewDoc;
  List<PlanValidationError> _validationErrors = const [];
  String? _statusError;
  bool _saving = false;

  Future<void> _pasteFromClipboard() async {
    setState(() {
      _statusError = null;
      _validationErrors = const [];
    });
    final text = widget.readClipboard != null
        ? await widget.readClipboard!()
        : (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() {
        _rawJson = null;
        _previewDoc = null;
        _statusError = 'Área de transferência vazia.';
      });
      return;
    }
    _validateRawJson(text);
  }

  Future<void> _pickFile() async {
    setState(() {
      _statusError = null;
      _validationErrors = const [];
    });
    String? content;
    try {
      if (widget.pickJsonFile != null) {
        content = await widget.pickJsonFile!();
      } else {
        const jsonGroup = XTypeGroup(label: 'JSON', extensions: ['json']);
        final file = await openFile(acceptedTypeGroups: [jsonGroup]);
        if (file == null) return;
        final length = await file.length();
        if (length > maxPlanJsonBytes) {
          if (!mounted) return;
          setState(() {
            _statusError = 'O arquivo excede o limite de 1 MB.';
            _previewDoc = null;
          });
          return;
        }
        // Not readAsString(): for the in-memory files Android returns, it ignores
        // UTF-8 and turns "Café" into "CafÃ©".
        content = utf8.decode(await file.readAsBytes());
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusError =
            'Não foi possível ler o arquivo selecionado. Verifique se é um JSON UTF-8 válido.';
        _previewDoc = null;
      });
      return;
    }
    if (!mounted || content == null) return;
    _validateRawJson(content);
  }

  void _validateRawJson(String raw) {
    final result = parsePlanJson(raw);
    setState(() {
      _rawJson = raw;
      _previewDoc = result.doc;
      _validationErrors = result.errors;
      _statusError = null;
    });
  }

  Future<void> _activate() async {
    final raw = _rawJson;
    if (raw == null || _previewDoc == null || _saving) return;

    setState(() {
      _saving = true;
      _statusError = null;
    });
    try {
      final result = await ref
          .read(planNotifierProvider.notifier)
          .importPlan(raw);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop(result);
      final msg = result.outcome == PlanImportOutcome.reactivatedSame
          ? 'Plano "${result.doc.name}" (rev. ${result.doc.revision}) já estava importado e foi reativado.'
          : 'Plano "${result.doc.name}" (rev. ${result.doc.revision}) ativado.';
      messenger?.showSnackBar(SnackBar(content: Text(msg)));
    } on PlanImportException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusError = e.message;
        _validationErrors = e.validationErrors;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusError = 'Não foi possível importar o plano: $e';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
    final errCont = isDark
        ? GemaColors.darkErrorCont
        : GemaColors.lightErrorCont;
    final onErrCont = isDark
        ? GemaColors.darkOnErrCont
        : GemaColors.lightOnErrCont;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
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
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              children: [
                Text(
                  'Importar plano alimentar',
                  style: GemaTextStyles.headline.copyWith(color: text),
                ),
                const SizedBox(height: 6),
                Text(
                  'Cole o JSON do plano ou escolha um arquivo .json salvo no aparelho.',
                  style: GemaTextStyles.body.copyWith(color: textSub),
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _saving ? null : _pasteFromClipboard,
                        icon: const Icon(Icons.content_paste),
                        label: const Text('Colar JSON'),
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryCont,
                          foregroundColor: onPrimCont,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _saving ? null : _pickFile,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Escolher arquivo'),
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryCont,
                          foregroundColor: onPrimCont,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (_statusError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: errCont,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _statusError!,
                      style: GemaTextStyles.body.copyWith(color: onErrCont),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_validationErrors.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: errCont,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_validationErrors.length} ${_validationErrors.length == 1 ? 'erro encontrado' : 'erros encontrados'}',
                          style: GemaTextStyles.label.copyWith(
                            color: onErrCont,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final err in _validationErrors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $err',
                              style: GemaTextStyles.body.copyWith(
                                color: onErrCont,
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_previewDoc != null) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surfaceVar,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                _previewDoc!.name,
                                style: GemaTextStyles.title.copyWith(
                                  color: text,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: primaryCont,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Rev. ${_previewDoc!.revision}',
                                style: GemaTextStyles.micro.copyWith(
                                  color: onPrimCont,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_previewDoc!.slots.length} refeições · ${_previewDoc!.totalOptions} opções',
                          style: GemaTextStyles.body.copyWith(color: textSub),
                        ),
                        const SizedBox(height: 12),
                        for (final slot in _previewDoc!.slots)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Text(
                                  slot.emoji,
                                  style: const TextStyle(fontSize: 18),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    slot.label,
                                    style: GemaTextStyles.label.copyWith(
                                      color: text,
                                    ),
                                  ),
                                ),
                                Text(
                                  slot.time,
                                  style: GemaTextStyles.dataMono.copyWith(
                                    color: primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _activate,
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Ativar plano'),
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
}
