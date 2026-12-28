import 'dart:convert';

import '../../../core/nutrition/food_tags.dart';
import '../models/meal_plan.dart';

const maxPlanJsonBytes = 1024 * 1024;
const expectedPlanFormat = 'gema.meal_plan';
const supportedPlanSchemaVersion = 1;

final _planIdRegex = RegExp(r'^[a-z0-9_-]+$');
final _timeRegex = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

class PlanValidationError {
  const PlanValidationError({required this.path, required this.message});

  final String path;
  final String message;

  @override
  String toString() => path.isEmpty ? message : '$path: $message';
}

class PlanParseResult {
  const PlanParseResult({required this.doc, required this.errors});

  final PlanDoc? doc;
  final List<PlanValidationError> errors;

  bool get isValid => doc != null && errors.isEmpty;
}

PlanParseResult parsePlanJson(String rawJson) {
  final errors = <PlanValidationError>[];

  final byteLength = utf8.encode(rawJson).length;
  if (byteLength > maxPlanJsonBytes) {
    errors.add(
      const PlanValidationError(
        path: '',
        message: 'arquivo excede o limite de 1 MB',
      ),
    );
    return PlanParseResult(doc: null, errors: List.unmodifiable(errors));
  }

  Object? decoded;
  try {
    decoded = jsonDecode(rawJson);
  } on FormatException catch (e) {
    errors.add(
      PlanValidationError(path: '', message: 'JSON inválido (${e.message})'),
    );
    return PlanParseResult(doc: null, errors: List.unmodifiable(errors));
  }

  if (decoded is! Map<String, dynamic>) {
    errors.add(
      const PlanValidationError(
        path: '',
        message: 'a raiz do JSON deve ser um objeto',
      ),
    );
    return PlanParseResult(doc: null, errors: List.unmodifiable(errors));
  }

  // Root fields
  final format = decoded['format'];
  if (format is! String || format != expectedPlanFormat) {
    errors.add(
      const PlanValidationError(
        path: 'format',
        message: 'deve ser exatamente "$expectedPlanFormat"',
      ),
    );
  }

  final schemaVersion = decoded['schema_version'];
  int? validSchemaVersion;
  if (schemaVersion is! int) {
    errors.add(
      const PlanValidationError(
        path: 'schema_version',
        message: 'deve ser um número inteiro igual a 1',
      ),
    );
  } else if (schemaVersion > supportedPlanSchemaVersion) {
    errors.add(
      PlanValidationError(
        path: 'schema_version',
        message: 'versão $schemaVersion não suportada — atualize o app',
      ),
    );
  } else if (schemaVersion < 1) {
    errors.add(
      const PlanValidationError(
        path: 'schema_version',
        message: 'deve ser igual a 1',
      ),
    );
  } else {
    validSchemaVersion = schemaVersion;
  }

  final planId = decoded['plan_id'];
  String? validPlanId;
  if (planId is! String || !_planIdRegex.hasMatch(planId)) {
    errors.add(
      const PlanValidationError(
        path: 'plan_id',
        message: 'deve conter apenas letras minúsculas, números, "_" ou "-"',
      ),
    );
  } else {
    validPlanId = planId;
  }

  final revision = decoded['revision'];
  int? validRevision;
  if (revision is! int || revision < 1) {
    errors.add(
      const PlanValidationError(
        path: 'revision',
        message: 'deve ser um número inteiro maior ou igual a 1',
      ),
    );
  } else {
    validRevision = revision;
  }

  final name = decoded['name'];
  String? validName;
  if (name is! String || name.trim().isEmpty) {
    errors.add(
      const PlanValidationError(path: 'name', message: 'não pode ser vazio'),
    );
  } else {
    validName = name.trim();
  }

  // Foods
  final foodsMap = <String, PlanFood>{};
  final declaredFoodIds = <String>{};
  final rawFoods = decoded['foods'];
  if (rawFoods is! Map<String, dynamic> || rawFoods.isEmpty) {
    errors.add(
      const PlanValidationError(
        path: 'foods',
        message: 'deve ser um mapa não vazio de alimentos',
      ),
    );
  } else {
    declaredFoodIds.addAll(rawFoods.keys);
    for (final entry in rawFoods.entries) {
      final foodId = entry.key;
      final path = 'foods.$foodId';
      if (foodId.trim().isEmpty) {
        errors.add(
          PlanValidationError(
            path: path,
            message: 'id do alimento não pode ser vazio',
          ),
        );
        continue;
      }
      final parsedFood = _parseFood(foodId, entry.value, path, errors);
      if (parsedFood != null) {
        foodsMap[foodId] = parsedFood;
      }
    }
  }

  // Slots
  final slots = <PlanSlot>[];
  final rawSlots = decoded['slots'];
  if (rawSlots is! List || rawSlots.isEmpty) {
    errors.add(
      const PlanValidationError(
        path: 'slots',
        message: 'deve conter de 1 a 10 refeições',
      ),
    );
  } else {
    if (rawSlots.length > 10) {
      errors.add(
        const PlanValidationError(
          path: 'slots',
          message: 'deve conter no máximo 10 refeições',
        ),
      );
    }
    final seenSlotIds = <String>{};
    int? previousTimeMinutes;
    for (var i = 0; i < rawSlots.length; i++) {
      final slotPath = 'slots[$i]';
      final rawSlot = rawSlots[i];
      if (rawSlot is! Map<String, dynamic>) {
        errors.add(
          PlanValidationError(path: slotPath, message: 'deve ser um objeto'),
        );
        continue;
      }

      final slotId = rawSlot['id'];
      String? validSlotId;
      if (slotId is! String || slotId.trim().isEmpty) {
        errors.add(
          PlanValidationError(
            path: '$slotPath.id',
            message: 'não pode ser vazio',
          ),
        );
      } else if (!seenSlotIds.add(slotId)) {
        errors.add(
          PlanValidationError(
            path: '$slotPath.id',
            message: 'id "$slotId" duplicado',
          ),
        );
      } else {
        validSlotId = slotId;
      }

      final slotLabel = rawSlot['label'];
      String? validSlotLabel;
      if (slotLabel is! String || slotLabel.trim().isEmpty) {
        errors.add(
          PlanValidationError(
            path: '$slotPath.label',
            message: 'não pode ser vazio',
          ),
        );
      } else {
        validSlotLabel = slotLabel.trim();
      }

      final slotTime = rawSlot['time'];
      String? validSlotTime;
      int? validTimeMinutes;
      if (slotTime is! String || !_timeRegex.hasMatch(slotTime)) {
        errors.add(
          PlanValidationError(
            path: '$slotPath.time',
            message: 'horário deve estar no formato HH:mm',
          ),
        );
      } else {
        final match = _timeRegex.firstMatch(slotTime)!;
        final hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final totalMinutes = hour * 60 + minute;
        if (previousTimeMinutes != null &&
            totalMinutes <= previousTimeMinutes) {
          errors.add(
            PlanValidationError(
              path: '$slotPath.time',
              message:
                  'horários das refeições devem ser estritamente crescentes',
            ),
          );
        } else {
          validSlotTime = slotTime;
          validTimeMinutes = totalMinutes;
          previousTimeMinutes = totalMinutes;
        }
      }

      final slotEmoji = rawSlot['emoji'];
      String? validSlotEmoji;
      if (slotEmoji is! String || slotEmoji.trim().isEmpty) {
        errors.add(
          PlanValidationError(
            path: '$slotPath.emoji',
            message: 'não pode ser vazio',
          ),
        );
      } else {
        validSlotEmoji = slotEmoji.trim();
      }

      final slotNotes = <String>[];
      final rawNotes = rawSlot['notes'];
      if (rawNotes != null) {
        if (rawNotes is! List) {
          errors.add(
            PlanValidationError(
              path: '$slotPath.notes',
              message: 'deve ser uma lista de textos',
            ),
          );
        } else {
          for (var ni = 0; ni < rawNotes.length; ni++) {
            final note = rawNotes[ni];
            if (note is! String) {
              errors.add(
                PlanValidationError(
                  path: '$slotPath.notes[$ni]',
                  message: 'deve ser texto',
                ),
              );
            } else if (note.trim().isNotEmpty) {
              slotNotes.add(note.trim());
            }
          }
        }
      }

      final variants = _parseVariants(
        rawSlot['variants'],
        '$slotPath.variants',
        declaredFoodIds,
        errors,
      );

      if (validSlotId != null &&
          validSlotLabel != null &&
          validSlotTime != null &&
          validTimeMinutes != null &&
          validSlotEmoji != null &&
          variants.isNotEmpty) {
        slots.add(
          PlanSlot(
            id: validSlotId,
            label: validSlotLabel,
            time: validSlotTime,
            timeMinutes: validTimeMinutes,
            emoji: validSlotEmoji,
            variants: List.unmodifiable(variants),
            notes: List.unmodifiable(slotNotes),
          ),
        );
      }
    }
  }

  // Guidelines (optional)
  final guidelines = <PlanGuideline>[];
  final rawGuidelines = decoded['guidelines'];
  if (rawGuidelines != null) {
    if (rawGuidelines is! List) {
      errors.add(
        const PlanValidationError(
          path: 'guidelines',
          message: 'deve ser uma lista',
        ),
      );
    } else {
      for (var i = 0; i < rawGuidelines.length; i++) {
        final gPath = 'guidelines[$i]';
        final rawG = rawGuidelines[i];
        if (rawG is! Map<String, dynamic>) {
          errors.add(
            PlanValidationError(path: gPath, message: 'deve ser um objeto'),
          );
          continue;
        }
        final title = rawG['title'];
        String? validTitle;
        if (title is! String || title.trim().isEmpty) {
          errors.add(
            PlanValidationError(
              path: '$gPath.title',
              message: 'não pode ser vazio',
            ),
          );
        } else {
          validTitle = title.trim();
        }

        final items = <String>[];
        final rawItems = rawG['items'];
        if (rawItems is! List) {
          errors.add(
            PlanValidationError(
              path: '$gPath.items',
              message: 'deve ser uma lista de textos',
            ),
          );
        } else {
          for (var ii = 0; ii < rawItems.length; ii++) {
            final item = rawItems[ii];
            if (item is! String || item.trim().isEmpty) {
              errors.add(
                PlanValidationError(
                  path: '$gPath.items[$ii]',
                  message: 'deve ser um texto não vazio',
                ),
              );
            } else {
              items.add(item.trim());
            }
          }
        }

        if (validTitle != null) {
          guidelines.add(
            PlanGuideline(title: validTitle, items: List.unmodifiable(items)),
          );
        }
      }
    }
  }

  if (errors.isNotEmpty) {
    return PlanParseResult(doc: null, errors: List.unmodifiable(errors));
  }

  return PlanParseResult(
    doc: PlanDoc(
      format: expectedPlanFormat,
      schemaVersion: validSchemaVersion!,
      planId: validPlanId!,
      revision: validRevision!,
      name: validName!,
      foods: Map.unmodifiable(foodsMap),
      slots: List.unmodifiable(slots),
      guidelines: List.unmodifiable(guidelines),
    ),
    errors: const [],
  );
}

