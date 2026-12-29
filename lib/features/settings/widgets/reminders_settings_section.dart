import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/models/meal_plan.dart';
import '../../plan/providers/plan_provider.dart';
import '../../reminders/logic/reminder_scheduler_logic.dart';
import '../../reminders/models/reminder_settings.dart';
import '../../reminders/providers/reminder_provider.dart';
import '../../reminders/widgets/slot_time_control.dart';
import '../../water/widgets/water_amount_dialog.dart';

class RemindersSettingsSection extends ConsumerStatefulWidget {
  const RemindersSettingsSection({
    super.key,
    required this.surfaceVar,
    required this.textSub,
    required this.primary,
  });

  final Color surfaceVar;
  final Color textSub;
  final Color primary;

  @override
  ConsumerState<RemindersSettingsSection> createState() =>
      _RemindersSettingsSectionState();
}

class _RemindersSettingsSectionState
    extends ConsumerState<RemindersSettingsSection> {
  bool _permissionDenied = false;
  bool _busy = false;

  Future<void> _togglePlanMaster(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final applied = await ref
          .read(reminderSettingsNotifierProvider.notifier)
          .setPlanMasterEnabled(value);
      if (!mounted) return;
      setState(() => _permissionDenied = value && !applied);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleWater(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final applied = await ref
          .read(reminderSettingsNotifierProvider.notifier)
          .setWaterEnabled(value);
      if (!mounted) return;
      setState(() => _permissionDenied = value && !applied);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickWaterTime({
    required WaterReminderSetting current,
    required bool isStart,
  }) async {
    final initial = TimeOfDay(
      hour: isStart ? current.startHour : current.endHour,
      minute: isStart ? current.startMinute : current.endMinute,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;

    final startHour = isStart ? picked.hour : current.startHour;
    final startMinute = isStart ? picked.minute : current.startMinute;
    final endHour = isStart ? current.endHour : picked.hour;
    final endMinute = isStart ? current.endMinute : picked.minute;

    final startTotal = startHour * 60 + startMinute;
    final endTotal = endHour * 60 + endMinute;
    if (endTotal < startTotal) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            'O horário final deve ser igual ou posterior ao horário inicial.',
          ),
        ),
      );
      return;
    }

    await ref
        .read(reminderSettingsNotifierProvider.notifier)
        .setWaterWindow(
          startHour: startHour,
          startMinute: startMinute,
          endHour: endHour,
          endMinute: endMinute,
        );
  }

  Future<void> _editGoal(int current) async {
    final ml = await showMlDialog(
      context,
      title: 'Meta de água por dia',
      min: minWaterDailyGoalMl,
      max: maxWaterDailyGoalMl,
      initial: current,
    );
    if (ml == null || !mounted) return;
    await ref
        .read(reminderSettingsNotifierProvider.notifier)
        .setWaterDailyGoalMl(ml);
  }

  Future<void> _editBottle(int? current) async {
    final ml = await showBottleSizeDialog(context, current);
    if (ml == null || !mounted) return;
    await ref
        .read(reminderSettingsNotifierProvider.notifier)
        .setWaterBottleMl(ml);
  }

  Future<void> _pickWakeTime(int current) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: 'Aviso ao acordar',
    );
    if (picked == null || !mounted) return;
    await ref
        .read(reminderSettingsNotifierProvider.notifier)
        .setWaterWakeMinutes(picked.hour * 60 + picked.minute);
  }

  String _formatTime(int hour, int minute) {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _intervalLabel(int minutes) => '${minutes ~/ 60}h';

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final divider = isDark
        ? GemaColors.darkOutlineVar
        : GemaColors.lightOutlineVar;
    final errCont = isDark
        ? GemaColors.darkErrorCont
        : GemaColors.lightErrorCont;
    final onErrCont = isDark
        ? GemaColors.darkOnErrCont
        : GemaColors.lightOnErrCont;

    final activePlan = ref.watch(activePlanDocProvider);
    final planConfig =
        ref.watch(planReminderConfigProvider).valueOrNull ??
        PlanReminderConfig.empty;
    final waterSetting =
        ref.watch(waterReminderSettingProvider).valueOrNull ??
        WaterReminderSetting();

    final notifier = ref.read(reminderSettingsNotifierProvider.notifier);
    final guideline = activePlan == null
        ? WaterGuideline.none
        : parseWaterGuideline(activePlan.guidelines);
    // Meal mode needs a plan; without one the schedule uses the interval.
    final mealMode = waterSetting.beforeMeals && activePlan != null;
    final bottleMl = waterSetting.bottleMl;
    final mealMl = waterSetting.mealMl ?? defaultWaterMealMl;
    final wake = waterSetting.wakeMinutes;
    final subStyle = GemaTextStyles.micro.copyWith(
      color: widget.textSub,
      letterSpacing: 0,
    );
    Widget choice(
      String key,
      String label,
      bool selected,
      VoidCallback onTap,
    ) => ChoiceChip(
      key: Key(key),
      label: Text(label),
      selected: selected,
      selectedColor: Theme.of(context).colorScheme.primary,
      checkmarkColor: Theme.of(context).colorScheme.onPrimary,
      labelStyle: _chipLabel(context),
      onSelected: (_) => onTap(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_permissionDenied) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: errCont,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.notifications_off_outlined,
                  color: onErrCont,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Permissão de notificações negada. Para ativar os lembretes, abra Configurações do Android → Apps → gema → Notificações e permita o envio.',
                    style: GemaTextStyles.body.copyWith(
                      color: onErrCont,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // ── Block 1: Meal plan reminders ─────────────────────────────────────
        _PlanRemindersCard(
          activePlan: activePlan,
          config: planConfig,
          surfaceVar: widget.surfaceVar,
          textSub: widget.textSub,
          primary: widget.primary,
          divider: divider,
          busy: _busy,
          onMasterChanged: _togglePlanMaster,
          onLeadsChanged: notifier.setPlanLeadMinutesList,
          onSlotChanged: (slotId, enabled) => ref
              .read(reminderSettingsNotifierProvider.notifier)
              .setSlotEnabled(slotId, enabled),
        ),
        const SizedBox(height: 12),

        // ── Block 2: Water reminders ─────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: widget.surfaceVar,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('💧', style: TextStyle(fontSize: 20)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Lembretes de água',
                          style: GemaTextStyles.label,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Para de avisar ao atingir ${formatMlPtBr(waterSetting.dailyGoalMl)} no dia',
                          style: GemaTextStyles.micro.copyWith(
                            color: widget.textSub,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const Key('water-reminders-switch'),
                    value: waterSetting.enabled,
                    activeThumbColor: widget.primary,
                    onChanged: _busy ? null : _toggleWater,
                  ),
                ],
              ),
              _ValueRow(
                key: const Key('water-goal'),
                label: 'Meta por dia',
                value: formatMlPtBr(waterSetting.dailyGoalMl),
                onTap: () => _editGoal(waterSetting.dailyGoalMl),
              ),
              _ValueRow(
                key: const Key('water-bottle'),
                label: 'Garrafa',
                value: bottleMl == null ? 'Definir' : formatMlPtBr(bottleMl),
                onTap: () => _editBottle(bottleMl),
              ),
              if (waterSetting.enabled) ...[
                Divider(height: 20, color: divider),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<bool>(
                    key: const Key('water-mode'),
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: true,
                        label: Text(
                          'Antes das refeições',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      ButtonSegment(
                        value: false,
                        label: Text(
                          'Intervalo fixo',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                    selected: {waterSetting.beforeMeals},
                    onSelectionChanged: (v) =>
                        notifier.setWaterBeforeMeals(v.first),
                  ),
                ),
                const SizedBox(height: 10),
                if (guideline.mealMl != null) ...[
                  Text(
                    'Seu plano pede ${formatMlPtBr(guideline.mealMl!)}, '
                    '${guideline.mealLeadMinutes ?? defaultWaterMealLeadMinutes}'
                    ' min antes de cada refeição',
                    style: subStyle,
                  ),
                  const SizedBox(height: 10),
                ],
                if (waterSetting.beforeMeals && activePlan == null) ...[
                  Text(
                    'Sem plano ativo, os avisos seguem o intervalo fixo.',
                    style: subStyle,
                  ),
                  const SizedBox(height: 10),
                ],
                if (mealMode) ...[
                  Text('Antecedência', style: subStyle),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final minutes in allowedWaterMealLeadMinutes)
                        choice(
                          'water-lead-$minutes',
                          formatLeadMinutes(minutes),
                          (waterSetting.mealLeadMinutes ??
                                  defaultWaterMealLeadMinutes) ==
                              minutes,
                          () => notifier.setWaterMealLeadMinutes(minutes),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                Text('Quantidade por aviso', style: subStyle),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final ml in allowedWaterMealMl)
                      if (ml != bottleMl)
                        choice(
                          'water-ml-$ml',
                          '$ml ml',
                          mealMl == ml,
                          () => notifier.setWaterMealMl(ml),
                        ),
                    if (bottleMl != null)
                      choice(
                        'water-ml-bottle',
                        formatWaterAmount(bottleMl, bottleMl),
                        mealMl == bottleMl,
                        () => notifier.setWaterMealMl(bottleMl),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Ao acordar', style: GemaTextStyles.body),
                    ),
                    Switch(
                      key: const Key('water-wake-switch'),
                      value: wake != null,
                      activeThumbColor: widget.primary,
                      onChanged: (on) =>
                          notifier.setWaterWakeMinutes(on ? 7 * 60 : null),
                    ),
                  ],
                ),
                if (wake != null)
                  _ValueRow(
                    key: const Key('water-wake-time'),
                    label: 'Horário',
                    value: _formatTime(wake ~/ 60, wake % 60),
                    onTap: () => _pickWakeTime(wake),
                  ),
                if (!mealMode) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Intervalo',
                    style: GemaTextStyles.micro.copyWith(
                      color: widget.textSub,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final minutes in allowedWaterReminderIntervals)
                        ChoiceChip(
                          key: Key('water-interval-$minutes'),
                          label: Text(_intervalLabel(minutes)),
                          selected: waterSetting.intervalMinutes == minutes,
                          selectedColor: Theme.of(context).colorScheme.primary,
                          checkmarkColor: Theme.of(
                            context,
                          ).colorScheme.onPrimary,
                          labelStyle: _chipLabel(context),
                          onSelected: (_) => ref
                              .read(reminderSettingsNotifierProvider.notifier)
                              .setWaterIntervalMinutes(minutes),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Janela ativa',
                    style: GemaTextStyles.micro.copyWith(
                      color: widget.textSub,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _TimeWindowButton(
                          key: const Key('water-window-start'),
                          label: 'Início',
                          timeText: _formatTime(
                            waterSetting.startHour,
                            waterSetting.startMinute,
                          ),
                          enabled: waterSetting.enabled,
                          primary: widget.primary,
                          textSub: widget.textSub,
                          divider: divider,
                          onTap: () => _pickWaterTime(
                            current: waterSetting,
                            isStart: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TimeWindowButton(
                          key: const Key('water-window-end'),
                          label: 'Fim',
                          timeText: _formatTime(
                            waterSetting.endHour,
                            waterSetting.endMinute,
                          ),
                          enabled: waterSetting.enabled,
                          primary: widget.primary,
                          textSub: widget.textSub,
                          divider: divider,
                          onTap: () => _pickWaterTime(
                            current: waterSetting,
                            isStart: false,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PlanRemindersCard extends StatelessWidget {
  const _PlanRemindersCard({
    required this.activePlan,
    required this.config,
    required this.surfaceVar,
    required this.textSub,
    required this.primary,
    required this.divider,
    required this.busy,
    required this.onMasterChanged,
    required this.onLeadsChanged,
    required this.onSlotChanged,
  });

  final PlanDoc? activePlan;
  final PlanReminderConfig config;
  final Color surfaceVar;
  final Color textSub;
  final Color primary;
  final Color divider;
  final bool busy;
  final ValueChanged<bool> onMasterChanged;
  final ValueChanged<List<int>> onLeadsChanged;
  final void Function(String slotId, bool enabled) onSlotChanged;

  @override
  Widget build(BuildContext context) {
    final plan = activePlan;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaceVar,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🔔', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Refeições do plano',
                      style: GemaTextStyles.label,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Avisos nos horários do plano alimentar',
                      style: GemaTextStyles.micro.copyWith(
                        color: textSub,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('plan-reminders-master-switch'),
                value: config.masterEnabled,
                activeThumbColor: primary,
                onChanged: (busy || plan == null) ? null : onMasterChanged,
              ),
            ],
          ),
          if (plan == null) ...[
            Divider(height: 20, color: divider),
            Text(
              'Importe um plano alimentar acima para ativar e escolher lembretes por refeição.',
              style: GemaTextStyles.body.copyWith(color: textSub, fontSize: 13),
            ),
          ] else ...[
            Divider(height: 20, color: divider),
            if (config.masterEnabled) ...[
              Text(
                'Antecedência (escolha uma ou mais)',
                style: GemaTextStyles.micro.copyWith(
                  color: textSub,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final minutes in allowedPlanReminderLeadMinutes)
                    FilterChip(
                      key: Key('plan-lead-$minutes'),
                      label: Text(
                        minutes == 0
                            ? 'Na hora'
                            : '${formatLeadMinutes(minutes)} antes',
                      ),
                      selected: config.leads.contains(minutes),
                      selectedColor: Theme.of(context).colorScheme.primary,
                      checkmarkColor: Theme.of(context).colorScheme.onPrimary,
                      labelStyle: _chipLabel(context),
                      // An empty list is ignored: one lead is the minimum.
                      onSelected: (on) => onLeadsChanged([
                        for (final lead in config.leads)
                          if (lead != minutes) lead,
                        if (on) minutes,
                      ]),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'Refeições',
              style: GemaTextStyles.micro.copyWith(
                color: textSub,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 4),
            for (final slot in plan.slots)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Text(slot.emoji, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(slot.label, style: GemaTextStyles.body),
                          SlotTimeControl(slotId: slot.id),
                        ],
                      ),
                    ),
                    if (config.masterEnabled)
                      Switch(
                        key: Key('plan-slot-switch-${slot.id}'),
                        value: config.isSlotEnabled(slot.id),
                        activeThumbColor: primary,
                        onChanged: (v) => onSlotChanged(slot.id, v),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// A selected chip is filled with the primary color, so its label inverts.
TextStyle _chipLabel(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return GemaTextStyles.label.copyWith(
    color: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? scheme.onPrimary
          : scheme.onSurface,
    ),
  );
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(child: Text(label, style: GemaTextStyles.body)),
            const SizedBox(width: 8),
            Text(
              value,
              style: GemaTextStyles.dataMono.copyWith(color: primary),
            ),
            Icon(Icons.chevron_right, size: 20, color: primary),
          ],
        ),
      ),
    );
  }
}

class _TimeWindowButton extends StatelessWidget {
  const _TimeWindowButton({
    super.key,
    required this.label,
    required this.timeText,
    required this.enabled,
    required this.primary,
    required this.textSub,
    required this.divider,
    required this.onTap,
  });

  final String label;
  final String timeText;
  final bool enabled;
  final Color primary;
  final Color textSub;
  final Color divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: Opacity(
        opacity: enabled ? 1.0 : 0.5,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: divider),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: GemaTextStyles.micro.copyWith(
                    color: textSub,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                timeText,
                style: GemaTextStyles.dataMono.copyWith(
                  color: enabled ? primary : textSub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
