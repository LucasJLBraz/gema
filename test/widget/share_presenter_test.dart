import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:gema/core/share/share_intake.dart';
import 'package:gema/core/share/share_presenter.dart';
import 'package:gema/features/meals/models/meal.dart';
import 'package:gema/features/meals/providers/meal_provider.dart';
import 'package:gema/features/meals/screens/capture_screen.dart';

typedef _Saved = ({String? photoPath, String note});

// One instance per provider build (it is auto-disposed), one shared list.
class _FakeQueue extends MealQueueNotifier {
  _FakeQueue(this.created);
  final List<_Saved> created;

  @override
  Future<List<Meal>> build() async => [];

  @override
  Future<int> createMeal({
    required MealSource source,
    String? photoPath,
    List<String> photoPaths = const [],
    String userNote = '',
    int kcalPoint = 0,
    int proteinPoint = 0,
    int carbPoint = 0,
    int fatPoint = 0,
    DateTime? capturedAt,
    String? planRef,
    String? planSlotId,
    bool? planFollowed,
  }) async {
    created.add((photoPath: photoPath, note: userNote));
    return created.length;
  }
}

/// Lets real file IO and the widgets it triggers make progress.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  const channel = MethodChannel('gema/share');
  const stt = MethodChannel('plugin.csdcorp.com/speech_to_text');
  const paths = MethodChannel('plugins.flutter.io/path_provider');

  late Directory dir;
  late List<Map<String, String>> native;
  late ShareIntake intake;
  late List<_Saved> created;
  late GoRouter router;
  var onboarded = true;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('gema_share_');
    Directory('${dir.path}/docs').createSync();
    native = [];
    onboarded = true;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async {
      final items = [...native];
      native.clear();
      return items;
    });
    messenger.setMockMethodCallHandler(stt, (_) async => false);
    messenger.setMockMethodCallHandler(paths, (_) async => '${dir.path}/docs');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> pumpApp(WidgetTester tester, {String start = '/home'}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    intake = ShareIntake();
    created = [];
    router = GoRouter(
      initialLocation: start,
      routes: [
        for (final path in ['/home', '/onboarding', '/confirm'])
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(body: Text(path)),
          ),
        GoRoute(
          path: '/capture',
          builder: (_, state) =>
              CaptureScreen(sharedPath: state.extra as String?),
        ),
      ],
    );
    addTearDown(router.dispose);
    addTearDown(
      presentSharedContent(
        router: router,
        intake: intake,
        isOnboarded: () async => onboarded,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mealQueueNotifierProvider.overrideWith(() => _FakeQueue(created)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> share(WidgetTester tester, Map<String, String> item) async {
    native.add(item);
    await intake.pull();
    await _settle(tester);
  }

  testWidgets('text waits for onboarding, then opens filled in', (
    tester,
  ) async {
    onboarded = false;
    await pumpApp(tester, start: '/onboarding');
    await share(tester, {'type': 'text', 'text': '2 ovos e café'});
    expect(find.text('Descrever refeição'), findsNothing);
    expect(intake.hasPending, isTrue);

    onboarded = true;
    router.go('/home');
    await _settle(tester);
    expect(find.text('Descrever refeição'), findsOneWidget);
    expect(find.text('2 ovos e café'), findsOneWidget);
    expect(intake.hasPending, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a read failure says so', (tester) async {
    await pumpApp(tester);
    await share(tester, {'type': 'imageError'});
    expect(find.text('Não foi possível abrir a imagem.'), findsOneWidget);
  });

  testWidgets('a missing shared file says so and saves nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    await share(tester, {'type': 'image', 'path': '${dir.path}/none.jpg'});
    expect(find.text('Não foi possível abrir a imagem.'), findsOneWidget);
    expect(find.text('/home'), findsOneWidget);
    expect(created, isEmpty);
  });

  testWidgets('two shared images are both saved, once each', (tester) async {
    final files = [
      for (final name in ['a', 'b'])
        File('${dir.path}/$name.jpg')..writeAsBytesSync([1, 2, 3]),
    ];
    await pumpApp(tester);
    await share(tester, {'type': 'image', 'path': files[0].path});
    expect(find.text('Adicionar contexto'), findsOneWidget);
    expect(find.byTooltip('Galeria'), findsNothing);

    // The second one arrives while the first sheet is still open.
    await share(tester, {'type': 'image', 'path': files[1].path});
    await tester.enterText(find.byType(TextField), 'segunda');
    await tester.tap(find.text('Adicionar'));
    await _settle(tester);
    expect(created.single.note, 'segunda');

    router.pop();
    await _settle(tester);
    expect(find.text('Adicionar contexto'), findsOneWidget);
    await tester.tap(find.text('Pular'));
    await _settle(tester);

    expect(created, hasLength(2));
    for (final meal in created) {
      expect(meal.photoPath, startsWith('${dir.path}/docs/meal_'));
    }
    expect(files.map((f) => f.existsSync()), everyElement(isFalse));
  });
}
