import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/time/current_day_provider.dart';
import '../goals/providers/goal_provider.dart';
import '../home/widgets/calorie_ring.dart';
import '../home/widgets/macro_bars.dart';
import '../home/widgets/meal_list_tile.dart';
import '../meals/logic/meal_time.dart';
import '../meals/models/meal.dart';
import '../meals/providers/meal_provider.dart';
import '../meals/screens/describe_meal_sheet.dart';
import '../meals/widgets/quick_add_sheet.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  static const _dayCount = 30;

  late DateTime _selectedDay;
  late DateTime _lastToday;
  late List<DateTime> _days;
  late ScrollController _calendarScroll;

  List<DateTime> _buildDays(DateTime today) => List.generate(
    _dayCount,
    (i) => today.subtract(Duration(days: _dayCount - 1 - i)),
  );

  @override
  void initState() {
    super.initState();
    final today = ref.read(currentDayProvider);
    _lastToday = today;
    _selectedDay = today;
    _days = _buildDays(today);
    _calendarScroll = ScrollController();
    // Scroll to today after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToSelected());
  }

  @override
  void dispose() {
    _calendarScroll.dispose();
    super.dispose();
  }

  void _scrollToSelected() {
    if (!_calendarScroll.hasClients) return;
    final idx = _days.indexWhere((d) => d.isAtSameMomentAs(_selectedDay));
    if (idx < 0) return;
    const itemW = 56.0;
    final target =
        (idx * itemW) - (MediaQuery.of(context).size.width / 2) + itemW / 2;
    _calendarScroll.animateTo(
      target.clamp(0.0, _calendarScroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _addMeal() async {
    final choice = await showModalBottomSheet<(_AddBy, DateTime)>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddMealSheet(day: _selectedDay),
    );
    if (choice == null || !mounted) return;
    final (by, eatenAt) = choice;
    switch (by) {
      case _AddBy.kcal:
        await showQuickAddSheet(context, eatenAt: eatenAt);
      case _AddBy.describe:
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) =>
              DescribeMealSheet(eatenAt: eatenAt, returnTo: '/history'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(currentDayProvider);
    if (!today.isAtSameMomentAs(_lastToday)) {
      final wasOnToday = _selectedDay.isAtSameMomentAs(_lastToday);
      _lastToday = today;
      _days = _buildDays(today);
      if (wasOnToday) {
        _selectedDay = today;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scrollToSelected(),
        );
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mealsAsync = ref.watch(mealsForDayProvider(_selectedDay));
    final goalAsync = ref.watch(activeGoalProvider);

    final meals = mealsAsync.valueOrNull ?? [];
    final goal = goalAsync.valueOrNull;

    final totalKcal = meals.fold(0, (s, m) => s + m.kcalPoint);
    final totalProtein = meals.fold(0, (s, m) => s + m.proteinPoint);
    final totalCarb = meals.fold(0, (s, m) => s + m.carbPoint);
    final totalFat = meals.fold(0, (s, m) => s + m.fatPoint);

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
    final kcalPct = kcalTarget > 0 ? totalKcal / kcalTarget : 0.0;
    final remaining = kcalTarget - totalKcal;
    final mealCount = meals.where((m) => m.status != MealStatus.error).length;

    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final divider = isDark ? GemaColors.darkDivider : GemaColors.lightDivider;
    final surface = isDark ? GemaColors.darkSurface : GemaColors.lightSurface;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final onPrimary = isDark ? const Color(0xFF2A1800) : Colors.white;
    final outlineVar = isDark
        ? GemaColors.darkOutlineVar
        : GemaColors.lightOutlineVar;

    final isToday = _selectedDay.isAtSameMomentAs(today);
    final titleLabel = isToday
        ? 'Hoje'
        : DateFormat('EEEE, d MMM', 'pt_BR').format(_selectedDay);

    return Scaffold(
      appBar: AppBar(
        title: Text(titleLabel, style: Theme.of(context).textTheme.titleMedium),
      ),
      body: CustomScrollView(
        slivers: [
          // Mini calendar strip
          SliverToBoxAdapter(
            child: Container(
              color: surface,
              padding: const EdgeInsets.only(top: 4, bottom: 12),
              child: SizedBox(
                height: 64,
                child: ListView.builder(
                  controller: _calendarScroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _days.length,
                  itemBuilder: (_, i) {
                    final day = _days[i];
                    final selected = day.isAtSameMomentAs(_selectedDay);
                    final isT = day.isAtSameMomentAs(today);

                    return GestureDetector(
                      onTap: () {
                        setState(() => _selectedDay = day);
                        _scrollToSelected();
                      },
                      child: Container(
                        width: 44,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: selected ? primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: isT && !selected
                              ? Border.all(color: primary, width: 1.5)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              DateFormat(
                                'E',
                                'pt_BR',
                              ).format(day).substring(0, 3).toUpperCase(),
                              style: GemaTextStyles.micro.copyWith(
                                color: selected ? onPrimary : textSub,
                                letterSpacing: 0,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${day.day}',
                              style: GemaTextStyles.label.copyWith(
                                color: selected ? onPrimary : text,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // Day summary
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      // Same surface the ring paints its track and cuts for.
                      color: surface,
                      borderRadius: BorderRadius.circular(16),
                      border: isDark ? Border.all(color: outlineVar) : null,
                    ),
                    child: Row(
                      children: [
                        CalorieRing(
                          consumed: totalKcal,
                          target: kcalTarget,
                          pct: kcalPct.clamp(0, 1.2),
                          isDark: isDark,
                          size: 110,
                          pctMin: hasRange
                              ? (totalKcalMin / kcalTarget).clamp(0.0, 1.2)
                              : null,
                          pctMax: hasRange
                              ? (totalKcalMax / kcalTarget).clamp(0.0, 1.2)
                              : null,
                          rangeMin: hasRange ? totalKcalMin : null,
                          rangeMax: hasRange ? totalKcalMax : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: MacroBars(
                            protein: totalProtein,
                            proteinTarget: goal?.proteinTargetG ?? 130,
                            carb: totalCarb,
                            carbTarget: goal?.carbTargetG ?? 210,
                            fat: totalFat,
                            fatTarget: goal?.fatTargetG ?? 68,
                            isDark: isDark,
                            proteinMax: hasRange ? totalProteinMax : null,
                            carbMax: hasRange ? totalCarbMax : null,
                            fatMax: hasRange ? totalFatMax : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (mealCount > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            remaining < 0
                                ? '${-remaining} kcal acima da meta'
                                : isToday
                                ? 'Restam $remaining kcal'
                                : '$remaining kcal abaixo da meta',
                            style: GemaTextStyles.body.copyWith(color: textSub),
                          ),
                          Text(
                            mealCount == 1
                                ? '1 refeição'
                                : '$mealCount refeições',
                            style: GemaTextStyles.body.copyWith(color: textSub),
                          ),
                        ],
                      ),
                    ),
                  Divider(color: divider, height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _addMeal,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Adicionar refeição'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  if (meals.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        'Nenhuma refeição registrada.',
                        style: GemaTextStyles.body.copyWith(color: textSub),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Meal list
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (ctx, i) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: MealListTile(meal: meals[i], isDark: isDark),
              ),
              childCount: meals.length,
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }
}

enum _AddBy { describe, kcal }

/// Time on [day] plus how to record the meal. Pops both.
class _AddMealSheet extends ConsumerStatefulWidget {
  const _AddMealSheet({required this.day});

  final DateTime day;

  @override
  ConsumerState<_AddMealSheet> createState() => _AddMealSheetState();
}

class _AddMealSheetState extends ConsumerState<_AddMealSheet> {
  late DateTime _eatenAt = defaultMealTimeForDay(
    widget.day,
    ref.read(clockProvider)(),
  );
  String? _error;

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eatenAt),
      helpText: 'Horário da refeição',
      cancelText: 'Cancelar',
      confirmText: 'OK',
      hourLabelText: 'Hora',
      minuteLabelText: 'Minuto',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time == null || !mounted) return;
    final day = widget.day;
    final picked = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (isValidMealTime(picked, ref.read(clockProvider)())) {
        _eatenAt = picked;
        _error = null;
      } else {
        _error = 'Escolha um horário que já passou.';
      }
    });
  }

  void _choose(_AddBy by) => Navigator.of(context).pop((by, _eatenAt));

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final errorColor = isDark ? GemaColors.darkError : GemaColors.lightError;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Adicionar refeição',
              style: GemaTextStyles.headline.copyWith(color: text),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.schedule),
              title: Text(
                '${mealDayLabel(_eatenAt, ref.read(clockProvider)())}, '
                '${formatMealTime(_eatenAt)}',
                style: GemaTextStyles.dataMono.copyWith(
                  color: text,
                  fontSize: 15,
                ),
              ),
              subtitle: const Text('Toque para mudar a hora'),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: _pickTime,
            ),
            if (_error != null)
              Text(
                _error!,
                style: GemaTextStyles.label.copyWith(color: errorColor),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.edit_note_outlined),
              title: const Text('Descrever'),
              onTap: () => _choose(_AddBy.describe),
            ),
            ListTile(
              leading: const Icon(Icons.bolt_outlined),
              title: const Text('Digitar calorias'),
              onTap: () => _choose(_AddBy.kcal),
            ),
          ],
        ),
      ),
    );
  }
}
