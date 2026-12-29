import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gema/features/products/services/open_food_facts_service.dart';

OpenFoodFactsService _service(Future<http.Response> Function() answer) =>
    OpenFoodFactsService(client: MockClient((_) => answer()));

void main() {
  test('a known product is parsed', () async {
    final service = _service(
      () async => http.Response(
        jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Iogurte',
            'nutriments': {'energy-kcal_100g': 61},
          },
        }),
        200,
      ),
    );
    final result = await service.lookup('789');
    expect(result!.name, 'Iogurte');
    expect(result.kcal100g, 61);
  });

  test('unknown barcode gives null', () async {
    for (final code in [200, 404]) {
      final service = _service(
        () async => http.Response(jsonEncode({'status': 0}), code),
      );
      expect(await service.lookup('0'), isNull);
    }
  });

  test('no connection is not "not found"', () async {
    final service = _service(() => throw http.ClientException('offline'));
    await expectLater(
      service.lookup('789'),
      throwsA(isA<OpenFoodFactsUnavailable>()),
    );
  });

  test('a server error is not "not found"', () async {
    final service = _service(() async => http.Response('boom', 503));
    await expectLater(
      service.lookup('789'),
      throwsA(isA<OpenFoodFactsUnavailable>()),
    );
  });
}
