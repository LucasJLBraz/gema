import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/models/meal_plan.dart';
import '../../plan/providers/plan_provider.dart';
import '../../reminders/logic/reminder_scheduler_logic.dart';
import '../../reminders/models/reminder_settings.dart';
import '../../reminders/providers/reminder_provider.dart';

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
          onLeadSelected: (minutes) => ref
              .read(reminderSettingsNotifierProvider.notifier)
              .setPlanLeadMinutes(minutes),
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
              if (waterSetting.enabled) ...[
                Divider(height: 20, color: divider),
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
                        selectedColor: widget.primary.withValues(alpha: 0.2),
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
    required this.onLeadSelected,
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
  final ValueChanged<int> onLeadSelected;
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
          ] else if (config.masterEnabled) ...[
            Divider(height: 20, color: divider),
            Text(
              'Antecedência',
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
                  ChoiceChip(
                    key: Key('plan-lead-$minutes'),
                    label: Text(
                      minutes == 0 ? 'Na hora' : '$minutes min antes',
                    ),
                    selected: config.leadMinutes == minutes,
                    selectedColor: primary.withValues(alpha: 0.2),
                    onSelected: (_) => onLeadSelected(minutes),
                  ),
              ],
            ),
            const SizedBox(height: 12),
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
