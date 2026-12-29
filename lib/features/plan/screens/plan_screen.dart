import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/notifications/notification_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../../goals/providers/goal_provider.dart';
import '../../meals/providers/meal_provider.dart';
import '../logic/plan_logic.dart';
import '../models/meal_plan.dart';
import '../providers/plan_provider.dart';
import '../widgets/import_plan_sheet.dart';
import '../widgets/log_plan_slot.dart';
import '../widgets/plan_slot_sheet.dart';
import '../widgets/shopping_list_tab.dart';

enum _PlanSegment { today, market, guidelines }

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key, this.initialSlotId, this.ateOn});

  /// Slot to open right away, when coming from a reminder.
  final String? initialSlotId;

  /// Day (`yyyy-MM-dd`) of a reminder whose "Comi" action was tapped: the slot
  /// is recorded directly instead of opened.
  final String? ateOn;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  _PlanSegment _segment = _PlanSegment.today;
  String? _openedSlotId;

  @override
  void didUpdateWidget(covariant PlanScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSlotId != oldWidget.initialSlotId) {
      _openedSlotId = null;
    }
  }

  void _maybeOpenInitialSlot(PlanDoc plan, List<ResolvedSlotState> slots) {
    final targetId = widget.initialSlotId;
    if (targetId == null || targetId.isEmpty || _openedSlotId == targetId) {
      return;
    }
    ResolvedSlotState? match;
    for (final s in slots) {
      if (s.slot.id == targetId) {
        match = s;
        break;
      }
    }
    if (match == null) return;
    _openedSlotId = targetId;
    final slotState = match;
    // A reminder left in the tray since another day must not record today.
    final recordNow =
        !slotState.isLogged &&
        widget.ateOn == isoDay(ref.read(clockProvider)());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final router = GoRouter.maybeOf(context);
      if (recordNow) {
        await logPlanSlot(context, ref, plan: plan, slotState: slotState);
        router?.go('/home');
        return;
      }
      // Drops the query so the same reminder can open the slot again later.
      router?.go('/plan');
      await openPlanSlot(context, plan: plan, slotState: slotState);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;

    final planRecordAsync = ref.watch(activePlanRecordProvider);
    final plan = ref.watch(activePlanDocProvider);
    final slots = ref.watch(todayPlanSlotsProvider);
    final goal = ref.watch(activeGoalProvider).valueOrNull;

    // On a cold start the plan loads before the meals. Acting then would use the
    // default options and could record a slot twice.
    final mealsReady =
        !ref.watch(todayMealsProvider).isLoading &&
        !ref.watch(planHistoricalMealsProvider).isLoading;
    if (plan != null && slots.isNotEmpty && mealsReady) {
      _maybeOpenInitialSlot(plan, slots);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Plano alimentar')),
      body: planRecordAsync.isLoading && plan == null
          ? const Center(child: CircularProgressIndicator())
          : plan == null
          ? _EmptyPlanState(
              text: text,
              textSub: textSub,
              onImport: () => showImportPlanSheet(context),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: surfaceVar,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SegmentButton(
                            label: 'Hoje',
                            selected: _segment == _PlanSegment.today,
                            primary: primary,
                            text: text,
                            isDark: isDark,
                            onTap: () =>
                                setState(() => _segment = _PlanSegment.today),
                          ),
                        ),
                        Expanded(
                          child: _SegmentButton(
                            label: 'Mercado',
                            selected: _segment == _PlanSegment.market,
                            primary: primary,
                            text: text,
                            isDark: isDark,
                            onTap: () =>
                                setState(() => _segment = _PlanSegment.market),
                          ),
                        ),
                        Expanded(
                          child: _SegmentButton(
                            label: 'Orientações',
                            selected: _segment == _PlanSegment.guidelines,
                            primary: primary,
                            text: text,
                            isDark: isDark,
                            onTap: () => setState(
                              () => _segment = _PlanSegment.guidelines,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: switch (_segment) {
                    _PlanSegment.today => _TodayPlanTab(
                      plan: plan,
                      slots: slots,
                      kcalTarget: goal?.kcalTarget,
                      isDark: isDark,
                      text: text,
                      textSub: textSub,
                      primary: primary,
                      primaryCont: primaryCont,
                      onPrimCont: onPrimCont,
                      surfaceVar: surfaceVar,
                    ),
                    _PlanSegment.market => ShoppingListTab(
                      plan: plan,
                      slots: slots,
                    ),
                    _PlanSegment.guidelines => _GuidelinesTab(
                      plan: plan,
                      text: text,
                      textSub: textSub,
                      primaryCont: primaryCont,
                      onPrimCont: onPrimCont,
                      surfaceVar: surfaceVar,
                    ),
                  },
                ),
              ],
            ),
    );
  }
}

class _EmptyPlanState extends StatelessWidget {
  const _EmptyPlanState({
    required this.text,
    required this.textSub,
    required this.onImport,
  });

