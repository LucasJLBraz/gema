import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/logic/plan_logic.dart';
import '../../plan/models/meal_plan.dart';
import '../../plan/providers/plan_provider.dart';
import '../../plan/widgets/plan_slot_sheet.dart';
import '../models/meal.dart';
import '../providers/meal_provider.dart';
import '../widgets/meal_photo_gallery.dart';
import '../widgets/meal_time_row.dart';
import '../widgets/plan_slot_chooser.dart';
import '../widgets/plan_suggestion_card.dart';

/// Review screen for one meal. It never calls the AI: [QueueProcessor] owns
/// that, and this screen follows the meal's status in Isar.
class ConfirmMealScreen extends ConsumerStatefulWidget {
  const ConfirmMealScreen({
    super.key,
    required this.mealId,
    this.returnTo,
    this.keepOnExit = false,
  });
  final int mealId;
  final String? returnTo;

  /// Right after capture, leaving discards the meal. When the meal was already
  /// in the day's list, leaving keeps it.
  final bool keepOnExit;

  @override
  ConsumerState<ConfirmMealScreen> createState() => _ConfirmMealScreenState();
}

class _ConfirmMealScreenState extends ConsumerState<ConfirmMealScreen> {
  bool _saving = false;

  MealQueueNotifier get _notifier =>
      ref.read(mealQueueNotifierProvider.notifier);

  void _leave() => context.go(widget.returnTo ?? '/home');

  Future<void> _exit() async {
    if (_saving) return;
    if (!widget.keepOnExit) await _notifier.deleteMeal(widget.mealId);
    if (mounted) _leave();
  }

