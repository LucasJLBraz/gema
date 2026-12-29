import 'dart:io';

import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../features/meals/models/meal.dart';
import '../../features/plan/logic/plan_logic.dart';
import '../../features/weight/models/weight_entry.dart';
import '../db/database.dart';

/// Escapes a single CSV field according to RFC 4180.
///
/// Fields containing commas, double quotes, CR (`\r`) or LF (`\n`) are
/// enclosed in double quotes, with any embedded double quote doubled (`""`).
String escapeCsvField(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

/// Formats a list of CSV cells as a single RFC 4180 row.
String formatCsvRow(Iterable<Object?> fields) {
  return fields.map((f) => escapeCsvField('${f ?? ''}')).join(',');
}

/// Builds a pure RFC 4180 CSV string for [meals].
String buildMealsCsv(List<Meal> meals) {
  final buffer = StringBuffer(
    'data,hora,fonte,kcal,proteina_g,carb_g,gordura_g,nota\n',
  );
  // An unconfirmed AI suggestion is not something the user ate yet.
  for (final m in meals.where((m) => !isPlanSuggestion(m))) {
    buffer.writeln(
      formatCsvRow([
        _formatCsvDate(m.capturedAt),
        _formatCsvTime(m.capturedAt),
        m.source.name,
        m.kcalPoint,
        m.proteinPoint,
        m.carbPoint,
        m.fatPoint,
        m.userNote,
      ]),
    );
  }
  return buffer.toString();
}

/// Builds a pure RFC 4180 CSV string for [weights].
String buildWeightsCsv(List<WeightEntry> weights) {
  final buffer = StringBuffer(
    'data,peso_kg,gordura_corporal_pct,'
    'gordura_relogio_pct,gordura_balanca_pct\n',
  );
  for (final w in weights) {
    buffer.writeln(
      formatCsvRow([
        _formatCsvDate(w.measuredOn),
        w.weightKg,
        w.bodyFatPct ?? '',
        w.bodyFatWatchPct ?? '',
        w.bodyFatScalePct ?? '',
      ]),
    );
  }
  return buffer.toString();
}

String _formatCsvDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _formatCsvTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _csvDateTag(DateTime now) =>
    '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';

class DataExportService {
  DataExportService({
    Future<Directory> Function()? tempDirectoryProvider,
    Future<void> Function(List<XFile> files, String subject)? shareFiles,
    DateTime Function()? clock,
  }) : _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
       _shareFiles = shareFiles ?? _defaultShareFiles,
       _clock = clock ?? DateTime.now;

  final Future<Directory> Function() _tempDirectoryProvider;
  final Future<void> Function(List<XFile> files, String subject) _shareFiles;
  final DateTime Function() _clock;

  static Future<void> _defaultShareFiles(
    List<XFile> files,
    String subject,
  ) async {
    await SharePlus.instance.share(ShareParams(files: files, subject: subject));
  }

  Future<void> exportCsv({Isar? targetIsar}) async {
    final db = targetIsar ?? isar;
    final meals = await db.meals
        .filter()
        .statusEqualTo(MealStatus.done)
        .or()
        .statusEqualTo(MealStatus.provisional)
        .sortByCapturedAt()
        .findAll();

    final weights = await db.weightEntrys.where().sortByMeasuredOn().findAll();

    final dir = await _tempDirectoryProvider();
    final tag = _csvDateTag(_clock());
    final mealsFile = File('${dir.path}/gema_refeicoes_$tag.csv')
      ..writeAsStringSync(buildMealsCsv(meals));
    final weightFile = File('${dir.path}/gema_peso_$tag.csv')
      ..writeAsStringSync(buildWeightsCsv(weights));

    await _shareFiles([
      XFile(mealsFile.path),
      XFile(weightFile.path),
    ], 'GEMA — Exportação CSV $tag');
  }
}
