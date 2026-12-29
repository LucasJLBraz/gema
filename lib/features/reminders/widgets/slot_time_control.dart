import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../plan/providers/plan_provider.dart';
import '../providers/reminder_provider.dart';

/// Tappable time of a meal. With a time of the user's own it also shows the
/// planned one and the way back to it.
class SlotTimeControl extends ConsumerWidget {
  const SlotTimeControl({super.key, required this.slotId, this.prefix = ''});

  final String slotId;
  final String prefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slot = ref.watch(activePlanDocProvider)?.slotById(slotId);
    final planned = ref.watch(activePlanBaseDocProvider)?.slotById(slotId);
    if (slot == null || planned == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final style = TextButton.styleFrom(
      foregroundColor: primary,
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      alignment: Alignment.centerLeft,
    );

    Future<void> save(int? minutes) => ref
        .read(reminderSettingsNotifierProvider.notifier)
        .setSlotTime(slotId, minutes);

    Future<void> pick() async {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: slot.hour, minute: slot.minute),
        helpText: 'Horário de ${slot.label}',
      );
      if (picked == null || !context.mounted) return;
      final minutes = picked.hour * 60 + picked.minute;
      await save(minutes == planned.timeMinutes ? null : minutes);
    }

    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          key: Key('slot-time-$slotId'),
          onPressed: pick,
          style: style,
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: Text(
            '$prefix${slot.time}',
            style: GemaTextStyles.dataMono.copyWith(color: primary),
          ),
        ),
        if (slot.timeMinutes != planned.timeMinutes)
          Tooltip(
            message: 'Voltar ao horário do plano',
            child: TextButton(
              key: Key('slot-time-reset-$slotId'),
              onPressed: () => save(null),
              style: style.copyWith(
                foregroundColor: WidgetStatePropertyAll(textSub),
              ),
              child: Text('Voltar às ${planned.time}'),
            ),
          ),
      ],
    );
  }
}