  final Color text;
  final Color textSub;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('📋', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 16),
            Text(
              'Nenhum plano importado',
              style: GemaTextStyles.headline.copyWith(color: text),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Importe o JSON do seu plano alimentar para acompanhar os horários e registrar refeições com um toque.',
              style: GemaTextStyles.body.copyWith(color: textSub),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            ElevatedButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.upload_file),
              label: const Text('Importar plano'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.primary,
    required this.text,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color primary;
  final Color text;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final onPrimary = isDark ? const Color(0xFF2A1800) : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          // One line at large text sizes: "Orientações" would break mid-word.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: GemaTextStyles.button.copyWith(
                color: selected ? onPrimary : text,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayPlanTab extends StatelessWidget {
  const _TodayPlanTab({
    required this.plan,
    required this.slots,
    required this.kcalTarget,
    required this.isDark,
    required this.text,
    required this.textSub,
    required this.primary,
    required this.primaryCont,
    required this.onPrimCont,
    required this.surfaceVar,
  });

  final PlanDoc plan;
  final List<ResolvedSlotState> slots;
  final int? kcalTarget;
  final bool isDark;
  final Color text;
  final Color textSub;
  final Color primary;
  final Color primaryCont;
  final Color onPrimCont;
  final Color surfaceVar;

  @override
  Widget build(BuildContext context) {
    final loggedCount = slots.where((s) => s.isLogged).length;
    final dayPlanKcal = computeDayPlanKcal(plan: plan, slots: slots);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        // Top progress summary
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surfaceVar,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$loggedCount de ${slots.length} registradas',
                style: GemaTextStyles.title.copyWith(color: text),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Plano: ~$dayPlanKcal kcal',
                    style: GemaTextStyles.dataMono.copyWith(color: primary),
                  ),
                  if (kcalTarget != null) ...[
                    Text(
                      'Meta atual: $kcalTarget kcal',
                      style: GemaTextStyles.body.copyWith(color: textSub),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        for (final slotState in slots)
          _SlotCard(
            plan: plan,
            slotState: slotState,
            isDark: isDark,
            text: text,
            textSub: textSub,
            primary: primary,
            primaryCont: primaryCont,
            onPrimCont: onPrimCont,
            surfaceVar: surfaceVar,
          ),
      ],
    );
  }
}

class _SlotCard extends StatelessWidget {
  const _SlotCard({
    required this.plan,
    required this.slotState,
    required this.isDark,
    required this.text,
    required this.textSub,
    required this.primary,
    required this.primaryCont,
    required this.onPrimCont,
    required this.surfaceVar,
  });

  final PlanDoc plan;
  final ResolvedSlotState slotState;
  final bool isDark;
  final Color text;
  final Color textSub;
  final Color primary;
  final Color primaryCont;
  final Color onPrimCont;
  final Color surfaceVar;

  @override
  Widget build(BuildContext context) {
    final slot = slotState.slot;
    final variant =
        slot.variantById(slotState.initialSelection.variantId) ??
        slot.variants.first;
    final options = selectedOptionsForVariant(
      variant: variant,
      selection: slotState.initialSelection.groups,
    );

    final (statusLabel, statusBg, statusFg) = switch (slotState.status) {
      PlanSlotStatus.logged => (
        'Registrada',
        isDark ? GemaColors.darkSuccessCont : GemaColors.lightSuccessCont,
        isDark ? GemaColors.darkSuccess : GemaColors.lightSuccess,
      ),
      PlanSlotStatus.now => ('Agora', primaryCont, onPrimCont),
      PlanSlotStatus.upcoming => ('Próxima', surfaceVar, textSub),
      PlanSlotStatus.unlogged => ('Não registrada', surfaceVar, textSub),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: slotState.status == PlanSlotStatus.now
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: primary, width: 1.5),
            )
          : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openPlanSlot(context, plan: plan, slotState: slotState),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(slot.emoji, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slot.label,
                          style: GemaTextStyles.title.copyWith(color: text),
                        ),
                        Text(
                          slot.time,
                          style: GemaTextStyles.dataMono.copyWith(
                            color: textSub,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: GemaTextStyles.micro.copyWith(
                        color: statusFg,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      options.isEmpty
                          ? variant.label
                          : options.map((o) => o.label).join(' · '),
                      style: GemaTextStyles.body.copyWith(
                        color: textSub,
                        fontSize: 13,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '~${slotState.totals.kcal} kcal',
                    style: GemaTextStyles.dataMono.copyWith(color: primary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuidelinesTab extends StatelessWidget {
  const _GuidelinesTab({
    required this.plan,
    required this.text,
    required this.textSub,
    required this.primaryCont,
    required this.onPrimCont,
    required this.surfaceVar,
  });

  final PlanDoc plan;
  final Color text;
  final Color textSub;
  final Color primaryCont;
  final Color onPrimCont;
  final Color surfaceVar;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: surfaceVar,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan.name,
                      style: GemaTextStyles.title.copyWith(color: text),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: primaryCont,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Revisão ${plan.revision}',
                  style: GemaTextStyles.micro.copyWith(
                    color: onPrimCont,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (plan.guidelines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Nenhuma orientação cadastrada neste plano.',
              style: GemaTextStyles.body.copyWith(color: textSub),
              textAlign: TextAlign.center,
            ),
          )
        else
          for (final g in plan.guidelines)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.title,
                      style: GemaTextStyles.title.copyWith(color: text),
                    ),
                    const SizedBox(height: 8),
                    for (final item in g.items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '•  ',
                              style: GemaTextStyles.body.copyWith(
                                color: textSub,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                item,
                                style: GemaTextStyles.body.copyWith(
                                  color: textSub,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
