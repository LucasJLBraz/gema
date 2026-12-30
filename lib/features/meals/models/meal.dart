import 'package:isar/isar.dart';

part 'meal.g.dart';

enum MealStatus { provisional, queued, processing, done, error }

enum MealSource { aiPhoto, barcode, quickAdd, manual, plan }

/// Sources whose kcal carry a range; day totals use it.
bool hasKcalRange(Meal meal) =>
    meal.source == MealSource.aiPhoto || meal.source == MealSource.plan;

@collection
class Meal {
  Id id = Isar.autoIncrement;

  @Index()
  late DateTime capturedAt;

  String? photoPath;
  List<String> photoPaths = [];
  DateTime? photoDeletedAt;
  String userNote = '';

  /// Returns all photo paths associated with this meal, preserving backward
  /// compatibility with legacy records that only populated [photoPath].
  @ignore
  List<String> get allPhotoPaths {
    if (photoPaths.isNotEmpty) return photoPaths;
    if (photoPath != null && photoPath!.isNotEmpty) return [photoPath!];
    return const [];
  }

  @Enumerated(EnumType.name)
  late MealSource source;

  @Enumerated(EnumType.name)
  late MealStatus status;

  int kcalMin = 0;
  int kcalMax = 0;
  int kcalPoint = 0;

  int carbMin = 0;
  int carbMax = 0;
  int carbPoint = 0;

  int proteinMin = 0;
  int proteinMax = 0;
  int proteinPoint = 0;

  int fatMin = 0;
  int fatMax = 0;
  int fatPoint = 0;

  String? aiConfidence;
  String? aiRawJson;
  String? aiEmoji;
  int retryCount = 0;

  // Tracks if user manually edited kcalPoint (for reconciliation logic in §9.2)
  bool userEditedKcal = false;

  // Meal plan linkage (nullable for backward compatibility with existing records)
  String? planRef; // "<planId>@<revision>"
  String? planSlotId;
  String? planVariantId;
  String? planSelectionJson; // {"carbo":["pao"],"proteina":["ovos"]}
  bool? planFollowed; // true = opção do plano; false = comeu outra coisa
  String? planDetailJson; // portions and extras, see PlanDetail
  bool? planRefining; // true while the second analysis is owed

  late DateTime createdAt;
  late DateTime updatedAt;

  // Back-link to components
  @Backlink(to: 'meal')
  final components = IsarLinks<MealComponent>();
}

@collection
class MealComponent {
  Id id = Isar.autoIncrement;

  final meal = IsarLink<Meal>();

  late String name;
  late String normalizedTag;
  int kcalPoint = 0;
  int? proteinPoint;
  int? carbPoint;
  int? fatPoint;
  late String grupoAlimentar;
  late String metodoPreparo;
  int? estimatedMassG;
}
