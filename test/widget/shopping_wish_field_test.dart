import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gema/core/theme/app_theme.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/shopping_list_logic.dart';
import 'package:gema/features/plan/widgets/shopping_wish_field.dart';

void main() {
  final plan = parsePlanJson(
    File('test/fixtures/meal_plan_sample.json').readAsStringSync(),
  ).doc!;
  final initial = suggestShoppingConfig(
    plan: plan,
    now: DateTime(2026, 12, 28),
  ).config;

  Future<ShoppingConfig Function()> pump(
    WidgetTester tester,
    Future<Map<String, dynamic>> Function(String) service,
  ) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var config = initial;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [shoppingWishServiceProvider.overrideWithValue(service)],
        child: MaterialApp(
          theme: buildTheme(dark: false),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) => ShoppingWishField(
                plan: plan,
                config: config,
                onChanged: (next) => setState(() => config = next),
              ),
            ),
          ),
        ),
      ),
    );
    return () => config;
  }

  Future<void> send(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'só frango no café');
    await tester.tap(find.byTooltip('Ajustar com Gemini'));
    await tester.pumpAndSettle();
  }

  testWidgets('applies the wish as a draft and undoes it', (tester) async {
    final config = await pump(
      tester,
      (_) async => {
        'groups': [
          {
            'key': 'cafe/padrao/proteina',
            'options': [
              {'id': 'frango', 'days': 7},
            ],
          },
        ],
        'products': <Object>[],
      },
    );
    await send(tester);
    expect(find.text('1 escolha ajustada. Confira abaixo.'), findsOneWidget);
    expect(
      config().slots['cafe']!.groupsByVariant['padrao']!['proteina']!.optionIds,
      ['frango'],
    );
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect(identical(config(), initial), isTrue);
    expect(find.text('Desfazer'), findsNothing);
  });

  testWidgets('offline and missing key keep the config', (tester) async {
    for (final (error, message) in [
      (const SocketException('x'), 'Sem conexão. Ajuste as refeições abaixo.'),
      (
        const MissingApiKeyException(),
        'Adicione sua chave do Gemini em Configurações.',
      ),
    ]) {
      final config = await pump(tester, (_) async => throw error);
      await send(tester);
      expect(find.text(message), findsOneWidget);
      expect(identical(config(), initial), isTrue);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
