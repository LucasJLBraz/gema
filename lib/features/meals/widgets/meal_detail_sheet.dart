import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/providers/plan_provider.dart';
import '../../plan/widgets/plan_slot_sheet.dart';
import '../../plan/widgets/portion_input.dart';
import '../models/meal.dart';
import '../providers/meal_provider.dart';
import 'meal_photo_gallery.dart';
import 'meal_time_row.dart';
import 'plan_slot_chooser.dart';

/// Shows a bottom sheet with full meal details. Returns true if meal was deleted.
Future<bool?> showMealDetail(BuildContext context, Meal meal) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => MealDetailSheet(meal: meal),
  );
}

class MealDetailSheet extends ConsumerWidget {
  const MealDetailSheet({super.key, required this.meal});
  final Meal meal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;

    // Parse AI summary and components from stored JSON, preferring persisted
    // links when user scaled kcal or when AI raw JSON is absent.
    String? aiSummary;
    List<Map<String, dynamic>> components = [];
    if (meal.aiRawJson != null && meal.aiRawJson!.isNotEmpty) {
      try {
        final j = jsonDecode(meal.aiRawJson!) as Map<String, dynamic>;
        aiSummary = j['meal_summary'] as String?;
        components = List<Map<String, dynamic>>.from(
          (j['components'] as List? ?? []).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      } catch (_) {}
    }
    if (meal.components.isAttached) {
      if (meal.components.isEmpty) {
        meal.components.loadSync();
      }
      if (meal.components.isNotEmpty &&
          (components.isEmpty || meal.userEditedKcal)) {
        components = meal.components
            .map(
              (c) => <String, dynamic>{
                'name': c.name,
                'estimated_mass_g': c.estimatedMassG,
                'kcal_point': c.kcalPoint,
                'protein_g': c.proteinPoint,
                'carbohydrates_g': c.carbPoint,
                'fat_g': c.fatPoint,
                'grupo_alimentar': c.grupoAlimentar,
                'metodo_preparo': c.metodoPreparo,
              },
            )
            .toList();
      }
    }

    final existingPhotos = meal.allPhotoPaths
        .where((p) => p.isNotEmpty && File(p).existsSync())
        .toList();

    final edit = _editAction(context, ref);
    final otherSlot = _otherSlotAction(context, ref);

    return DraggableScrollableSheet(
      initialChildSize: components.isEmpty && existingPhotos.isEmpty
          ? 0.5
          : 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark
                  ? GemaColors.darkOutlineVar
                  : GemaColors.lightOutlineVar,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          Expanded(
            child: ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                // Photos (single or swipeable multi-photo gallery)
                if (existingPhotos.isNotEmpty)
                  MealPhotoGallery(
                    photoPaths: existingPhotos,
                    isDark: isDark,
                    fit: existingPhotos.length > 1
                        ? BoxFit.cover
                        : BoxFit.contain,
                  ),

                const SizedBox(height: 16),

                // Title row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        meal.userNote.isNotEmpty
                            ? meal.userNote
                            : (aiSummary ?? _sourceLabel(meal.source)),
                        style: GemaTextStyles.title.copyWith(color: text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusChip(meal: meal, isDark: isDark),
                  ],
                ),

                // AI description (separate from user note)
                if (aiSummary != null &&
                    aiSummary.isNotEmpty &&
                    meal.userNote.isNotEmpty &&
                    aiSummary != meal.userNote) ...[
                  const SizedBox(height: 6),
                  Text(
                    '🤖 $aiSummary',
                    style: GemaTextStyles.body.copyWith(color: textSub),
                  ),
                ],

                const SizedBox(height: 12),
                // The sheet holds a snapshot: the new time goes into it, so the
                // row and "Corrigir" use it.
                StatefulBuilder(
                  builder: (_, setRow) => MealTimeRow(
                    mealId: meal.id,
                    capturedAt: meal.capturedAt,
                    onChanged: (t) => setRow(() => meal.capturedAt = t),
                  ),
                ),
                const SizedBox(height: 16),

                // Macros row
                _MacroRow(meal: meal, isDark: isDark),

                if (meal.source == MealSource.plan) ...[
                  if (PlanDetail.decode(meal.planDetailJson).offPlan) ...[
                    const SizedBox(height: 8),
                    Text(
                      meal.planRefining == true
                          ? 'Conferindo itens fora do plano…'
                          : offPlanUnknownText,
                      style: GemaTextStyles.body.copyWith(color: text),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Valores estimados pelo plano. Óleo de preparo e temperos não estão incluídos.',
                    style: GemaTextStyles.micro.copyWith(
                      color: textSub,
                      letterSpacing: 0,
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Components / tags
                if (components.isNotEmpty) ...[
                  Text(
                    meal.source == MealSource.plan
                        ? 'ALIMENTOS'
                        : 'COMPONENTES IDENTIFICADOS',
                    style: GemaTextStyles.caption.copyWith(color: textSub),
                  ),
                  const SizedBox(height: 8),
                  ...components.map(
                    (c) => _ComponentTile(
                      c: c,
                      isDark: isDark,
                      surfaceVar: surfaceVar,
                      text: text,
                      textSub: textSub,
                      primary: primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                if (edit != null) ...[
                  ElevatedButton.icon(
                    onPressed: edit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Corrigir'),
                  ),
                  const SizedBox(height: 10),
                ],
                if (otherSlot != null) ...[
                  OutlinedButton.icon(
                    onPressed: otherSlot,
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: const Text('Era outra refeição do plano'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],

                // Delete button
                OutlinedButton.icon(
                  onPressed: () => _confirmDelete(context, ref),
                  icon: Icon(
                    Icons.delete_outline,
                    color: isDark
                        ? GemaColors.darkError
                        : GemaColors.lightError,
                  ),
                  label: Text(
                    'Excluir refeição',
                    style: TextStyle(
                      color: isDark
                          ? GemaColors.darkError
                          : GemaColors.lightError,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(
                      color: isDark
                          ? GemaColors.darkError
                          : GemaColors.lightError,
                    ),
                    minimumSize: const Size(double.infinity, 48),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// How to correct this meal: the plan sheet for plan records, the review
  /// screen for estimates. `null` when there is nothing to correct with.
  VoidCallback? _editAction(BuildContext context, WidgetRef ref) {
    final navigator = Navigator.of(context);

    if (meal.source == MealSource.plan) {
      final plan = ref.watch(activePlanDocProvider);
      final slot = plan?.slotById(meal.planSlotId ?? '');
      final variant = slot?.variantById(meal.planVariantId ?? '');
      if (plan == null || plan.ref != meal.planRef || variant == null) {
        return null;
      }
      return () {
        navigator.pop();
        showPlanSlotSheet(
          navigator.context,
          plan: plan,
          slot: slot!,
          initialSelection: PlanSelection(
            variantId: variant.id,
            groups: decodePlanSelection(meal.planSelectionJson),
          ),
          alreadyLoggedToday: true,
          editing: meal,
        );
      };
    }

    final router = GoRouter.maybeOf(context);
    if (router == null || meal.status == MealStatus.error) return null;
    return () {
      final returnTo = router.state.uri.path;
      navigator.pop();
      router.push(_reviewRoute(returnTo));
    };
  }

  /// Moves a plan record to another slot, judging its photo again. Estimates
  /// have the same action on the review screen.
  VoidCallback? _otherSlotAction(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(activePlanDocProvider);
    final router = GoRouter.maybeOf(context);
    if (meal.source != MealSource.plan ||
        !canJudgeAsPlanSlot(meal) ||
        plan == null ||
        router == null) {
      return null;
    }
    final slots = [
      for (final s in plan.slots)
        if (s.id != meal.planSlotId) s,
    ];
    if (slots.isEmpty) return null;
    return () async {
      final navigator = Navigator.of(context);
      final notifier = ref.read(mealQueueNotifierProvider.notifier);
      final returnTo = router.state.uri.path;
      final slot = await showPlanSlotChooser(context, slots);
      if (slot == null) return;
      final queued = await notifier.judgeAsPlanSlot(
        meal.id,
        planRef: plan.ref,
        slotId: slot.id,
      );
      if (!queued || !context.mounted) return;
      navigator.pop();
      router.push(_reviewRoute(returnTo));
    };
  }

  String _reviewRoute(String returnTo) => Uri(
    path: '/confirm',
    queryParameters: {
      'mealId': '${meal.id}',
      'keep': '1',
      'returnTo': returnTo,
    },
  ).toString();

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Excluir refeição?'),
        content: const Text('Esta ação não pode ser desfeita.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(mealQueueNotifierProvider.notifier).deleteMeal(meal.id);
      if (context.mounted) Navigator.of(context).pop(true);
    }
  }

  String _sourceLabel(MealSource s) => switch (s) {
    MealSource.aiPhoto => 'Refeição',
    MealSource.barcode => 'Produto escaneado',
    MealSource.quickAdd => 'Calorias digitadas',
    MealSource.manual => 'Manual',
    MealSource.plan => 'Plano',
  };
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.meal, required this.isDark});
  final Meal meal;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    if (meal.source == MealSource.plan) {
      final bg = isDark
          ? GemaColors.darkPrimaryCont
          : GemaColors.lightPrimaryCont;
      final fg = isDark
          ? GemaColors.darkOnPrimCont
          : GemaColors.lightOnPrimCont;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '📋 Plano',
          style: GemaTextStyles.micro.copyWith(color: fg, letterSpacing: 0),
        ),
      );
    }

    if (meal.status == MealStatus.done && meal.aiConfidence == null) {
      return const SizedBox.shrink();
    }

    final (label, bg, fg) = switch (meal.status) {
      MealStatus.done => (
        meal.aiConfidence == 'high'
            ? '● Alta confiança'
            : meal.aiConfidence == 'medium'
            ? '● Confiança média'
            : '● Baixa confiança',
        Colors.transparent,
        meal.aiConfidence == 'high'
            ? (isDark ? GemaColors.darkSuccess : GemaColors.lightSuccess)
            : meal.aiConfidence == 'medium'
            ? (isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary)
            : (isDark ? GemaColors.darkError : GemaColors.lightError),
      ),
      MealStatus.queued || MealStatus.processing => (
        '⏳ Processando',
        isDark ? GemaColors.darkSurfaceVar : GemaColors.lightSurfaceVar,
        isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub,
      ),
      MealStatus.error => (
        'Falha',
        isDark ? GemaColors.darkErrorCont : GemaColors.lightErrorCont,
        isDark ? GemaColors.darkOnErrCont : GemaColors.lightOnErrCont,
      ),
      MealStatus.provisional => (
        'Estimativa manual',
        isDark ? GemaColors.darkSecondaryCont : GemaColors.lightSecondaryCont,
        isDark ? GemaColors.darkOnSecCont : GemaColors.lightOnSecCont,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GemaTextStyles.micro.copyWith(color: fg, letterSpacing: 0),
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow({required this.meal, required this.isDark});
  final Meal meal;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final proteinColor = isDark
        ? GemaColors.chartProteinDark
        : GemaColors.chartProteinLight;
    final carbColor = isDark
        ? GemaColors.chartCarbsDark
        : GemaColors.chartCarbsLight;
    final fatColor = isDark
        ? GemaColors.chartFatDark
        : GemaColors.chartFatLight;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaceVar,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _cell(
                meal.source == MealSource.plan
                    ? '~${meal.kcalPoint}'
                    : '${meal.kcalPoint}',
                'kcal',
                primary,
                textSub,
              ),
              _cell('${meal.proteinPoint}g', 'prot', proteinColor, textSub),
              _cell('${meal.carbPoint}g', 'carb', carbColor, textSub),
              _cell('${meal.fatPoint}g', 'gord', fatColor, textSub),
            ],
          ),
          // On its own line: five cells do not fit a narrow screen.
          if (meal.kcalMin != meal.kcalMax) ...[
            const SizedBox(height: 8),
            Text(
              'intervalo: ${meal.kcalMin}–${meal.kcalMax} kcal',
              style: GemaTextStyles.label.copyWith(color: text),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }

  Widget _cell(String value, String label, Color valueColor, Color labelColor) {
    // Shrinks instead of overflowing on narrow screens with large text.
    return Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          children: [
            Text(
              value,
              style: GemaTextStyles.title.copyWith(color: valueColor),
            ),
            Text(
              label,
              style: GemaTextStyles.micro.copyWith(
                color: labelColor,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComponentTile extends StatelessWidget {
  const _ComponentTile({
    required this.c,
    required this.isDark,
    required this.surfaceVar,
    required this.text,
    required this.textSub,
    required this.primary,
  });
  final Map<String, dynamic> c;
  final bool isDark;
  final Color surfaceVar, text, textSub, primary;

  @override
  Widget build(BuildContext context) {
    final name = c['name'] as String? ?? '—';
    final massG = (c['estimated_mass_g'] as num?)?.toInt();
    final kcal = (c['kcal_point'] as num?)?.toInt() ?? 0;
    final protein = (c['protein_g'] as num?)?.toInt();
    final carbs = (c['carbohydrates_g'] as num?)?.toInt();
    final fat = (c['fat_g'] as num?)?.toInt();
    final hasMacros = protein != null || carbs != null || fat != null;
    final grupo = c['grupo_alimentar'] as String? ?? '';
    final preparo = c['metodo_preparo'] as String? ?? '';

    final proteinColor = isDark
        ? GemaColors.chartProteinDark
        : GemaColors.chartProteinLight;
    final carbColor = isDark
        ? GemaColors.chartCarbsDark
        : GemaColors.chartCarbsLight;
    final fatColor = isDark
        ? GemaColors.chartFatDark
        : GemaColors.chartFatLight;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: surfaceVar,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              _groupEmoji(grupo),
              style: const TextStyle(fontSize: 22),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: GemaTextStyles.label.copyWith(color: text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '~$kcal kcal',
                      style: GemaTextStyles.dataMono.copyWith(
                        color: primary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (massG != null) '~${massG}g',
                    if (grupo.isNotEmpty) _groupLabel(grupo),
                    if (preparo.isNotEmpty && preparo != 'desconhecido')
                      preparo,
                  ].join(' · '),
                  style: GemaTextStyles.micro.copyWith(
                    color: textSub,
                    letterSpacing: 0,
                  ),
                ),
                if (hasMacros) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 10,
                    runSpacing: 2,
                    children: [
                      if (protein != null)
                        Text(
                          '${protein}g P',
                          style: GemaTextStyles.micro.copyWith(
                            color: proteinColor,
                            letterSpacing: 0,
                          ),
                        ),
                      if (carbs != null)
                        Text(
                          '${carbs}g C',
                          style: GemaTextStyles.micro.copyWith(
                            color: carbColor,
                            letterSpacing: 0,
                          ),
                        ),
                      if (fat != null)
                        Text(
                          '${fat}g G',
                          style: GemaTextStyles.micro.copyWith(
                            color: fatColor,
                            letterSpacing: 0,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _groupEmoji(String g) => switch (g) {
    'proteina_animal' => '🥩',
    'proteina_vegetal' => '🌱',
    'laticinio' => '🥛',
    'graos_cereais' => '🌾',
    'tuberculo' => '🥔',
    'leguminosa' => '🫘',
    'vegetal' => '🥦',
    'fruta' => '🍎',
    'gordura_oleo' => '🫒',
    'doce_acucar' => '🍬',
    'bebida_calorica' => '🧃',
    'bebida_zero' => '💧',
    'molho_condimento' => '🧂',
    'ultraprocessado' => '📦',
    _ => '🍽️',
  };

  String _groupLabel(String g) => switch (g) {
    'proteina_animal' => 'proteína animal',
    'proteina_vegetal' => 'proteína vegetal',
    'laticinio' => 'laticínio',
    'graos_cereais' => 'grãos/cereais',
    'tuberculo' => 'tubérculo',
    'leguminosa' => 'leguminosa',
    'vegetal' => 'vegetal',
    'fruta' => 'fruta',
    'gordura_oleo' => 'gordura/óleo',
    'doce_acucar' => 'doce/açúcar',
    'bebida_calorica' => 'bebida calórica',
    'bebida_zero' => 'bebida zero',
    'molho_condimento' => 'molho/condimento',
    'ultraprocessado' => 'ultraprocessado',
    _ => 'outro',
  };
}