PlanFood? _parseFood(
  String foodId,
  Object? raw,
  String path,
  List<PlanValidationError> errors,
) {
  if (raw is! Map<String, dynamic>) {
    errors.add(PlanValidationError(path: path, message: 'deve ser um objeto'));
    return null;
  }

  final name = raw['name'];
  String? validName;
  if (name is! String || name.trim().isEmpty) {
    errors.add(
      PlanValidationError(path: '$path.name', message: 'não pode ser vazio'),
    );
  } else {
    validName = name.trim();
  }

  final foodGroup = raw['food_group'];
  String? validFoodGroup;
  if (foodGroup is! String || !allowedFoodGroups.contains(foodGroup)) {
    errors.add(
      PlanValidationError(
        path: '$path.food_group',
        message: 'valor "$foodGroup" não permitido',
      ),
    );
  } else {
    validFoodGroup = foodGroup;
  }

  final prep = raw['prep'];
  String? validPrep;
  if (prep is! String || !allowedPrepMethods.contains(prep)) {
    errors.add(
      PlanValidationError(
        path: '$path.prep',
        message: 'valor "$prep" não permitido',
      ),
    );
  } else {
    validPrep = prep;
  }

  final rawPer100g = raw['per_100g'];
  PlanMacrosPer100g? per100g;
  if (rawPer100g is! Map<String, dynamic>) {
    errors.add(
      PlanValidationError(
        path: '$path.per_100g',
        message: 'deve ser um objeto com kcal, protein_g, carb_g e fat_g',
      ),
    );
  } else {
    final kcal = _readNonNegativeFinite(
      rawPer100g['kcal'],
      '$path.per_100g.kcal',
      errors,
    );
    final proteinG = _readNonNegativeFinite(
      rawPer100g['protein_g'],
      '$path.per_100g.protein_g',
      errors,
    );
    final carbG = _readNonNegativeFinite(
      rawPer100g['carb_g'],
      '$path.per_100g.carb_g',
      errors,
    );
    final fatG = _readNonNegativeFinite(
      rawPer100g['fat_g'],
      '$path.per_100g.fat_g',
      errors,
    );
    if (kcal != null && proteinG != null && carbG != null && fatG != null) {
      per100g = PlanMacrosPer100g(
        kcal: kcal,
        proteinG: proteinG,
        carbG: carbG,
        fatG: fatG,
      );
    }
  }

  final source = raw['source'];
  String? validSource;
  if (source is! String || source.trim().isEmpty) {
    errors.add(
      PlanValidationError(path: '$path.source', message: 'não pode ser vazio'),
    );
  } else {
    validSource = source.trim();
  }

  final rawNote = raw['note'];
  String? validNote;
  if (rawNote != null) {
    if (rawNote is! String) {
      errors.add(
        PlanValidationError(path: '$path.note', message: 'deve ser texto'),
      );
    } else if (rawNote.trim().isNotEmpty) {
      validNote = rawNote.trim();
    }
  }

  final rawPurchase = raw['purchase'];
  PlanPurchase? purchase;
  if (rawPurchase is! Map<String, dynamic>) {
    errors.add(
      PlanValidationError(
        path: '$path.purchase',
        message: 'deve ser um objeto',
      ),
    );
  } else {
    final aisle = rawPurchase['aisle'];
    String? validAisle;
    if (aisle is! String || !allowedPurchaseAisles.contains(aisle)) {
      errors.add(
        PlanValidationError(
          path: '$path.purchase.aisle',
          message: 'corredor "$aisle" não permitido',
        ),
      );
    } else {
      validAisle = aisle;
    }

    final rawUnit = rawPurchase['unit'];
    String? validUnit;
    var unitValid = true;
    if (rawUnit != null) {
      if (rawUnit is! String || rawUnit.trim().isEmpty) {
        errors.add(
          PlanValidationError(
            path: '$path.purchase.unit',
            message: 'deve ser texto não vazio ou null',
          ),
        );
        unitValid = false;
      } else {
        validUnit = rawUnit.trim();
      }
    }

    final rawGramsPerUnit = rawPurchase['grams_per_unit'];
    double? validGramsPerUnit;
    var gramsPerUnitValid = true;
    if (validUnit != null) {
      validGramsPerUnit = _readPositiveFinite(
        rawGramsPerUnit,
        '$path.purchase.grams_per_unit',
        errors,
      );
      gramsPerUnitValid = validGramsPerUnit != null;
    } else if (rawGramsPerUnit != null) {
      validGramsPerUnit = _readPositiveFinite(
        rawGramsPerUnit,
        '$path.purchase.grams_per_unit',
        errors,
      );
      gramsPerUnitValid = validGramsPerUnit != null;
    }

    final rawFactor = _readPositiveFinite(
      rawPurchase['raw_factor'],
      '$path.purchase.raw_factor',
      errors,
    );

    final rawAdLibitum = rawPurchase['ad_libitum'];
    var adLibitum = false;
    if (rawAdLibitum != null) {
      if (rawAdLibitum is! bool) {
        errors.add(
          PlanValidationError(
            path: '$path.purchase.ad_libitum',
            message: 'deve ser booleano (true ou false)',
          ),
        );
      } else {
        adLibitum = rawAdLibitum;
      }
    }

    if (validAisle != null &&
        unitValid &&
        gramsPerUnitValid &&
        rawFactor != null) {
      purchase = PlanPurchase(
        aisle: validAisle,
        unit: validUnit,
        gramsPerUnit: validGramsPerUnit,
        rawFactor: rawFactor,
        adLibitum: adLibitum,
      );
    }
  }

  if (validName != null &&
      validFoodGroup != null &&
      validPrep != null &&
      per100g != null &&
      validSource != null &&
      purchase != null) {
    return PlanFood(
      id: foodId,
      name: validName,
      foodGroup: validFoodGroup,
      prep: validPrep,
      per100g: per100g,
      source: validSource,
      note: validNote,
      purchase: purchase,
    );
  }
  return null;
}

