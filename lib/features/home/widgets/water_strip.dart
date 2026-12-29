import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';

class WaterStrip extends StatelessWidget {
  const WaterStrip({
    super.key,
    required this.currentMl,
    required this.goalMl,
    required this.isDark,
    required this.onAdd,
    this.onRemove,
  });

  final int currentMl;
  final int goalMl;
  final bool isDark;
  final void Function(int ml) onAdd;
  final void Function(int ml)? onRemove;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? GemaColors.darkSurface : GemaColors.lightSurface;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;
    final track = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final outlineVar = isDark
        ? GemaColors.darkOutlineVar
        : GemaColors.lightOutlineVar;
    final pct = goalMl > 0 ? (currentMl / goalMl).clamp(0.0, 1.0) : 0.0;
    final remaining = (goalMl - currentMl).clamp(0, goalMl);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        border: isDark ? Border.all(color: outlineVar) : null,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text:
                            '${(currentMl / 1000).toStringAsFixed(2).replaceAll('.', ',')}\u00A0L',
                        style: GemaTextStyles.title.copyWith(color: text),
                      ),
                      TextSpan(
                        text:
                            ' de\u00A0${(goalMl / 1000).toStringAsFixed(1).replaceAll('.', ',')}\u00A0L',
                        style: GemaTextStyles.body.copyWith(color: textSub),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  if (onRemove != null && currentMl > 0)
                    IconButton(
                      onPressed: () => onRemove!(250),
                      tooltip: 'Remover 250 ml',
                      icon: Icon(Icons.remove, size: 20, color: textSub),
                    ),
                  for (final ml in const [250, 500])
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilledButton(
                        onPressed: () => onAdd(ml),
                        style: FilledButton.styleFrom(
                          backgroundColor: primaryCont,
                          foregroundColor: onPrimCont,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Text('+$ml', semanticsLabel: 'Mais $ml ml'),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: track,
              valueColor: AlwaysStoppedAnimation(
                isDark ? GemaColors.chartWaterDark : GemaColors.chartWaterLight,
              ),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            pct >= 1.0
                ? 'Meta de água atingida'
                : 'Água: faltam ${(remaining / 1000).toStringAsFixed(2).replaceAll('.', ',')}\u00A0L',
            style: GemaTextStyles.micro.copyWith(
              color: textSub,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}
