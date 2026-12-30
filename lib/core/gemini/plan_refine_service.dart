import 'package:http/http.dart' as http;

import '../../features/plan/logic/plan_portions.dart';
import '../utils/text_normalization.dart';
import 'gemini_service.dart';

/// A recognized group of a plan meal: [names] of what was recognized and the
/// planned mass.
typedef PlanRefineComponent = ({String id, List<String> names, double grams});

class PlanRefinement {
  const PlanRefinement({this.grams = const {}, this.extras = const []});

  /// Seen mass per recognized group id; groups that could not be judged are
  /// absent. Only used to pick a portion level, never shown as measured.
  final Map<String, double> grams;
  final List<PlanExtra> extras;
}

String planRefineSystemPrompt(List<PlanRefineComponent> components) =>
    '''
Você confere uma refeição já reconhecida como parte do plano alimentar da pessoa. A entrada é a foto e/ou a descrição da refeição.

Componentes reconhecidos (id: alimento, porção planejada):
${components.isEmpty ? '- nenhum' : [for (final c in components) '- ${c.id}: ${c.names.join(', ')}, ${c.grams.round()} g'].join('\n')}

1. Em "portions", para cada id acima, estime em "grams" a massa que aparece na refeição. Use null se não der para estimar.
2. Em "extras", liste somente os alimentos ou bebidas com calorias relevantes que não são nenhum dos componentes reconhecidos, com massa, energia (mínimo, máximo e ponto) e macros.

Regras:
- Um componente reconhecido nunca é um extra, mesmo em quantidade maior que a planejada.
- Água, café sem açúcar, temperos e óleo de preparo não são extras.
- Se não houver extras, devolva "extras" como lista vazia.
- Escreva os nomes em português do Brasil.
''';

const planRefineResponseSchema = {
  'type': 'object',
  'properties': {
    'portions': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
          'grams': {'type': 'number', 'nullable': true},
        },
        'required': ['id'],
      },
    },
    'extras': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'name': {'type': 'string'},
          'grams': {'type': 'number'},
          'kcal_min': {'type': 'integer'},
          'kcal_max': {'type': 'integer'},
          'kcal_point': {'type': 'integer'},
          'protein_g': {'type': 'number'},
          'carb_g': {'type': 'number'},
          'fat_g': {'type': 'number'},
          'grupo_alimentar': {
            'type': 'string',
            'enum': [
              'proteina_animal',
              'proteina_vegetal',
              'laticinio',
              'graos_cereais',
              'tuberculo',
              'leguminosa',
              'vegetal',
              'fruta',
              'gordura_oleo',
              'doce_acucar',
              'bebida_calorica',
              'bebida_zero',
              'molho_condimento',
              'ultraprocessado',
              'outro',
            ],
          },
          'metodo_preparo': {
            'type': 'string',
            'enum': [
              'cru',
              'cozido',
              'grelhado',
              'frito',
              'assado',
              'refogado',
              'no_vapor',
              'liquido',
              'desconhecido',
            ],
          },
        },
        'required': ['name', 'kcal_min', 'kcal_max', 'kcal_point'],
      },
    },
  },
  'required': ['portions', 'extras'],
};

/// Never trusts the answer: unknown ids and out-of-range values are dropped or
/// clamped, and an extra that repeats a recognized food is ignored so it is not
/// counted twice. Throws [FormatException] when the extras are unreadable, so
/// the caller does not report "nothing extra".
PlanRefinement parsePlanRefinement(
  Map<String, dynamic> json,
  List<PlanRefineComponent> components,
) {
  final extras = json['extras'];
  if (extras is! List) throw const FormatException('extras is not a list');
  final readable = extras
      .map(PlanExtra.fromJson)
      .whereType<PlanExtra>()
      .toList();
  if (readable.isEmpty && extras.isNotEmpty) {
    throw const FormatException('no readable extra');
  }

  final ids = {for (final c in components) c.id};
  final grams = <String, double>{};
  final portions = json['portions'];
  if (portions is List) {
    for (final portion in portions) {
      if (portion is! Map) continue;
      final id = portion['id'];
      final value = portion['grams'];
      if (ids.contains(id) && value is num && isValidPortionGrams(value)) {
        grams[id as String] = value.toDouble();
      }
    }
  }

  final recognized = {
    for (final c in components)
      for (final name in c.names) normalizeText(name),
  };
  return PlanRefinement(
    grams: grams,
    extras: readable
        .where((e) => !recognized.contains(normalizeText(e.name)))
        .take(maxPlanExtras)
        .toList(),
  );
}

/// The slower second look at a plan match: how much of each recognized food is
/// there and what else was eaten.
Future<PlanRefinement> refinePlanMeal({
  required String apiKey,
  required List<PlanRefineComponent> components,
  String? photoPath,
  List<String> photoPaths = const [],
  String userNote = '',
  int retryCount = 0,
  http.Client? client,
}) async {
  final (json, _) = await withModelFallback(
    (model) => callGeminiJson(
      systemPrompt: planRefineSystemPrompt(components),
      responseSchema: planRefineResponseSchema,
      model: model,
      apiKey: apiKey,
      photoPath: photoPath,
      photoPaths: photoPaths,
      userNote: userNote,
      retryCount: retryCount,
      client: client,
    ),
  );
  return parsePlanRefinement(json, components);
}