List<PlanVariant> _parseVariants(
  Object? rawVariants,
  String path,
  Set<String> declaredFoodIds,
  List<PlanValidationError> errors,
) {
  if (rawVariants is! List || rawVariants.isEmpty) {
    errors.add(
      PlanValidationError(
        path: path,
        message: 'deve conter ao menos uma variação',
      ),
    );
    return const [];
  }

  final variants = <PlanVariant>[];
  final seenVariantIds = <String>{};
  for (var i = 0; i < rawVariants.length; i++) {
    final vPath = '$path[$i]';
    final rawVariant = rawVariants[i];
    if (rawVariant is! Map<String, dynamic>) {
      errors.add(
        PlanValidationError(path: vPath, message: 'deve ser um objeto'),
      );
      continue;
    }

    final id = rawVariant['id'];
    String? validId;
    if (id is! String || id.trim().isEmpty) {
      errors.add(
        PlanValidationError(path: '$vPath.id', message: 'não pode ser vazio'),
      );
    } else if (!seenVariantIds.add(id)) {
      errors.add(
        PlanValidationError(path: '$vPath.id', message: 'id "$id" duplicado'),
      );
    } else {
      validId = id;
    }

    final label = rawVariant['label'];
    String? validLabel;
    if (label is! String || label.trim().isEmpty) {
      errors.add(
        PlanValidationError(
          path: '$vPath.label',
          message: 'não pode ser vazio',
        ),
      );
    } else {
      validLabel = label.trim();
    }

    final groups = _parseGroups(
      rawVariant['groups'],
      '$vPath.groups',
      declaredFoodIds,
      errors,
    );

    if (validId != null && validLabel != null && groups.isNotEmpty) {
      variants.add(
        PlanVariant(
          id: validId,
          label: validLabel,
          groups: List.unmodifiable(groups),
        ),
      );
    }
  }
  return variants;
}

