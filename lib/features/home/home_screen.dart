import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/notifications/notification_service.dart';
import '../../core/time/current_day_provider.dart';
import '../gamification/providers/xp_provider.dart';
import '../goals/providers/goal_provider.dart';
import '../meals/models/meal.dart';
import '../meals/providers/meal_provider.dart';
import '../meals/screens/describe_meal_sheet.dart';
import '../meals/widgets/quick_add_sheet.dart';
import '../reminders/logic/reminder_scheduler_logic.dart';
import '../reminders/models/reminder_settings.dart';
import '../reminders/providers/reminder_provider.dart';
import '../water/providers/water_provider.dart';
import '../water/widgets/water_amount_dialog.dart';
import '../weight/widgets/morning_weight_card.dart';
import 'widgets/calorie_ring.dart';
import 'widgets/macro_bars.dart';
import 'widgets/meal_list_tile.dart';
import 'widgets/next_meal_plan_card.dart';
import 'widgets/water_strip.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.drank, this.drankOn});

  /// Amount of a "Bebi" notification action, in ml, to record once.
  final String? drank;

  /// Day (`yyyy-MM-dd`) of that notification; another day records nothing.
  final String? drankOn;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    _recordDrinkFromRoute();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.drank != oldWidget.drank ||
        widget.drankOn != oldWidget.drankOn) {
      _recordDrinkFromRoute();
    }
  }

  /// Runs on a new query only, so rebuilds never record twice.
  void _recordDrinkFromRoute() {
    final drank = widget.drank;
    final drankOn = widget.drankOn;
    if (drank == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Drops the query so the same notification route can record again later.
      GoRouter.maybeOf(context)?.go('/home');
      final ml = int.tryParse(drank);
      if (ml == null || !isValidDrankMl(ml)) return;
      if (drankOn != isoDay(ref.read(clockProvider)())) return;

      await _addWater(ml);
    });
  }

  /// Records a drink and offers to take it back, like a logged meal.
  Future<void> _addWater(int ml) async {
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    await ref.read(todayWaterMlProvider.notifier).add(ml);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${formatMlPtBr(ml)} de água registrados.'),
          duration: const Duration(seconds: 6),
          persist: false,
          action: SnackBarAction(
            label: 'Desfazer',
            onPressed: () =>
                container.read(todayWaterMlProvider.notifier).remove(ml),
          ),
        ),
      );
  }

  Future<void> _editBottle(int? current) async {
    final ml = await showBottleSizeDialog(context, current);
    if (ml == null || !mounted) return;
    await ref
        .read(reminderSettingsNotifierProvider.notifier)
        .setWaterBottleMl(ml);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final onPrimary = isDark ? const Color(0xFF2A1800) : Colors.white;
    final primaryCont = isDark
        ? GemaColors.darkPrimaryCont
        : GemaColors.lightPrimaryCont;
    final onPrimCont = isDark
        ? GemaColors.darkOnPrimCont
        : GemaColors.lightOnPrimCont;

    final goalAsync = ref.watch(activeGoalProvider);
    final mealsAsync = ref.watch(todayMealsProvider);
    final waterAsync = ref.watch(todayWaterMlProvider);
    final xpLevelAsync = ref.watch(xpLevelProvider);
    final waterSetting = ref.watch(waterReminderSettingProvider).valueOrNull;

    final goal = goalAsync.valueOrNull;
    final meals = mealsAsync.valueOrNull ?? [];
    final waterMl = waterAsync.valueOrNull ?? 0;
    final level = xpLevelAsync.valueOrNull ?? 0;

    final totalKcal = meals.fold(0, (s, m) => s + m.kcalPoint);
    final totalProtein = meals.fold(0, (s, m) => s + m.proteinPoint);
    final totalCarb = meals.fold(0, (s, m) => s + m.carbPoint);
    final totalFat = meals.fold(0, (s, m) => s + m.fatPoint);

    // Uncertainty range: AI photo meals use real Gemini min/max; others use point
    final totalKcalMin = meals.fold(
      0,
      (s, m) => s + (m.source == MealSource.aiPhoto ? m.kcalMin : m.kcalPoint),
    );
    final totalKcalMax = meals.fold(
      0,
      (s, m) => s + (m.source == MealSource.aiPhoto ? m.kcalMax : m.kcalPoint),
    );
    final totalProteinMax = meals.fold(
      0,
      (s, m) =>
          s + (m.source == MealSource.aiPhoto ? m.proteinMax : m.proteinPoint),
    );
    final totalCarbMax = meals.fold(
      0,
      (s, m) => s + (m.source == MealSource.aiPhoto ? m.carbMax : m.carbPoint),
    );
    final totalFatMax = meals.fold(
      0,
      (s, m) => s + (m.source == MealSource.aiPhoto ? m.fatMax : m.fatPoint),
    );
    final hasRange = totalKcalMax - totalKcalMin >= 20;

    final kcalTarget = goal?.kcalTarget ?? 2000;
    final proteinTarget = goal?.proteinTargetG ?? 130;
    final carbTarget = goal?.carbTargetG ?? 210;
    final fatTarget = goal?.fatTargetG ?? 68;

    final kcalPct = kcalTarget > 0 ? totalKcal / kcalTarget : 0.0;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'gema',
                          style: GemaTextStyles.display.copyWith(
                            color: primary,
                            fontSize: 28,
                            letterSpacing: -1,
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: primaryCont,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                'Nível $level',
                                style: GemaTextStyles.label.copyWith(
                                  color: onPrimCont,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.settings_outlined),
                              onPressed: () => context.push('/settings'),
                              tooltip: 'Configurações',
                            ),
                          ],
                        ),
                      ],
                    ),
                    const MorningWeightCard(),
                    const SizedBox(height: 20),

                    // Next meal from active plan (renders nothing without plan)
                    const NextMealPlanCard(),

                    // Progress card
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            CalorieRing(
                              consumed: totalKcal,
                              target: kcalTarget,
                              pct: kcalPct.clamp(0, 1.2),
                              isDark: isDark,
                              pctMin: hasRange
                                  ? (totalKcalMin / kcalTarget).clamp(0.0, 1.2)
                                  : null,
                              pctMax: hasRange
                                  ? (totalKcalMax / kcalTarget).clamp(0.0, 1.2)
                                  : null,
                              rangeMin: hasRange ? totalKcalMin : null,
                              rangeMax: hasRange ? totalKcalMax : null,
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                              child: MacroBars(
                                protein: totalProtein,
                                proteinTarget: proteinTarget,
                                carb: totalCarb,
                                carbTarget: carbTarget,
                                fat: totalFat,
                                fatTarget: fatTarget,
                                isDark: isDark,
                                proteinMax: hasRange ? totalProteinMax : null,
                                carbMax: hasRange ? totalCarbMax : null,
                                fatMax: hasRange ? totalFatMax : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Remaining + XP row
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Text(
                            _remainingLabel(
                              kcalTarget,
                              totalKcal,
                              hasRange ? (totalKcalMin, totalKcalMax) : null,
                            ),
                            style: GemaTextStyles.body.copyWith(
                              color: isDark
                                  ? GemaColors.darkTextSub
                                  : GemaColors.lightTextSub,
                            ),
                          ),
                          const Spacer(),
                          if (meals.any(
                            (m) =>
                                m.status == MealStatus.queued ||
                                m.status == MealStatus.processing,
                          ))
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? GemaColors.darkSurfaceVar
                                    : GemaColors.lightSurfaceVar,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Analisando…',
                                style: GemaTextStyles.caption.copyWith(
                                  color: isDark
                                      ? GemaColors.darkTextSub
                                      : GemaColors.lightTextSub,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Water strip
                    WaterStrip(
                      currentMl: waterMl,
                      goalMl:
                          waterSetting?.dailyGoalMl ?? defaultWaterDailyGoalMl,
                      bottleMl: waterSetting?.bottleMl,
                      onEditBottle: () => _editBottle(waterSetting?.bottleMl),
                      isDark: isDark,
                      onAdd: _addWater,
                      onRemove: (ml) =>
                          ref.read(todayWaterMlProvider.notifier).remove(ml),
                    ),
                    const SizedBox(height: 20),

                    // Action buttons
                    _ActionButtons(
                      primary: primary,
                      onPrimary: onPrimary,
                      primaryCont: primaryCont,
                      onPrimCont: onPrimCont,
                    ),
                    const SizedBox(height: 20),

                    // Today's meals
                    if (meals.isNotEmpty) ...[
                      Text(
                        'HOJE',
                        style: GemaTextStyles.caption.copyWith(
                          color: isDark
                              ? GemaColors.darkTextSub
                              : GemaColors.lightTextSub,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (ctx, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: MealListTile(meal: meals[i], isDark: isDark),
                ),
                childCount: meals.length,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        ),
      ),
    );
  }
}

/// Says when the target was passed, a case a plain "Restam 0" would hide.
String _remainingLabel(int target, int total, (int, int)? range) {
  if (total > target) return '${total - target} kcal acima da meta';
  if (range == null) return 'Restam ${target - total} kcal';
  final (min, max) = range;
  return 'Restam ${(target - max).clamp(0, target)} a ${target - min} kcal';
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.primary,
    required this.onPrimary,
    required this.primaryCont,
    required this.onPrimCont,
  });
  final Color primary;
  final Color onPrimary;
  final Color primaryCont;
  final Color onPrimCont;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => context.push('/capture'),
            icon: const Icon(Icons.camera_alt),
            label: const Text('Registrar refeição'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => _showQuickAdd(context),
                style: FilledButton.styleFrom(
                  backgroundColor: primaryCont,
                  foregroundColor: onPrimCont,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: const _ActionLabel(Icons.bolt_outlined, 'Digitar kcal'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => _showDescribe(context),
                style: FilledButton.styleFrom(
                  backgroundColor: primaryCont,
                  foregroundColor: onPrimCont,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: const _ActionLabel(Icons.edit_note, 'Descrever'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonal(
                onPressed: () => context.push('/barcode'),
                style: FilledButton.styleFrom(
                  backgroundColor: primaryCont,
                  foregroundColor: onPrimCont,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: const _ActionLabel(Icons.qr_code_scanner, 'Escanear'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showQuickAdd(BuildContext context) {
    showQuickAddSheet(context);
  }

  void _showDescribe(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const DescribeMealSheet(),
    );
  }
}

class _ActionLabel extends StatelessWidget {
  const _ActionLabel(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 20),
      const SizedBox(height: 4),
      Text(
        label,
        maxLines: 2,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );
}
