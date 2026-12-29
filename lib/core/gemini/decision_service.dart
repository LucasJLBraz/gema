import 'dart:convert';

import 'package:http/http.dart' as http;

import 'gemini_service.dart';

const decisionModel = 'gemini-decision-2';

final _decisionsUri = Uri.parse(
  'https://generativelanguage.googleapis.com/v1beta/decisions',
);

/// Scores closed-ended [questions] about one photo and/or note with the Gemini
/// Decisions API and returns the raw `answers` map, under the same keys.
///
/// Uses the same AI Studio key as [estimateMeal]. Any failure throws: callers
/// treat this as an optional shortcut and fall back to the generative estimate.
Future<Map<String, dynamic>> callDecisions({
  required String apiKey,
  required Map<String, dynamic> questions,
  String? photoPath,
  String userNote = '',
  http.Client? client,
  Duration timeout = const Duration(seconds: 8),
}) async {
  final body = jsonEncode({
    'model': decisionModel,
    'input': [
      if (userNote.isNotEmpty)
        {'type': 'text', 'text': 'Descrição da refeição: $userNote\n'},
      if (photoPath != null)
        {
          'type': 'image',
          'mime_type': 'image/jpeg',
          'data': base64Encode(await compressMealPhoto(photoPath)),
        },
    ],
    'questions': questions,
  });

  final post = client?.post ?? http.post;
  final response = await post(
    _decisionsUri,
    headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
    body: body,
  ).timeout(timeout);

  if (response.statusCode != 200) {
    throw GeminiApiException(
      'Decisions HTTP ${response.statusCode}',
      statusCode: response.statusCode,
    );
  }
  final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
  return Map<String, dynamic>.from(decoded['answers'] as Map);
}
