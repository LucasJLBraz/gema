import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/algorithms/body_fat_algorithms.dart';
import '../../core/algorithms/weight_algorithms.dart';
import '../../core/theme/app_theme.dart';
import '../gamification/providers/xp_provider.dart';
import '../goals/providers/goal_provider.dart';
import '../weight/providers/weight_provider.dart';
import '../weight/widgets/log_weight_dialog.dart';

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final smoothedAsync = ref.watch(smoothedWeightsProvider);
    final goalAsync = ref.watch(activeGoalProvider);
    final totalXpAsync = ref.watch(totalXpProvider);
    final xpLevelAsync = ref.watch(xpLevelProvider);

    final smoothed = smoothedAsync.valueOrNull ?? [];
    final goal = goalAsync.valueOrNull;
    final totalXp = totalXpAsync.valueOrNull ?? 0;
    final level = xpLevelAsync.valueOrNull ?? 0;

    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;

    // OLS projection
    OlsResult? ols;
    ProjectionResult? projection;
    if (smoothed.length >= 3) {
      ols = computeOls(
        smoothed.length > 28
            ? smoothed.sublist(smoothed.length - 28)
            : smoothed,
      );
      if (ols != null && goal?.targetWeight != null) {
        final current = smoothed.last.$2;
        projection = projectGoalDate(
          ols: ols,
          currentSmoothed: current,
          targetWeight: goal!.targetWeight!,
          today: DateTime.now(),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Evolução')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showDialog<bool>(
          context: context,
          builder: (_) => const LogWeightDialog(),
        ),
        icon: const Icon(Icons.monitor_weight_outlined),
        label: const Text('Registrar peso'),
      ),
      body: ListView(
        // Bottom room so the floating button never covers the last card.
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
        children: [
          // Weight chart
          _SectionLabel(text: 'PESO', textSub: textSub),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (smoothed.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'Nenhuma pesagem registrada ainda.',
                          style: GemaTextStyles.body.copyWith(color: textSub),
                        ),
                      ),
                    )
                  else if (smoothed.length < 3) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            smoothed.last.$2.toStringAsFixed(1),
                            style: GemaTextStyles.display.copyWith(
                              color: primary,
                              fontSize: 32,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'kg',
                            style: GemaTextStyles.body.copyWith(color: textSub),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      smoothed.length == 1
                          ? 'Registre seu peso nos próximos dias para ver a tendência.'
                          : 'Registre mais ${3 - smoothed.length} pesagem(ns) em dias diferentes para ver a tendência.',
                      style: GemaTextStyles.body.copyWith(color: textSub),
                    ),
                  ] else ...[
                    _WeightChart(
                      raw: [
                        for (final e
                            in ref.watch(weightHistoryProvider).valueOrNull ??
                                const [])
                          (e.measuredOn, e.weightKg),
                      ],
                      points: smoothed,
                      isDark: isDark,
                      projection: projection,
                    ),
                    const SizedBox(height: 12),
                    _WeightLegend(isDark: isDark),
                    if (projection != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: primaryCont,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Meta provável: ${_fmtDate(projection.optimisticDate)} – ${_fmtDate(projection.pessimisticDate)}',
                              style: GemaTextStyles.label.copyWith(
                                color: onPrimCont,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${formatDecimalPtBr(ols!.slope * 7)} kg por semana  ·  95% de confiança  ·  ${ols.n} pesagens',
                              style: GemaTextStyles.micro.copyWith(
                                color: onPrimCont.withValues(alpha: 0.75),
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (smoothed.length >= 3) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? GemaColors.darkSurfaceVar
                              : GemaColors.lightSurfaceVar,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Tendência ainda inconclusiva — registre mais pesagens.',
                          style: GemaTextStyles.body.copyWith(color: textSub),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          const BodyFatSection(),

          // XP / level
          _SectionLabel(text: 'PROGRESSÃO', textSub: textSub),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: primaryCont,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Nv $level',
                          style: GemaTextStyles.headline.copyWith(
                            color: onPrimCont,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${totalXp.toString()} XP',
                          style: GemaTextStyles.micro.copyWith(
                            color: onPrimCont.withValues(alpha: 0.7),
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nível ${level + 1} em ${_xpForNextLevel(level) - totalXp} XP',
                          style: GemaTextStyles.label.copyWith(color: text),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: _levelProgress(totalXp, level),
                            backgroundColor: isDark
                                ? GemaColors.darkSurfaceVar
                                : GemaColors.lightSurfaceVar,
                            valueColor: AlwaysStoppedAnimation(primary),
                            minHeight: 6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) {
    const months = [
      'jan',
      'fev',
      'mar',
      'abr',
      'mai',
      'jun',
      'jul',
      'ago',
      'set',
      'out',
      'nov',
      'dez',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  int _xpForNextLevel(int level) => ((level + 1) * (level + 1) * 100);
  int _xpForLevel(int level) => (level * level * 100);

  double _levelProgress(int totalXp, int level) {
    final base = _xpForLevel(level);
    final next = _xpForNextLevel(level);
    if (next <= base) return 1.0;
    return ((totalXp - base) / (next - base)).clamp(0.0, 1.0);
  }
}

/// "Gordura corporal" card. Renders nothing while no weigh-in has body fat.
class BodyFatSection extends ConsumerWidget {
  const BodyFatSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(weightHistoryProvider).valueOrNull ?? [];
    final bias = pairedBias([
      for (final e in entries) (e.bodyFatWatchPct, e.bodyFatScalePct),
    ]);
    // Recombined with today's bias, so early one-device days are corrected too.
    final raw = <(DateTime, double)>[];
    for (final e in entries) {
      final value =
          combineBodyFat(e.bodyFatWatchPct, e.bodyFatScalePct, bias)?.value ??
          e.bodyFatPct;
      if (value != null) raw.add((e.measuredOn, value));
    }
    if (raw.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final body = GemaTextStyles.body.copyWith(color: textSub);

    final series = smoothBodyFat(raw);
    final change = recentChange(series);
    final weight = ref.watch(smoothedWeightsProvider).valueOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(text: 'GORDURA CORPORAL', textSub: textSub),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatDecimalPtBr(raw.last.$2)}%',
                    style: GemaTextStyles.display.copyWith(color: primary),
                  ),
                  Text('Última medição', style: body),
                  if (series.length >= 3) ...[
                    const SizedBox(height: 12),
                    _WeightChart(raw: raw, points: series, isDark: isDark),
                  ],
                  if (change != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Tendência: ${change.change > 0 ? '+' : ''}'
                      '${formatDecimalPtBr(change.change)} p.p. '
                      'em ${change.days} dias',
                      style: body,
                    ),
                  ],
                  if (weight != null && weight.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(_masses(weight.last.$2, series.last.$2), style: body),
                  ],
                  if (bias != null) ...[
                    const SizedBox(height: 8),
                    Text(_biasLine(bias), style: body),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  String _masses(double weightKg, double fatPct) {
    final fat = weightKg * fatPct / 100;
    return 'Massa gorda ${formatDecimalPtBr(fat)} kg · '
        'massa magra ${formatDecimalPtBr(weightKg - fat)} kg';
  }

  String _biasLine(BodyFatBias bias) {
    final spread = '(± ${formatDecimalPtBr(bias.sdDiff)}, ${bias.n} medições)';
    final diff = formatDecimalPtBr(bias.meanDiff.abs());
    if (diff == '0,0') return 'Relógio e balança coincidem em média $spread';
    final side = bias.meanDiff > 0 ? 'a mais' : 'a menos';
    return 'Relógio marca $diff p.p. $side que a balança $spread';
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text, required this.textSub});
  final String text;
  final Color textSub;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: GemaTextStyles.caption.copyWith(color: textSub));
  }
}

class _WeightLegend extends StatelessWidget {
  const _WeightLegend({required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final textDis = isDark ? GemaColors.darkTextDis : GemaColors.lightTextDis;

    return Row(
      children: [
        _dot(textDis),
        const SizedBox(width: 4),
        Text(
          'Medido',
          style: GemaTextStyles.micro.copyWith(
            color: textSub,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(width: 16),
        Container(width: 16, height: 2, color: primary),
        const SizedBox(width: 4),
        Text(
          'Tendência',
          style: GemaTextStyles.micro.copyWith(
            color: textSub,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  Widget _dot(Color c) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );
}

class _WeightChart extends StatelessWidget {
  const _WeightChart({
    required this.raw,
    required this.points,
    required this.isDark,
    this.projection,
  });

  /// Measured values, drawn as dots around the smoothed [points].
  final List<(DateTime, double)> raw;
  final List<(DateTime, double)> points;
  final bool isDark;
  final ProjectionResult? projection;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 100,
      child: CustomPaint(
        size: const Size(double.infinity, 100),
        painter: _WeightChartPainter(
          raw: raw,
          points: points,
          isDark: isDark,
          projection: projection,
        ),
      ),
    );
  }
}

class _WeightChartPainter extends CustomPainter {
  const _WeightChartPainter({
    required this.raw,
    required this.points,
    required this.isDark,
    this.projection,
  });

  final List<(DateTime, double)> raw;
  final List<(DateTime, double)> points;
  final bool isDark;
  final ProjectionResult? projection;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final weights = [...raw, ...points].map((p) => p.$2);
    final minW = weights.reduce(min) - 0.5;
    final maxW = weights.reduce(max) + 0.5;
    final range = maxW - minW;
    if (range == 0) return;

    final t0 = points.first.$1;
    final tLast = points.last.$1;
    final totalDays = tLast.difference(t0).inDays.toDouble();
    if (totalDays == 0) return;

    double tx(DateTime t) => (t.difference(t0).inDays / totalDays) * size.width;
    double ty(double w) =>
        size.height -
        ((w - minW) / range) * size.height * 0.85 -
        size.height * 0.075;

    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final dotColor = isDark ? GemaColors.darkTextDis : GemaColors.lightTextDis;

    // Raw dots
    final dotPaint = Paint()..color = dotColor;
    for (final p in raw) {
      canvas.drawCircle(Offset(tx(p.$1), ty(p.$2)), 2.5, dotPaint);
    }

    // Smoothed line
    final linePaint = Paint()
      ..color = primary
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = tx(points[i].$1);
      final y = ty(points[i].$2);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(path, linePaint);
  }

  @override
  bool shouldRepaint(_WeightChartPainter old) =>
      old.points != points || old.raw != raw || old.isDark != isDark;
}
