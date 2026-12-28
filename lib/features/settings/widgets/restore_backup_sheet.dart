import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/export/backup_service.dart';
import '../../../core/theme/app_theme.dart';

typedef BackupFilePicker = Future<String?> Function();

Future<RestoreResult?> showRestoreBackupSheet(
  BuildContext context, {
  BackupService? backupService,
  BackupFilePicker? pickBackupFile,
}) {
  return showModalBottomSheet<RestoreResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => RestoreBackupSheet(
      backupService: backupService,
      pickBackupFile: pickBackupFile,
    ),
  );
}

class RestoreBackupSheet extends ConsumerStatefulWidget {
  const RestoreBackupSheet({
    super.key,
    this.backupService,
    this.pickBackupFile,
  });

  final BackupService? backupService;
  final BackupFilePicker? pickBackupFile;

  @override
  ConsumerState<RestoreBackupSheet> createState() => _RestoreBackupSheetState();
}

class _RestoreBackupSheetState extends ConsumerState<RestoreBackupSheet> {
  late final BackupService _backupService =
      widget.backupService ?? BackupService();

  ParsedBackup? _parsedBackup;
  List<String> _validationErrors = const [];
  String? _statusError;
  String? _backupBeforeNotice;
  bool _backingUpBefore = false;
  bool _restoring = false;

  Future<void> _pickFile() async {
    setState(() {
      _statusError = null;
      _validationErrors = const [];
      _backupBeforeNotice = null;
    });

    String? content;
    try {
      if (widget.pickBackupFile != null) {
        content = await widget.pickBackupFile!();
      } else {
        const jsonGroup = XTypeGroup(label: 'JSON', extensions: ['json']);
        final file = await openFile(acceptedTypeGroups: [jsonGroup]);
        if (file == null) return;
        final length = await file.length();
        if (length > maxBackupJsonBytes) {
          if (!mounted) return;
          setState(() {
            _parsedBackup = null;
            _statusError =
                'O arquivo excede o limite de 50 MB suportado para backup.';
          });
          return;
        }
        final bytes = await file.readAsBytes();
        content = utf8.decode(bytes);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _parsedBackup = null;
        _statusError =
            'Não foi possível ler o arquivo selecionado. Verifique se é um JSON UTF-8 válido.';
      });
      return;
    }

    if (!mounted || content == null) return;

    final result = parseAndValidateBackup(content);
    setState(() {
      _parsedBackup = result.backup;
      _validationErrors = result.errors;
      _statusError = null;
    });
  }

  Future<void> _backupCurrentBeforeRestore() async {
    if (_backingUpBefore || _restoring) return;
    setState(() {
      _backingUpBefore = true;
      _statusError = null;
      _backupBeforeNotice = null;
    });
    try {
      await _backupService.exportBackup();
      if (!mounted) return;
      setState(() {
        _backupBeforeNotice = 'Backup dos dados atuais gerado com sucesso.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusError = 'Não foi possível fazer o backup atual: $e';
      });
    } finally {
      if (mounted) setState(() => _backingUpBefore = false);
    }
  }

  Future<void> _confirmRestore() async {
    final backup = _parsedBackup;
    if (backup == null || _restoring || _backingUpBefore) return;

    setState(() {
      _restoring = true;
      _statusError = null;
    });

    try {
      final result = await _backupService.restore(backup);
      invalidateAllAppProviders(ref);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop(result);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Backup restaurado com sucesso.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusError = 'Não foi possível restaurar o backup: $e';
      });
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    String pad2(int n) => n.toString().padLeft(2, '0');
    return '${pad2(local.day)}/${pad2(local.month)}/${local.year} às ${pad2(local.hour)}:${pad2(local.minute)}';
  }

  String _plural(int count, String singular, String plural) =>
      '$count ${count == 1 ? singular : plural}';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;
    final err = isDark ? GemaColors.darkError : GemaColors.lightError;
    final errCont = isDark
        ? GemaColors.darkErrorCont
        : GemaColors.lightErrorCont;
    final onErrCont = isDark
        ? GemaColors.darkOnErrCont
        : GemaColors.lightOnErrCont;
    final success = isDark ? GemaColors.darkSuccess : GemaColors.lightSuccess;
    final successCont = isDark
        ? GemaColors.darkSuccessCont
        : GemaColors.lightSuccessCont;

    final busy = _restoring || _backingUpBefore;
    final preview = _parsedBackup?.preview;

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
                  'Restaurar backup',
                  style: GemaTextStyles.headline.copyWith(color: text),
                ),
                const SizedBox(height: 6),
                Text(
                  'Escolha um arquivo .json de backup do GEMA. O arquivo é validado por completo antes de alterar seus dados.',
                  style: GemaTextStyles.body.copyWith(color: textSub),
                ),
                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: busy ? null : _pickFile,
                    icon: const Icon(Icons.folder_open),
                    label: Text(
                      preview == null
                          ? 'Escolher arquivo'
                          : 'Escolher outro arquivo',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: primaryCont,
                      foregroundColor: onPrimCont,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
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
                        for (final e in _validationErrors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $e',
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

                if (preview != null) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: surfaceVar,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Prévia do backup',
                          style: GemaTextStyles.title.copyWith(color: text),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Exportado em ${_formatDateTime(preview.exportedAt)}',
                          style: GemaTextStyles.body.copyWith(color: textSub),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _PreviewChip(
                              label: _plural(
                                preview.mealCount,
                                'refeição',
                                'refeições',
                              ),
                              background: primaryCont,
                              foreground: onPrimCont,
                            ),
                            _PreviewChip(
                              label: _plural(
                                preview.weightCount,
                                'peso',
                                'pesos',
                              ),
                              background: primaryCont,
                              foreground: onPrimCont,
                            ),
                            _PreviewChip(
                              label: _plural(
                                preview.planCount,
                                'plano',
                                'planos',
                              ),
                              background: primaryCont,
                              foreground: onPrimCont,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: errCont,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: onErrCont,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Isto substitui todos os dados atuais',
                                style: GemaTextStyles.label.copyWith(
                                  color: onErrCont,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'A chave Gemini e os arquivos de foto não são incluídos no backup.',
                                style: GemaTextStyles.body.copyWith(
                                  color: onErrCont,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (_backupBeforeNotice != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: successCont,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _backupBeforeNotice!,
                        style: GemaTextStyles.body.copyWith(
                          color: success,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : _backupCurrentBeforeRestore,
                      icon: _backingUpBefore
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.backup_outlined),
                      label: const Text('Fazer backup antes'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: busy ? null : _confirmRestore,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: err,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: _restoring
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Restaurar'),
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

class _PreviewChip extends StatelessWidget {
  const _PreviewChip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GemaTextStyles.label.copyWith(color: foreground),
      ),
    );
  }
}
