import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/export/backup_service.dart';
import '../../../core/export/data_export_service.dart';
import '../../../core/theme/app_theme.dart';
import 'restore_backup_sheet.dart';

class DataSettingsSection extends ConsumerStatefulWidget {
  const DataSettingsSection({
    super.key,
    required this.surfaceVar,
    required this.textSub,
    required this.primary,
    this.dataExportService,
    this.backupService,
    this.pickBackupFile,
    this.onRestored,
  });

  final Color surfaceVar;
  final Color textSub;
  final Color primary;
  final DataExportService? dataExportService;
  final BackupService? backupService;
  final BackupFilePicker? pickBackupFile;
  final VoidCallback? onRestored;

  @override
  ConsumerState<DataSettingsSection> createState() =>
      _DataSettingsSectionState();
}

class _DataSettingsSectionState extends ConsumerState<DataSettingsSection> {
  late final DataExportService _csvService =
      widget.dataExportService ?? DataExportService();
  late final BackupService _backupService =
      widget.backupService ?? BackupService();

  bool _exportingCsv = false;
  bool _exportingBackup = false;

  Future<void> _handleExportCsv() async {
    if (_exportingCsv) return;
    setState(() => _exportingCsv = true);
    try {
      await _csvService.exportCsv();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Não foi possível exportar CSV: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingCsv = false);
    }
  }

  Future<void> _handleBackup() async {
    if (_exportingBackup) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Fazer backup dos dados'),
        content: const Text(
          'O arquivo de backup contém dados de saúde (refeições, peso, metas, água e planos). '
          'Guarde-o em local seguro.\n\n'
          'Por segurança e tamanho, o backup não inclui a chave Gemini nem os arquivos de foto.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _exportingBackup = true);
    try {
      await _backupService.exportBackup();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('Não foi possível gerar o backup: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingBackup = false);
    }
  }

  Future<void> _handleRestore() async {
    final result = await showRestoreBackupSheet(
      context,
      backupService: _backupService,
      pickBackupFile: widget.pickBackupFile,
    );
    if (result != null && mounted) {
      widget.onRestored?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final divider = isDark
        ? GemaColors.darkOutlineVar
        : GemaColors.lightOutlineVar;

    return Container(
      decoration: BoxDecoration(
        color: widget.surfaceVar,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          _DataActionTile(
            icon: Icons.table_chart_outlined,
            title: 'Exportar CSV',
            subtitle: 'Refeições e histórico de peso em planilhas',
            primary: widget.primary,
            textSub: widget.textSub,
            loading: _exportingCsv,
            onTap: _handleExportCsv,
          ),
          Divider(height: 1, indent: 14, endIndent: 14, color: divider),
          _DataActionTile(
            icon: Icons.backup_outlined,
            title: 'Fazer backup',
            subtitle: 'Salva histórico, metas, água e planos em JSON',
            primary: widget.primary,
            textSub: widget.textSub,
            loading: _exportingBackup,
            onTap: _handleBackup,
          ),
          Divider(height: 1, indent: 14, endIndent: 14, color: divider),
          _DataActionTile(
            icon: Icons.restore_outlined,
            title: 'Restaurar backup',
            subtitle: 'Substitui os dados atuais por um backup JSON',
            primary: widget.primary,
            textSub: widget.textSub,
            loading: false,
            onTap: _handleRestore,
          ),
        ],
      ),
    );
  }
}

class _DataActionTile extends StatelessWidget {
  const _DataActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.primary,
    required this.textSub,
    required this.loading,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color primary;
  final Color textSub;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: loading ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: primary, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: GemaTextStyles.label),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GemaTextStyles.micro.copyWith(
                      color: textSub,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            if (loading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(Icons.chevron_right, color: textSub, size: 20),
          ],
        ),
      ),
    );
  }
}