List<PlanGroup> _parseGroups(
  Object? rawGroups,
  String path,
  Set<String> declaredFoodIds,
  List<PlanValidationError> errors,
) {
  if (rawGroups is! List || rawGroups.isEmpty) {
    errors.add(
      PlanValidationError(path: path, message: 'deve conter ao menos um grupo'),
    );
    return const [];
  }

  final groups = <PlanGroup>[];
  final seenGroupIds = <String>{};
  for (var i = 0; i < rawGroups.length; i++) {
    final gPath = '$path[$i]';
    final rawGroup = rawGroups[i];
    if (rawGroup is! Map<String, dynamic>) {
      errors.add(
        PlanValidationError(path: gPath, message: 'deve ser um objeto'),
      );
      continue;
    }

    final id = rawGroup['id'];
    String? validId;
    if (id is! String || id.trim().isEmpty) {
      errors.add(
        PlanValidationError(path: '$gPath.id', message: 'não pode ser vazio'),
      );
    } else if (!seenGroupIds.add(id)) {
      errors.add(
        PlanValidationError(path: '$gPath.id', message: 'id "$id" duplicado'),
      );
    } else {
      validId = id;
    }

    final label = rawGroup['label'];
    String? validLabel;
    if (label is! String || label.trim().isEmpty) {
      errors.add(
        PlanValidationError(
          path: '$gPath.label',
          message: 'não pode ser vazio',
        ),
      );
    } else {
      validLabel = label.trim();
    }

    final rawMin = rawGroup['min'];
    final rawMax = rawGroup['max'];
    int? validMin;
    int? validMax;
    if (rawMin is! int) {
      errors.add(
        PlanValidationError(
          path: '$gPath.min',
          message: 'deve ser um número inteiro',
        ),
      );
    } else {
      validMin = rawMin;
    }
    if (rawMax is! int) {
      errors.add(
        PlanValidationError(
          path: '$gPath.max',
          message: 'deve ser um número inteiro',
        ),
      );
    } else {
      validMax = rawMax;
    }

    var boundsValid = false;
    if (validMin != null && validMax != null) {
      if (validMin < 0 || validMax > 1 || validMin > validMax) {
        errors.add(
          PlanValidationError(
            path: '$gPath.min',
            message: 'deve satisfazer 0 <= min <= max <= 1',
          ),
        );
      } else {
        boundsValid = true;
      }
    }

    final declaredOptionIds = <String>{};
    final options = _parseOptions(
      rawGroup['options'],
      '$gPath.options',
      declaredFoodIds,
      declaredOptionIds,
      errors,
    );

    final defaultIds = <String>[];
    final rawDefault = rawGroup['default'];
    if (rawDefault is! List) {
      errors.add(
        PlanValidationError(
          path: '$gPath.default',
          message: 'deve ser uma lista de ids de opções',
        ),
      );
    } else {
      final seenDefaults = <String>{};
      for (final rawDef in rawDefault) {
        if (rawDef is! String || rawDef.trim().isEmpty) {
          errors.add(
            PlanValidationError(
              path: '$gPath.default',
              message: 'id de opção padrão inválido',
            ),
          );
          continue;
        }
        if (!declaredOptionIds.contains(rawDef)) {
          errors.add(
            PlanValidationError(
              path: '$gPath.default',
              message: 'opção "$rawDef" não existe',
            ),
          );
          continue;
        }
        if (!seenDefaults.add(rawDef)) {
          errors.add(
            PlanValidationError(
              path: '$gPath.default',
              message: 'opção "$rawDef" duplicada em default',
            ),
          );
          continue;
        }
        defaultIds.add(rawDef);
      }

      if (boundsValid &&
          (rawDefault.length < validMin! || rawDefault.length > validMax!)) {
        errors.add(
          PlanValidationError(
            path: '$gPath.default',
            message:
                'quantidade de itens em default deve ficar entre $validMin e $validMax',
          ),
        );
      }
    }

    if (validId != null &&
        validLabel != null &&
        boundsValid &&
        options.isNotEmpty) {
      groups.add(
        PlanGroup(
          id: validId,
          label: validLabel,
          min: validMin!,
          max: validMax!,
          defaultOptionIds: List.unmodifiable(defaultIds),
          options: List.unmodifiable(options),
        ),
      );
    }
  }
  return groups;
}

