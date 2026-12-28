import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_day_provider.g.dart';

DateTime startOfLocalDay(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

/// Injectable clock for deterministic tests; defaults to `DateTime.now`.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Emits the current local calendar day (00:00:00), automatically rolls over
/// at local midnight, and revalidates whenever the app resumes.
@riverpod
class CurrentDay extends _$CurrentDay {
  Timer? _midnightTimer;
  AppLifecycleListener? _lifecycleListener;

  @override
  DateTime build() {
    final now = ref.watch(clockProvider)();
    final today = startOfLocalDay(now);

    _scheduleMidnightRollover(now);
    _attachLifecycleListener();

    ref.onDispose(() {
      _midnightTimer?.cancel();
      _midnightTimer = null;
      _lifecycleListener?.dispose();
      _lifecycleListener = null;
    });

    return today;
  }

  void revalidate() {
    final now = ref.read(clockProvider)();
    final today = startOfLocalDay(now);
    if (today != state) {
      state = today;
    }
    _scheduleMidnightRollover(now);
  }

  void _scheduleMidnightRollover(DateTime now) {
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay =
        nextMidnight.difference(now) + const Duration(milliseconds: 50);
    _midnightTimer = Timer(delay, revalidate);
  }

  void _attachLifecycleListener() {
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    try {
      WidgetsBinding.instance;
      _lifecycleListener = AppLifecycleListener(onResume: revalidate);
    } catch (_) {
      // Headless unit tests without WidgetsFlutterBinding skip lifecycle hooks.
    }
  }
}
