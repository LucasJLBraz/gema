import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';

Map<String, dynamic> _loadFixtureMap() {
  final raw = File('test/fixtures/meal_plan_sample.json').readAsStringSync();
  return jsonDecode(raw) as Map<String, dynamic>;
}

void main() {
  group('parsePlanJson', () {
    test('parses valid synthetic fixture cleanly', () {
      final raw = File(
        'test/fixtures/meal_plan_sample.json',
      ).readAsStringSync();
      final result = parsePlanJson(raw);

      expect(result.isValid, isTrue, reason: result.errors.join('\n'));
      final doc = result.doc!;
      expect(doc.format, 'gema.meal_plan');
      expect(doc.schemaVersion, 1);
      expect(doc.planId, 'exemplo');
      expect(doc.revision, 1);
      expect(doc.ref, 'exemplo@1');
      expect(doc.name, 'Plano de exemplo');
      expect(doc.foods.keys, containsAll(['pao', 'ovo', 'frango', 'salada']));
      expect(doc.slots, hasLength(2));
      expect(doc.slots[0].id, 'cafe');
      expect(doc.slots[0].timeMinutes, 8 * 60);
      expect(doc.slots[1].variants, hasLength(2));
      expect(doc.totalOptions, 6);
      expect(doc.guidelines.single.title, 'Água');
    });

    test('rejects files larger than 1 MB', () {
      final oversized = ' ' * (maxPlanJsonBytes + 1);
      final result = parsePlanJson(oversized);

      expect(result.isValid, isFalse);
      expect(result.errors.single.message, contains('1 MB'));
    });

    test('rejects malformed JSON and non-object roots', () {
      expect(parsePlanJson('{invalid').isValid, isFalse);
      expect(parsePlanJson('[1, 2, 3]').isValid, isFalse);
    });

    test('rejects future schema_version with update-app message', () {
      final map = _loadFixtureMap()..['schema_version'] = 2;
      final result = parsePlanJson(jsonEncode(map));

      expect(result.isValid, isFalse);
      expect(
        result.errors.any(
          (e) =>
              e.path == 'schema_version' &&
              e.message.contains('atualize o app'),
        ),
        isTrue,
      );
    });

    test('validates root format, plan_id, revision, name, foods, slots', () {
      final map = _loadFixtureMap()
        ..['format'] = 'other.format'
        ..['plan_id'] = 'Invalid ID!'
        ..['revision'] = 0
        ..['name'] = '   ';

      final result = parsePlanJson(jsonEncode(map));

      expect(result.isValid, isFalse);
      final paths = result.errors.map((e) => e.path).toSet();
      expect(paths, containsAll(['format', 'plan_id', 'revision', 'name']));
    });

    test('validates food fields, tags, per_100g, and purchase rules', () {
      final map = _loadFixtureMap();
      final foods = map['foods'] as Map<String, dynamic>;
      foods['bad'] = {
        'name': '',
        'food_group': 'grupo_inventado',
        'prep': 'flambado',
        'per_100g': {'kcal': -10, 'protein_g': 'abc', 'carb_g': 0, 'fat_g': -1},
        'source': '',
        'purchase': {
          'aisle': 'bebidas',
          'unit': 'unidade',
          'grams_per_unit': null,
          'raw_factor': 0,
        },
      };

      final result = parsePlanJson(jsonEncode(map));
      expect(result.isValid, isFalse);

      final paths = result.errors.map((e) => e.path).toSet();
      expect(
        paths,
        containsAll([
          'foods.bad.name',
          'foods.bad.food_group',
          'foods.bad.prep',
          'foods.bad.per_100g.kcal',
          'foods.bad.per_100g.protein_g',
          'foods.bad.per_100g.fat_g',
          'foods.bad.source',
          'foods.bad.purchase.aisle',
          'foods.bad.purchase.grams_per_unit',
          'foods.bad.purchase.raw_factor',
        ]),
      );
    });

    test('rejects more than 10 slots and non-increasing times', () {
      final map = _loadFixtureMap();
      final templateSlot = (map['slots'] as List).first as Map<String, dynamic>;
      map['slots'] = List.generate(11, (i) {
        final copy =
            jsonDecode(jsonEncode(templateSlot)) as Map<String, dynamic>;
        copy['id'] = 'slot_$i';
        // Make slot 2 equal to slot 1 to trigger strictly-increasing violation
        final hour = i == 2 ? 9 : 8 + i;
        copy['time'] = '${hour.toString().padLeft(2, '0')}:00';
        return copy;
      });

      final result = parsePlanJson(jsonEncode(map));
      expect(result.isValid, isFalse);
      expect(
        result.errors.any((e) => e.path == 'slots' && e.message.contains('10')),
        isTrue,
      );
      expect(
        result.errors.any(
          (e) =>
              e.path == 'slots[2].time' &&
              e.message.contains('estritamente crescentes'),
        ),
        isTrue,
      );
    });

    test('accumulates multiple errors across nested groups and options', () {
      final map = _loadFixtureMap();
      final slots = map['slots'] as List<dynamic>;
      final jantar = slots[1] as Map<String, dynamic>;
      final prato =
          (jantar['variants'] as List<dynamic>)[0] as Map<String, dynamic>;
      final groups = prato['groups'] as List<dynamic>;
      final carne = groups[0] as Map<String, dynamic>;
      final salada = groups[1] as Map<String, dynamic>;

      // Invalid default option reference
      salada['default'] = ['xyz'];
      // Invalid min/max (multiple selection > 1)
      carne['min'] = 1;
      carne['max'] = 2;
      // Unknown food reference + non-positive grams
      final opt =
          (carne['options'] as List<dynamic>)[0] as Map<String, dynamic>;
      opt['items'] = [
        {'food': 'inexistente', 'grams': 0},
      ];

      final result = parsePlanJson(jsonEncode(map));
      expect(result.isValid, isFalse);
      expect(result.errors.length, greaterThanOrEqualTo(4));

      expect(
        result.errors.any(
          (e) =>
              e.path == 'slots[1].variants[0].groups[1].default' &&
              e.message.contains('opção "xyz" não existe'),
        ),
        isTrue,
      );
      expect(
        result.errors.any(
          (e) =>
              e.path == 'slots[1].variants[0].groups[0].min' &&
              e.message.contains('0 <= min <= max <= 1'),
        ),
        isTrue,
      );
      expect(
        result.errors.any(
          (e) =>
              e.path ==
              'slots[1].variants[0].groups[0].options[0].items[0].food',
        ),
        isTrue,
      );
      expect(
        result.errors.any(
          (e) =>
              e.path ==
              'slots[1].variants[0].groups[0].options[0].items[0].grams',
        ),
        isTrue,
      );
    });

    test('rejects duplicate ids within parent containers', () {
      final map = _loadFixtureMap();
      final slots = map['slots'] as List<dynamic>;
      (slots[1] as Map<String, dynamic>)['id'] = 'cafe';
      final result = parsePlanJson(jsonEncode(map));

      expect(result.isValid, isFalse);
      expect(
        result.errors.any(
          (e) => e.path == 'slots[1].id' && e.message.contains('duplicado'),
        ),
        isTrue,
      );
    });

    test('ignores unknown extra fields for forward compatibility', () {
      final map = _loadFixtureMap()..['future_root_field'] = {'nested': true};
      final pao =
          (map['foods'] as Map<String, dynamic>)['pao'] as Map<String, dynamic>;
      pao['brand'] = 'Padaria X';
      final slot0 = (map['slots'] as List<dynamic>)[0] as Map<String, dynamic>;
      slot0['future_slot_hint'] = 123;

      final result = parsePlanJson(jsonEncode(map));
      expect(result.isValid, isTrue, reason: result.errors.join('\n'));
    });

    test('planJsonStructurallyEqual ignores formatting and key order', () {
      const a = '{"a": 1, "b": {"x": true, "y": [1, 2]}}';
      const b =
          '{\n  "b": {\n    "y": [1, 2],\n    "x": true\n  },\n  "a": 1\n}';
      const c = '{"a": 2, "b": {"x": true, "y": [1, 2]}}';

      expect(planJsonStructurallyEqual(a, b), isTrue);
      expect(planJsonStructurallyEqual(a, c), isFalse);
    });
  });
}