  /// Runs one meal action at a time.
  Future<void> _guard(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmSuggestion(
    Meal meal,
    PlanDoc plan,
    PlanSlot slot,
    PlanVariant variant,
  ) => _guard(() async {
    await _notifier.savePlanMeal(
      meal.id,
      plan: plan,
      slotId: slot.id,
      variantId: variant.id,
      selection: decodePlanSelection(meal.planSelectionJson),
      eatenAt: meal.capturedAt,
    );
    if (mounted) _leave();
  });

  Future<void> _adjustSuggestion(
    Meal meal,
    PlanDoc plan,
    PlanSlot slot,
    PlanVariant variant,
  ) async {
    final saved = await showPlanSlotSheet(
      context,
      plan: plan,
      slot: slot,
      initialSelection: PlanSelection(
        variantId: variant.id,
        groups: decodePlanSelection(meal.planSelectionJson),
      ),
      alreadyLoggedToday: false,
      editing: meal,
    );
    if (saved == true && mounted) _leave();
  }

  /// "It was this meal of the plan": judged again, only against that one.
  Future<void> _chooseSlot(Meal meal, PlanDoc plan, List<PlanSlot> slots) =>
      _guard(() async {
        final slot = await showPlanSlotChooser(context, slots);
        if (slot == null) return;
        await _notifier.judgeAsPlanSlot(
          meal.id,
          planRef: plan.ref,
          slotId: slot.id,
        );
      });

  /// Suggestion body and its confirm action, or `null` when the plan changed
  /// since the match (then the only sensible action left is estimating).
  ({Widget body, VoidCallback? onConfirm})? _buildSuggestion(Meal meal) {
    final plan = ref.watch(activePlanDocProvider);
    // Still loading is not the same as "the plan changed".
    if (plan == null && ref.watch(activePlanRecordProvider).isLoading) {
      return (
        body: const Center(child: CircularProgressIndicator()),
        onConfirm: null,
      );
    }
    if (plan == null || plan.ref != meal.planRef) return null;
    final slot = plan.slotById(meal.planSlotId ?? '');
    final variant = slot?.variantById(meal.planVariantId ?? '');
    if (slot == null || variant == null) return null;
    final selection = decodePlanSelection(meal.planSelectionJson);
    final otherSlots = [
      for (final s in plan.slots)
        if (s.id != slot.id) s,
    ];
    final card = PlanSuggestionCard(
      slot: slot,
      variant: variant,
      selection: selection,
      kcal: meal.kcalPoint,
      kcalMin: meal.kcalMin,
      kcalMax: meal.kcalMax,
      detail: PlanDetail.decode(meal.planDetailJson),
      hasPhoto: meal.allPhotoPaths.isNotEmpty,
      refining: meal.planRefining == true,
      onPortion: _saving
          ? null
          : (groupId, portion) => _notifier.updatePlanDetail(
              meal.id,
              plan,
              (d) => d.withPortion(groupId, portion),
            ),
      onRemoveExtra: _saving
          ? null
          : (extra) => _notifier.updatePlanDetail(
              meal.id,
              plan,
              (d) => d.withoutExtra(extra),
            ),
      onAdjust: _saving
          ? null
          : () => _adjustSuggestion(meal, plan, slot, variant),
      onOtherSlot: _saving || otherSlots.isEmpty
          ? null
          : () => _chooseSlot(meal, plan, otherSlots),
      onReject: _saving
          ? null
          : () => _guard(() => _notifier.rejectPlanSuggestion(meal.id)),
    );
    return (
      body: card,
      onConfirm: _saving || !hasPlanSelection(selection)
          ? null
          : () => _confirmSuggestion(meal, plan, slot, variant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final onPrimary = isDark ? const Color(0xFF2A1800) : Colors.white;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final textDis = isDark ? GemaColors.darkTextDis : GemaColors.lightTextDis;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final proteinColor = isDark
        ? GemaColors.chartProteinDark
        : GemaColors.chartProteinLight;
    final carbColor = isDark
        ? GemaColors.chartCarbsDark
        : GemaColors.chartCarbsLight;
    final fatColor = isDark
        ? GemaColors.chartFatDark
        : GemaColors.chartFatLight;

    final mealAsync = ref.watch(mealByIdProvider(widget.mealId));
    final meal = mealAsync.valueOrNull;
    final pending =
        meal != null &&
        (meal.status == MealStatus.queued ||
            meal.status == MealStatus.processing);
    final failed = meal != null && meal.status == MealStatus.error;
    final suggested = meal != null && isPlanSuggestion(meal);
    final suggestion = suggested ? _buildSuggestion(meal) : null;
    final plan = ref.watch(activePlanDocProvider);

    // Parse AI result from raw JSON (available after analysis completes),
    // preferring persisted components when user scaled kcal via the slider.
    Map<String, dynamic>? aiJson;
    String aiSummary = '';
    String? clarifyingQuestion;
    List<Map<String, dynamic>> aiComponents = [];
    if (meal != null && meal.aiRawJson != null) {
      try {
        aiJson = jsonDecode(meal.aiRawJson!) as Map<String, dynamic>;
        aiSummary = aiJson['meal_summary'] as String? ?? '';
        clarifyingQuestion = aiJson['clarifying_question'] as String?;
        aiComponents = List<Map<String, dynamic>>.from(
          (aiJson['components'] as List? ?? []).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      } catch (_) {}
    }
    if (meal != null && meal.components.isAttached) {
      if (meal.components.isEmpty) {
        meal.components.loadSync();
      }
      if (meal.components.isNotEmpty &&
          (aiComponents.isEmpty || meal.userEditedKcal)) {
        aiComponents = meal.components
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

    final existingPhotos = meal == null
        ? const <String>[]
        : meal.allPhotoPaths
              .where((p) => p.isNotEmpty && File(p).existsSync())
              .toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _exit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.keepOnExit ? 'Revisar refeição' : 'Confirmar refeição',
          ),
          leading: IconButton(
            icon: Icon(widget.keepOnExit ? Icons.arrow_back : Icons.close),
            tooltip: widget.keepOnExit ? 'Voltar' : 'Descartar refeição',
            onPressed: _exit,
          ),
        ),
        // Pinned, so saving never needs a scroll.
        bottomNavigationBar:
            meal == null ||
                pending ||
                failed ||
                (suggested && suggestion == null)
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: ElevatedButton(
                    onPressed: suggested ? suggestion!.onConfirm : _leave,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: primary,
                      foregroundColor: onPrimary,
                    ),
                    child: Text(
                      suggested
                          ? 'Foi isso, registrar'
                          : widget.keepOnExit
                          ? 'Pronto'
                          : 'Salvar refeição',
                    ),
                  ),
                ),
              ),
        body: SafeArea(
          child: meal == null
              ? Center(
                  child: mealAsync.hasValue
                      ? _NotFoundBody(onLeave: _leave)
                      : const CircularProgressIndicator(),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Photo gallery / thumbnail
                      if (existingPhotos.isNotEmpty) ...[
                        MealPhotoGallery(
                          photoPaths: existingPhotos,
                          isDark: isDark,
                          height: 180,
                          fit: BoxFit.cover,
                        ),
                        const SizedBox(height: 16),
                      ],

                      MealTimeRow(mealId: meal.id, capturedAt: meal.capturedAt),
                      const SizedBox(height: 14),

                      if (pending)
                        _PendingBody(
                          processing: meal.status == MealStatus.processing,
                          textSub: textSub,
                          onContinue: _leave,
                        )
                      else if (failed)
                        _FailedBody(
                          isDark: isDark,
                          canAnalyze:
                              meal.allPhotoPaths.isNotEmpty ||
                              meal.userNote.isNotEmpty,
                          onRetry: _saving
                              ? null
                              : () =>
                                    _guard(() => _notifier.retryMeal(meal.id)),
                          onLeave: _exit,
                        )
                      else if (suggested)
                        suggestion?.body ??
                            _StaleSuggestionBody(
                              textSub: textSub,
                              onEstimate: _saving
                                  ? null
                                  : () => _guard(
                                      () => _notifier.rejectPlanSuggestion(
                                        meal.id,
                                      ),
                                    ),
                            )
                      else ...[
                        // Confidence badge
                        if (meal.aiConfidence != null) ...[
                          Row(
                            children: [
                              Text(
                                _confidenceText(meal.aiConfidence!),
                                style: GemaTextStyles.label.copyWith(
                                  color: _confidenceColor(
                                    meal.aiConfidence!,
                                    isDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _confidenceHint(meal.aiConfidence!),
                                  style: GemaTextStyles.micro.copyWith(
                                    color: textDis,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],

                        // AI meal summary
                        if (aiSummary.isNotEmpty) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surfaceVar,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              aiSummary,
                              style: GemaTextStyles.body.copyWith(color: text),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Components list
                        if (aiComponents.isNotEmpty) ...[
                          Text(
                            'COMPONENTES',
                            style: GemaTextStyles.caption.copyWith(
                              color: textSub,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...aiComponents.map(
                            (c) => _ComponentRow(
                              component: c,
                              isDark: isDark,
                              surfaceVar: surfaceVar,
                              text: text,
                              textSub: textSub,
                              primary: primary,
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],

                        // Clarifying question
                        if (clarifyingQuestion != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? GemaColors.darkPrimaryCont
                                  : GemaColors.lightPrimaryCont,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.help_outline,
                                  size: 18,
                                  color: isDark
                                      ? GemaColors.darkOnPrimCont
                                      : GemaColors.lightOnPrimCont,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    clarifyingQuestion,
                                    style: GemaTextStyles.body.copyWith(
                                      color: isDark
                                          ? GemaColors.darkOnPrimCont
                                          : GemaColors.lightOnPrimCont,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Interval display
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: surfaceVar,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _IntervalCell(
                                label: 'Mínimo',
                                value: '${meal.kcalMin}',
                                text: text,
                                textSub: textSub,
                              ),
                              Column(
                                children: [
                                  Text(
                                    '${meal.kcalPoint}',
                                    style: GemaTextStyles.display.copyWith(
                                      color: primary,
                                      fontSize: 28,
                                      letterSpacing: -1,
                                    ),
                                  ),
                                  Text(
                                    'kcal',
                                    style: GemaTextStyles.micro.copyWith(
                                      color: textSub,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                              _IntervalCell(
                                label: 'Máximo',
                                value: '${meal.kcalMax}',
                                text: text,
                                textSub: textSub,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Kcal stepper
                        _KcalStepper(
                          value: meal.kcalPoint,
                          isDark: isDark,
                          onChanged: (v) =>
                              _notifier.updateKcalPoint(meal.id, v),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Macros ajustados proporcionalmente',
                          style: GemaTextStyles.micro.copyWith(
                            color: textDis,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Macro chips
                        Row(
                          children: [
                            _MacroChip(
                              label: 'Proteína',
                              value: '${meal.proteinPoint}g',
                              color: proteinColor,
                              surfaceVar: surfaceVar,
                              text: text,
                              textSub: textSub,
                            ),
                            const SizedBox(width: 8),
                            _MacroChip(
                              label: 'Carboidrato',
                              value: '${meal.carbPoint}g',
                              color: carbColor,
                              surfaceVar: surfaceVar,
                              text: text,
                              textSub: textSub,
                            ),
                            const SizedBox(width: 8),
                            _MacroChip(
                              label: 'Gordura',
                              value: '${meal.fatPoint}g',
                              color: fatColor,
                              surfaceVar: surfaceVar,
                              text: text,
                              textSub: textSub,
                            ),
                          ],
                        ),
                        if (plan != null && canJudgeAsPlanSlot(meal)) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _chooseSlot(meal, plan, plan.slots),
                            icon: const Icon(
                              Icons.restaurant_menu_outlined,
                              size: 18,
                            ),
                            label: const Text('É uma refeição do plano'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  String _confidenceText(String c) => switch (c) {
    'high' => '● Alta confiança',
    'medium' => '● Confiança média',
    _ => '● Baixa confiança',
  };

  Color _confidenceColor(String c, bool isDark) => switch (c) {
    'high' => isDark ? GemaColors.darkSuccess : GemaColors.lightSuccess,
    'medium' => isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary,
    _ => isDark ? GemaColors.darkError : GemaColors.lightError,
  };

  String _confidenceHint(String c) => switch (c) {
    'high' => '— referência de escala identificada',
    'medium' => '— escala parcialmente identificada',
    _ => '— sem referência de escala clara',
  };
}

class _PendingBody extends StatelessWidget {
  const _PendingBody({
    required this.processing,
    required this.textSub,
    required this.onContinue,
  });
  final bool processing;
  final Color textSub;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        const Center(child: CircularProgressIndicator()),
        const SizedBox(height: 16),
        Text(
          processing
              ? 'Analisando a refeição…'
              : 'Na fila. A análise começa assim que houver conexão.',
          style: GemaTextStyles.body.copyWith(color: textSub),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: onContinue,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: const Text('Continuar em segundo plano'),
        ),
      ],
    );
  }
}

class _NotFoundBody extends StatelessWidget {
  const _NotFoundBody({required this.onLeave});
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Refeição não encontrada.'),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: onLeave, child: const Text('Voltar')),
      ],
    );
  }
}

class _FailedBody extends StatelessWidget {
  const _FailedBody({
    required this.isDark,
    required this.canAnalyze,
    required this.onRetry,
    required this.onLeave,
  });
  final bool isDark;
  final bool canAnalyze;
  final VoidCallback? onRetry;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark
                ? GemaColors.darkErrorCont
                : GemaColors.lightErrorCont,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            canAnalyze
                ? 'Não foi possível estimar esta refeição. Confira a chave do '
                      'Gemini em Configurações e tente de novo.'
                : 'Não há o que analisar: esta refeição não tem foto nem '
                      'descrição.',
            style: GemaTextStyles.body.copyWith(
              color: isDark
                  ? GemaColors.darkOnErrCont
                  : GemaColors.lightOnErrCont,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (canAnalyze)
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Tentar novamente'),
          )
        else
          ElevatedButton(onPressed: onLeave, child: const Text('Voltar')),
      ],
    );
  }
}

class _StaleSuggestionBody extends StatelessWidget {
  const _StaleSuggestionBody({required this.textSub, required this.onEstimate});
  final Color textSub;
  final VoidCallback? onEstimate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Esta refeição foi comparada com um plano que não está mais ativo.',
          style: GemaTextStyles.body.copyWith(color: textSub),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: onEstimate,
          child: const Text('Estimar refeição'),
        ),
      ],
    );
  }
}

class _IntervalCell extends StatelessWidget {
  const _IntervalCell({
    required this.label,
    required this.value,
    required this.text,
    required this.textSub,
  });
  final String label;
  final String value;
  final Color text;
  final Color textSub;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: GemaTextStyles.micro.copyWith(
            color: textSub,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 4),
        Text(value, style: GemaTextStyles.title.copyWith(color: text)),
      ],
    );
  }
}

class _KcalStepper extends StatefulWidget {
  const _KcalStepper({
    required this.value,
    required this.isDark,
    required this.onChanged,
  });
  final int value;
  final bool isDark;
  final ValueChanged<int> onChanged;

  @override
  State<_KcalStepper> createState() => _KcalStepperState();
}

class _KcalStepperState extends State<_KcalStepper> {
  /// Thumb position while dragging. Saved on release only, so repeated rounding
  /// does not drift the macros.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final isDark = widget.isDark;
    final onChanged = widget.onChanged;
    final outline = isDark ? GemaColors.darkOutline : GemaColors.lightOutline;
    final surface = isDark ? GemaColors.darkSurface : GemaColors.lightSurface;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;

    return Row(
      children: [
        _btn(
          Icons.remove,
          'Menos 10 kcal',
          outline,
          surface,
          text,
          () => onChanged((value - 10).clamp(0, 9999)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
            ),
            child: Slider(
              value: _dragging ?? value.clamp(0, 2000).toDouble(),
              min: 0,
              max: 2000,
              divisions: 400,
              label: '${(_dragging ?? value).round()} kcal',
              onChanged: (v) => setState(() => _dragging = v),
              onChangeEnd: (v) {
                setState(() => _dragging = null);
                onChanged(v.round());
              },
            ),
          ),
        ),
        _btn(
          Icons.add,
          'Mais 10 kcal',
          outline,
          surface,
          text,
          () => onChanged((value + 10).clamp(0, 9999)),
        ),
      ],
    );
  }

  Widget _btn(
    IconData icon,
    String tooltip,
    Color outline,
    Color surface,
    Color text,
    VoidCallback onTap,
  ) => IconButton.outlined(
    onPressed: onTap,
    tooltip: tooltip,
    icon: Icon(icon, size: 18),
    style: IconButton.styleFrom(
      minimumSize: const Size(48, 48),
      foregroundColor: text,
      backgroundColor: surface,
      side: BorderSide(color: outline, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    ),
  );
}

class _MacroChip extends StatelessWidget {
  const _MacroChip({
    required this.label,
    required this.value,
    required this.color,
    required this.surfaceVar,
    required this.text,
    required this.textSub,
  });
  final String label;
  final String value;
  final Color color;
  final Color surfaceVar;
  final Color text;
  final Color textSub;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: surfaceVar,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: GemaTextStyles.micro.copyWith(
                color: textSub,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 3),
            Text(value, style: GemaTextStyles.title.copyWith(color: text)),
          ],
        ),
      ),
    );
  }
}

class _ComponentRow extends StatelessWidget {
  const _ComponentRow({
    required this.component,
    required this.isDark,
    required this.surfaceVar,
    required this.text,
    required this.textSub,
    required this.primary,
  });

  final Map<String, dynamic> component;
  final bool isDark;
  final Color surfaceVar;
  final Color text;
  final Color textSub;
  final Color primary;

  @override
  Widget build(BuildContext context) {
    final name = component['name'] as String? ?? '—';
    final grupo = component['grupo_alimentar'] as String? ?? '';
    final massG = (component['estimated_mass_g'] as num?)?.toInt();
    final kcal = (component['kcal_point'] as num?)?.toInt() ?? 0;
    final protein = (component['protein_g'] as num?)?.toInt();
    final carbs = (component['carbohydrates_g'] as num?)?.toInt();
    final fat = (component['fat_g'] as num?)?.toInt();
    final hasMacros = protein != null || carbs != null || fat != null;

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
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              style: const TextStyle(fontSize: 20),
            ),
          ),
          const SizedBox(width: 10),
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
                if (massG != null)
                  Text(
                    '~${massG}g',
                    style: GemaTextStyles.micro.copyWith(
                      color: textSub,
                      letterSpacing: 0,
                    ),
                  ),
                if (hasMacros) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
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
}
