import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gema/core/gemini/decision_service.dart';
import 'package:gema/core/gemini/gemini_service.dart';

const _questions = {
  'q': {'type': 'noul', 'instructions': 'Há comida?'},
};

void main() {
  test('sends key in the header and returns the answers map', () async {
    late http.Request sent;
    final client = MockClient((request) async {
      sent = request;
      return http.Response(
        '{"answers":{"q":{"type":"noul","noul":0.99}},"usage":{}}',
        200,
      );
    });

    final answers = await callDecisions(
      apiKey: 'AQ.test',
      questions: _questions,
      userNote: 'pão com ovo',
      client: client,
    );

    expect(answers['q'], {'type': 'noul', 'noul': 0.99});
    expect(sent.url.path, '/v1beta/decisions');
    expect(sent.url.query, isEmpty);
    expect(sent.headers['x-goog-api-key'], 'AQ.test');
    final body = jsonDecode(sent.body) as Map;
    expect(body['model'], 'gemini-decision-2');
    expect(body['questions'], _questions);
    expect((body['input'] as List).single['text'], contains('pão com ovo'));
  });

  test('throws with the status code on failure', () {
    expect(
      callDecisions(
        apiKey: 'AQ.test',
        questions: _questions,
        userNote: 'x',
        client: MockClient((_) async => http.Response('nope', 429)),
      ),
      throwsA(
        isA<GeminiApiException>().having((e) => e.statusCode, 'status', 429),
      ),
    );
  });

  test('rate-limit backoff does not overflow on a high retry count', () async {
    await expectLater(
      callGemini(
        systemPrompt: 'p',
        responseSchema: const {},
        model: 'm',
        apiKey: 'k',
        userNote: 'pão',
        retryCount: 62,
        client: MockClient((_) async => http.Response('', 429)),
      ),
      throwsA(
        isA<GeminiRateLimitException>().having(
          (e) => e.retryAfterSeconds,
          'retryAfterSeconds',
          64,
        ),
      ),
    );
  });
}