List<PlanOption> _parseOptions(
  Object? rawOptions,
  String path,
  Set<String> declaredFoodIds,
  Set<String> declaredOptionIds,
  List<PlanValidationError> errors,
) {
  if (rawOptions is! List || rawOptions.isEmpty) {
    errors.add(
      PlanValidationError(
        path: path,
        message: 'deve conter ao menos uma opção',
      ),
    );
    return const [];
  }

  final options = <PlanOption>[];
  for (var i = 0; i < rawOptions.length; i++) {
    final oPath = '$path[$i]';
    final rawOpt = rawOptions[i];
    if (rawOpt is! Map<String, dynamic>) {
      errors.add(
        PlanValidationError(path: oPath, message: 'deve ser um objeto'),
      );
      continue;
    }

    final id = rawOpt['id'];
    String? validId;
    if (id is! String || id.trim().isEmpty) {
      errors.add(
        PlanValidationError(path: '$oPath.id', message: 'não pode ser vazio'),
      );
    } else if (!declaredOptionIds.add(id)) {
      errors.add(
        PlanValidationError(path: '$oPath.id', message: 'id "$id" duplicado'),
      );
    } else {
      validId = id;
    }

    final label = rawOpt['label'];
    String? validLabel;
    if (label is! String || label.trim().isEmpty) {
      errors.add(
        PlanValidationError(
          path: '$oPath.label',
          message: 'não pode ser vazio',
        ),
      );
    } else {
      validLabel = label.trim();
    }

    final measure = rawOpt['measure'];
    String? validMeasure;
    if (measure is! String || measure.trim().isEmpty) {
      errors.add(
        PlanValidationError(
          path: '$oPath.measure',
          message: 'não pode ser vazio',
        ),
      );
    } else {
      validMeasure = measure.trim();
    }

    final rawEstimated = rawOpt['grams_estimated'];
    var gramsEstimated = false;
    if (rawEstimated != null) {
      if (rawEstimated is! bool) {
        errors.add(
          PlanValidationError(
            path: '$oPath.grams_estimated',
            message: 'deve ser booleano (true ou false)',
          ),
        );
      } else {
        gramsEstimated = rawEstimated;
      }
    }

    final items = <PlanOptionItem>[];
    final rawItems = rawOpt['items'];
    if (rawItems is! List || rawItems.isEmpty) {
      errors.add(
        PlanValidationError(
          path: '$oPath.items',
          message: 'deve conter ao menos um item',
        ),
      );
    } else {
      for (var ii = 0; ii < rawItems.length; ii++) {
        final iPath = '$oPath.items[$ii]';
        final rawItem = rawItems[ii];
        if (rawItem is! Map<String, dynamic>) {
          errors.add(
            PlanValidationError(path: iPath, message: 'deve ser um objeto'),
          );
          continue;
        }
        final foodId = rawItem['food'];
        String? validFoodId;
        if (foodId is! String || foodId.trim().isEmpty) {
          errors.add(
            PlanValidationError(
              path: '$iPath.food',
              message: 'não pode ser vazio',
            ),
          );
        } else if (!declaredFoodIds.contains(foodId)) {
          errors.add(
            PlanValidationError(
              path: '$iPath.food',
              message: 'alimento "$foodId" não existe em foods',
            ),
          );
        } else {
          validFoodId = foodId;
        }

        final grams = _readPositiveFinite(
          rawItem['grams'],
          '$iPath.grams',
          errors,
        );

        if (validFoodId != null && grams != null) {
          items.add(PlanOptionItem(foodId: validFoodId, grams: grams));
        }
      }
    }

    if (validId != null &&
        validLabel != null &&
        validMeasure != null &&
        items.isNotEmpty) {
      options.add(
        PlanOption(
          id: validId,
          label: validLabel,
          measure: validMeasure,
          items: List.unmodifiable(items),
          gramsEstimated: gramsEstimated,
        ),
      );
    }
  }

  return options;
}

double? _readNonNegativeFinite(
  Object? raw,
  String path,
  List<PlanValidationError> errors,
) {
  if (raw is! num || !raw.isFinite || raw < 0) {
    errors.add(
      PlanValidationError(
        path: path,
        message: 'deve ser um número finito maior ou igual a 0',
      ),
    );
    return null;
  }
  return raw.toDouble();
}

double? _readPositiveFinite(
  Object? raw,
  String path,
  List<PlanValidationError> errors,
) {
  if (raw is! num || !raw.isFinite || raw <= 0) {
    errors.add(
      PlanValidationError(
        path: path,
        message: 'deve ser um número finito maior que 0',
      ),
    );
    return null;
  }
  return raw.toDouble();
}

/// Structural comparison of two JSON documents, ignoring formatting and
/// map key order.
bool planJsonStructurallyEqual(String jsonA, String jsonB) {
  try {
    return _deepJsonEquals(jsonDecode(jsonA), jsonDecode(jsonB));
  } catch (_) {
    return false;
  }
}

bool _deepJsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!_deepJsonEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepJsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
