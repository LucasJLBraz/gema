// Measures the plan check (Gemini Decision 2) on labeled meals and sweeps the
// confidence threshold used by `interpretPlanAnswers`.
//
//   GEMINI_API_KEY=... dart run tool/benchmark_plan_match.dart plan.json cases.jsonl
//
// Each line of cases.jsonl:
//   {"note": "...", "photo": "path.jpg", "eaten_at": "2026-12-28T13:10:00",
//    "slot": "almoco", "options": ["frango", "feijao"]}
// `note` or `photo` is required. Omit `slot` for a meal outside the plan.
// `options` lists the option ids that should end up selected.
import 'dart:convert';
import 'dart:io';

import 'package:gema/core/gemini/decision_service.dart';
import 'package:gema/features/plan/logic/plan_parser.dart';
import 'package:gema/features/plan/logic/plan_recognition.dart';
import 'package:gema/features/plan/models/meal_plan.dart';

Future<void> main(List<String> args) async {
  final apiKey = Platform.environment['GEMINI_API_KEY'] ?? '';
  if (apiKey.isEmpty || args.length != 2) {
    stderr.writeln('Set GEMINI_API_KEY and pass <plan.json> <cases.jsonl>.');
    exit(1);
  }
  final plan = parsePlanJson(File(args[0]).readAsStringSync()).doc!;
  final questions = buildPlanQuestions(plan);
  final cases = File(args[1])
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty)
      .map((l) => jsonDecode(l) as Map<String, dynamic>)
      .toList();
  stdout.writeln('${questions.length} questions, ${cases.length} cases');

  final latencies = <int>[];
  final answered = <(Map<String, dynamic>, Map<String, dynamic>)>[];
  for (final c in cases) {
    final watch = Stopwatch()..start();
    final answers = await callDecisions(
      apiKey: apiKey,
      questions: questions,
      photoPath: c['photo'] as String?,
      userNote: c['note'] as String? ?? '',
      timeout: const Duration(seconds: 30),
    );
    latencies.add(watch.elapsedMilliseconds);
    answered.add((c, answers));
    final match = _interpret(plan, c, answers, 0);
    stdout.writeln(
      '${watch.elapsedMilliseconds} ms | esperado ${c['slot'] ?? 'fora'} '
      '${c['options'] ?? ''} | ${match?.slot.id ?? 'fora'} '
      '${match?.selection.values.expand((v) => v).toList() ?? ''} '
      'conf=${match?.confidence.toStringAsFixed(3)} | '
      '${c['note'] ?? c['photo']}',
    );
    // Free tier: 50k tokens per minute.
    await Future<void>.delayed(const Duration(seconds: 5));
  }

  latencies.sort();
  stdout.writeln(
    'latency ms: median ${latencies[latencies.length ~/ 2]}, '
    'min ${latencies.first}, max ${latencies.last}',
  );
  stdout.writeln('threshold | exact | partial | wrong offer | missed | ok off');
  for (final t in [0.5, 0.6, 0.7, 0.8, 0.9, 0.95]) {
    var exact = 0, partial = 0, wrong = 0, missed = 0, off = 0;
    for (final (c, answers) in answered) {
      final match = _interpret(plan, c, answers, t);
      final slot = c['slot'];
      if (match == null) {
        slot == null ? off++ : missed++;
      } else if (match.slot.id != slot) {
        wrong++;
      } else {
        final got = match.selection.values.expand((v) => v).toSet();
        final want = Set<String>.from(c['options'] as List? ?? const []);
        got.length == want.length && got.containsAll(want)
            ? exact++
            : partial++;
      }
    }
    stdout.writeln('$t | $exact | $partial | $wrong | $missed | $off');
  }
}

PlanMatch? _interpret(
  PlanDoc plan,
  Map<String, dynamic> c,
  Map<String, dynamic> answers,
  double threshold,
) => interpretPlanAnswers(
  plan: plan,
  answers: answers,
  eatenAt: DateTime.parse(c['eaten_at'] as String),
  threshold: threshold,
);
