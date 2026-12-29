import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/algorithms/body_fat_algorithms.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/current_day_provider.dart';
import '../providers/weight_provider.dart';
import 'log_weight_dialog.dart';

/// Day on which the card was dismissed. In memory only: a restart shows it
/// again, which is acceptable for a morning reminder.
final morningWeightDismissedProvider = StateProvider<DateTime?>((ref) => null);

/// Home prompt for the morning weigh-in (04:00–11:59, none logged today).
class MorningWeightCard extends ConsumerStatefulWidget {
  const MorningWeightCard({super.key});

  @override
  ConsumerState<MorningWeightCard> createState() => _MorningWeightCardState();
}

class _MorningWeightCardState extends ConsumerState<MorningWeightCard> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // currentDayProvider only notifies on a day change; a resume later the
    // same day must still re-evaluate the time window.
    _lifecycle = AppLifecycleListener(onResume: () => setState(() {}));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(currentDayProvider);
    final now = ref.watch(clockProvider)();
    final today = startOfLocalDay(now);
    final dismissed = ref.watch(morningWeightDismissedProvider);
    final entries = ref.watch(weightHistoryProvider).valueOrNull;

    if (now.hour < 4 ||
        now.hour >= 12 ||
        dismissed == today ||
        entries == null ||
        entries.any((e) => e.measuredOn == today)) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? GemaColors.darkText : GemaColors.lightText;
    final textSub = isDark ? GemaColors.darkTextSub : GemaColors.lightTextSub;

    var last = 'Nenhuma pesagem registrada ainda.';
    if (entries.isNotEmpty) {
      final days = (today.difference(entries.last.measuredOn).inHours / 24)
          .round();
      last =
          'Último: ${formatDecimalPtBr(entries.last.weightKg)} kg · '
          '${days == 1 ? 'ontem' : 'há $days dias'}';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Peso de hoje',
                style: GemaTextStyles.title.copyWith(color: text),
              ),
              Text(last, style: GemaTextStyles.body.copyWith(color: textSub)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: textSub,
                    ),
                    onPressed: () =>
                        ref
                                .read(morningWeightDismissedProvider.notifier)
                                .state =
                            today,
                    child: const Text('Agora não'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => showDialog<bool>(
                      context: context,
                      builder: (_) => const LogWeightDialog(),
                    ),
                    child: const Text('Registrar'),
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
