import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gema/core/gemini/gemini_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

void main() {
  group('systemPromptGrounded', () {
    test('embeds the reference table block and matching instruction', () {
      final prompt = systemPromptGrounded('Arroz|124|2.6|25.8|1.0\n');
      expect(prompt, contains('TABELA DE REFERÊNCIA'));
      expect(prompt, contains('Arroz|124|2.6|25.8|1.0'));
      expect(prompt, contains('matched_reference_food'));
    });
  });

  group('responseSchemaGrounded', () {
    test('adds matched_reference_food to component properties', () {
      final componentProps =
          ((responseSchemaGrounded['properties']
                      as Map<String, dynamic>)['components']
                  as Map<String, dynamic>)['items']
              as Map<String, dynamic>;
      final props = componentProps['properties'] as Map<String, dynamic>;
      expect(props.containsKey('matched_reference_food'), isTrue);
    });

    test('responseSchemaBaseline has no matched_reference_food', () {
      final componentProps =
          ((responseSchemaBaseline['properties']
                      as Map<String, dynamic>)['components']
                  as Map<String, dynamic>)['items']
              as Map<String, dynamic>;
      final props = componentProps['properties'] as Map<String, dynamic>;
      expect(props.containsKey('matched_reference_food'), isFalse);
    });
  });

  group('systemPromptNoCot', () {
    test('has no numbered chain-of-thought steps', () {
      expect(systemPromptNoCot, isNot(contains('Raciocine internamente')));
      expect(systemPromptNoCot, isNot(contains('1. Liste os componentes')));
    });

    test('keeps every non-reasoning rule from systemPromptBaseline', () {
      for (final rule in [
        'INCERTEZA',
        'TAGS',
        'FILTRO DE PERGUNTA',
        'EMOJI',
        'NOME',
        'IDIOMA',
        'SAÍDA',
      ]) {
        expect(systemPromptNoCot, contains(rule));
      }
    });
  });

  group('systemPromptWithScale', () {
    test('instructs the model to detect and use a visible scale reading', () {
      expect(systemPromptWithScale, contains('balança'));
      expect(systemPromptWithScale, contains('scale_reading_used'));
      expect(systemPromptWithScale, contains('scale_reading_g'));
    });
  });

  group('responseSchemaWithScale', () {
    test('adds scale_reading_used and scale_reading_g as top-level fields', () {
      final props =
          responseSchemaWithScale['properties'] as Map<String, dynamic>;
      expect(props.containsKey('scale_reading_used'), isTrue);
      expect(props.containsKey('scale_reading_g'), isTrue);
      expect(
        (props['scale_reading_used'] as Map<String, dynamic>)['type'],
        'boolean',
      );
      expect(
        (props['scale_reading_g'] as Map<String, dynamic>)['nullable'],
        isTrue,
      );
    });

    test('responseSchemaBaseline has no scale_reading fields', () {
      final props =
          responseSchemaBaseline['properties'] as Map<String, dynamic>;
      expect(props.containsKey('scale_reading_used'), isFalse);
      expect(props.containsKey('scale_reading_g'), isFalse);
    });
  });

  group('systemPromptCombined', () {
    test(
      'has no numbered CoT steps but keeps grounding and scale instructions',
      () {
        final prompt = systemPromptCombined('Arroz|124|2.6|25.8|1.0\n');
        expect(prompt, isNot(contains('1. Liste os componentes')));
        expect(prompt, contains('TABELA DE REFERÊNCIA'));
        expect(prompt, contains('Arroz|124|2.6|25.8|1.0'));
        expect(prompt, contains('matched_reference_food'));
        expect(prompt, contains('balança'));
        expect(prompt, contains('scale_reading_used'));
      },
    );
  });

  group('responseSchemaCombined', () {
    test('has both matched_reference_food and scale_reading fields', () {
      final props =
          responseSchemaCombined['properties'] as Map<String, dynamic>;
      expect(props.containsKey('scale_reading_used'), isTrue);
      expect(props.containsKey('scale_reading_g'), isTrue);
      final componentProps =
          ((responseSchemaCombined['properties']
                      as Map<String, dynamic>)['components']
                  as Map<String, dynamic>)['items']
              as Map<String, dynamic>;
      expect(
        (componentProps['properties'] as Map<String, dynamic>).containsKey(
          'matched_reference_food',
        ),
        isTrue,
      );
    });
  });

  group('systemPromptNoCotWithScale', () {
    test('has no numbered CoT steps and no TACO reference instruction', () {
      expect(
        systemPromptNoCotWithScale,
        isNot(contains('1. Liste os componentes')),
      );
      expect(
        systemPromptNoCotWithScale,
        isNot(contains('TABELA DE REFERÊNCIA')),
      );
      expect(
        systemPromptNoCotWithScale,
        isNot(contains('matched_reference_food')),
      );
      expect(systemPromptNoCotWithScale, contains('balança'));
      expect(systemPromptNoCotWithScale, contains('scale_reading_used'));
    });
  });

  group('systemPromptNoCotWithScaleReasoning', () {
    test('has no numbered CoT steps and no TACO reference instruction', () {
      expect(
        systemPromptNoCotWithScaleReasoning,
        isNot(contains('1. Liste os componentes')),
      );
      expect(
        systemPromptNoCotWithScaleReasoning,
        isNot(contains('TABELA DE REFERÊNCIA')),
      );
      expect(
        systemPromptNoCotWithScaleReasoning,
        isNot(contains('matched_reference_food')),
      );
      expect(systemPromptNoCotWithScaleReasoning, contains('balança'));
      expect(
        systemPromptNoCotWithScaleReasoning,
        contains('scale_reading_used'),
      );
    });

    test(
      'instructs the model to externalize reasoning before numeric fields',
      () {
        expect(
          systemPromptNoCotWithScaleReasoning,
          contains('raciocinio_volumetrico'),
        );
      },
    );

    test('tightens the scale-confirmed uncertainty band to its own tier', () {
      expect(
        systemPromptNoCotWithScaleReasoning,
        contains('ponto×0.95, max = ponto×1.05'),
      );
    });
  });

  group('responseSchemaWithScaleReasoning', () {
    test('adds raciocinio_volumetrico as a top-level string field', () {
      final props =
          responseSchemaWithScaleReasoning['properties']
              as Map<String, dynamic>;
      expect(props.containsKey('raciocinio_volumetrico'), isTrue);
      expect(
        (props['raciocinio_volumetrico'] as Map<String, dynamic>)['type'],
        'string',
      );
    });

    test('raciocinio_volumetrico is the FIRST declared property', () {
      final props =
          responseSchemaWithScaleReasoning['properties']
              as Map<String, dynamic>;
      expect(props.keys.first, 'raciocinio_volumetrico');
    });

    test('otherwise matches responseSchemaWithScale field set', () {
      final reasoningProps =
          responseSchemaWithScaleReasoning['properties']
              as Map<String, dynamic>;
      final scaleProps =
          responseSchemaWithScale['properties'] as Map<String, dynamic>;
      final reasoningKeysMinusNew = reasoningProps.keys
          .where((k) => k != 'raciocinio_volumetrico')
          .toSet();
      expect(reasoningKeysMinusNew, scaleProps.keys.toSet());
    });

    test(
      'includes per-component macro fields (protein_g, carbohydrates_g, fat_g)',
      () {
        final compProps =
            ((responseSchemaWithScaleReasoning['properties']
                        as Map<String, dynamic>)['components']
                    as Map<String, dynamic>)['items']
                as Map<String, dynamic>;
        final props = compProps['properties'] as Map<String, dynamic>;
        expect(props.containsKey('protein_g'), isTrue);
        expect(props.containsKey('carbohydrates_g'), isTrue);
        expect(props.containsKey('fat_g'), isTrue);
      },
    );
  });

  group('production cutover', () {
    test(
      'estimateMeal is wired to gemini-3.5-flash-lite with fallback models and validated prompt/schema',
      () {
        expect(productionModel, 'gemini-3.5-flash-lite');
        expect(productionFallbackModels, const [
          'gemini-3.5-flash-lite',
          'gemini-flash-lite-latest',
          'gemini-3.1-flash-lite',
        ]);
        expect(productionSystemPrompt, systemPromptNoCotWithScaleReasoning);
        expect(productionResponseSchema, responseSchemaWithScaleReasoning);
      },
    );
  });

  group('estimateMeal HTTP transport & 404 fallback', () {
    String fakeSuccessBody() {
      final inner = jsonEncode({
        'raciocinio_volumetrico': '2 ovos',
        'meal_name': 'Ovos cozidos',
        'meal_summary': 'Dois ovos cozidos',
        'meal_emoji': '🥚',
        'ai_confidence': 'high',
        'scale_reference_found': false,
        'scale_reading_used': false,
        'scale_reading_g': null,
        'estimates': {
          'calories_kcal': {'min': 130, 'max': 170, 'point': 146},
          'macros_g': {
            'protein': {'min': 11, 'max': 15, 'point': 13},
            'carbohydrates': {'min': 0, 'max': 2, 'point': 1},
            'fat': {'min': 8, 'max': 12, 'point': 10},
          },
        },
        'components': [
          {
            'name': 'Ovo cozido',
            'normalized_tag': 'ovo cozido',
            'grupo_alimentar': 'proteina_animal',
            'metodo_preparo': 'cozido',
            'estimated_mass_g': 100,
            'kcal_point': 146,
          },
        ],
        'clarifying_question': null,
        'assumptions': <String>[],
      });
      return jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': inner},
              ],
            },
          },
        ],
      });
    }

    test(
      'sends API key via x-goog-api-key header and never in query string',
      () async {
        late http.Request captured;
        final client = MockClient((request) async {
          captured = request;
          return http.Response.bytes(
            utf8.encode(fakeSuccessBody()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final result = await estimateMeal(
          apiKey: 'AQ.secret-test-key',
          userNote: '2 ovos cozidos',
          client: client,
        );

        expect(result.kcalPoint, 146);
        expect(captured.headers['x-goog-api-key'], 'AQ.secret-test-key');
        expect(captured.url.queryParameters.containsKey('key'), isFalse);
        expect(
          captured.url.toString(),
          contains('/models/gemini-3.5-flash-lite:generateContent'),
        );
      },
    );

    test('falls back through productionFallbackModels on HTTP 404', () async {
      final requestedUrls = <String>[];
      final client = MockClient((request) async {
        requestedUrls.add(request.url.toString());
        if (requestedUrls.length < 3) {
          return http.Response('{"error":{"message":"not found"}}', 404);
        }
        return http.Response.bytes(
          utf8.encode(fakeSuccessBody()),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final result = await estimateMeal(
        apiKey: 'AQ.test',
        userNote: '2 ovos cozidos',
        client: client,
      );

      expect(result.mealName, 'Ovos cozidos');
      expect(requestedUrls, hasLength(3));
      expect(requestedUrls[0], contains('/models/gemini-3.5-flash-lite:'));
      expect(requestedUrls[1], contains('/models/gemini-flash-lite-latest:'));
      expect(requestedUrls[2], contains('/models/gemini-3.1-flash-lite:'));
    });

    test(
      'throws GeminiApiException when all fallback models return 404',
      () async {
        var calls = 0;
        final client = MockClient((request) async {
          calls++;
          return http.Response('not found', 404);
        });

        await expectLater(
          estimateMeal(apiKey: 'AQ.test', userNote: 'pão', client: client),
          throwsA(
            isA<GeminiApiException>().having(
              (e) => e.statusCode,
              'statusCode',
              404,
            ),
          ),
        );
        expect(calls, productionFallbackModels.length);
      },
    );

    test(
      'does not fall back on non-404 errors (e.g. HTTP 500 or 429)',
      () async {
        var calls = 0;
        final client = MockClient((request) async {
          calls++;
          return http.Response('server error', 500);
        });

        await expectLater(
          estimateMeal(apiKey: 'AQ.test', userNote: 'pão', client: client),
          throwsA(
            isA<GeminiApiException>().having(
              (e) => e.statusCode,
              'statusCode',
              500,
            ),
          ),
        );
        expect(calls, 1);
      },
    );

    test(
      'sends all photos as separate inline_data parts when photoPaths has multiple images',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('gema_multi_');
        addTearDown(() async {
          if (await tempDir.exists()) await tempDir.delete(recursive: true);
        });
        final imgA = img.Image(width: 16, height: 16);
        final imgB = img.Image(width: 16, height: 16);
        final pathA = '${tempDir.path}/top.jpg';
        final pathB = '${tempDir.path}/side.jpg';
        await File(pathA).writeAsBytes(img.encodeJpg(imgA));
        await File(pathB).writeAsBytes(img.encodeJpg(imgB));

        late Map<String, dynamic> sentBody;
        final client = MockClient((request) async {
          sentBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response.bytes(
            utf8.encode(fakeSuccessBody()),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        await estimateMeal(
          apiKey: 'AQ.test',
          photoPaths: [pathA, pathB],
          userNote: 'foto superior e lateral',
          client: client,
        );

        final parts =
            ((sentBody['contents'] as List).first
                    as Map<String, dynamic>)['parts']
                as List;
        final imageParts = parts
            .where(
              (p) => (p as Map<String, dynamic>).containsKey('inline_data'),
            )
            .toList();
        final textParts = parts
            .where((p) => (p as Map<String, dynamic>).containsKey('text'))
            .toList();

        expect(imageParts, hasLength(2));
        expect(textParts, hasLength(1));
        expect(
          (textParts.first as Map<String, dynamic>)['text'],
          'foto superior e lateral',
        );
      },
    );
  });
}
