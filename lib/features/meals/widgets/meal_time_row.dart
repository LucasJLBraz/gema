import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../logic/meal_time.dart';
import '../providers/meal_provider.dart';

/// How far back the day picker goes: the 30 days the history shows.
const _pickableDays = 30;

/// "Comi às 13:05 · hoje". Tapping it picks a day and a time and stores them
/// on the meal, so Home, history, plan and reminders follow.
class MealTimeRow extends ConsumerStatefulWidget {
  const MealTimeRow({
    super.key,
    required this.mealId,
    required this.capturedAt,
    this.onChanged,
  });

  final int mealId;
  final DateTime capturedAt;

  /// For parents that hold a [capturedAt] snapshot instead of a stream.
  final ValueChanged<DateTime>? onChanged;

  @override
  ConsumerState<MealTimeRow> createState() => _MealTimeRowState();
}

class _MealTimeRowState extends ConsumerState<MealTimeRow> {
  String? _error;

  Future<void> _edit() async {
    final now = ref.read(clockProvider)();
    final today = DateTime(now.year, now.month, now.day);
    final first = today.subtract(const Duration(days: _pickableDays - 1));
    final current = widget.capturedAt;
    final currentDay = DateTime(current.year, current.month, current.day);

    final day = await showDatePicker(
      context: context,
      initialDate: currentDay.isBefore(first)
          ? first
          : (currentDay.isAfter(today) ? today : currentDay),
      firstDate: first,
      lastDate: today,
      helpText: 'Dia da refeição',
      cancelText: 'Cancelar',
      confirmText: 'Continuar',
    );
    if (day == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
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

    final picked = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    // Read again: the pickers may have stayed open for a while.
    if (!isValidMealTime(picked, ref.read(clockProvider)())) {
      setState(() => _error = 'Escolha um horário que já passou.');
      return;
    }
    final saved = await ref
        .read(mealQueueNotifierProvider.notifier)
        .updateCapturedAt(widget.mealId, picked);
    if (!mounted) return;
    if (saved) widget.onChanged?.call(picked);
    setState(() => _error = saved ? null : 'Não foi possível mudar o horário.');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;
    final surfaceVar = isDark
        ? GemaColors.darkSurfaceVar
        : GemaColors.lightSurfaceVar;
    final primary = isDark ? GemaColors.darkPrimary : GemaColors.lightPrimary;
    final errorColor = isDark ? GemaColors.darkError : GemaColors.lightError;

    final now = ref.watch(clockProvider)();
    final eaten = widget.capturedAt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          hint: 'Toque para mudar o dia e a hora',
          child: Material(
            color: surfaceVar,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _edit,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.schedule, size: 18, color: primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            style: GemaTextStyles.body.copyWith(color: text),
                            children: [
                              const TextSpan(text: 'Comi às '),
                              TextSpan(
                                text: formatMealTime(eaten),
                                style: GemaTextStyles.dataMono.copyWith(
                                  color: text,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              TextSpan(text: ' · ${mealDayLabel(eaten, now)}'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.edit_outlined, size: 16, color: textSub),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(
            _error!,
            style: GemaTextStyles.label.copyWith(color: errorColor),
          ),
        ],
      ],
    );
  }
}
