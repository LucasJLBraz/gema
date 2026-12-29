import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/analytics/analytics_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/meals/screens/capture_screen.dart';
import '../../features/meals/screens/confirm_meal_screen.dart';
import '../../features/onboarding/screens/onboarding_guard.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/plan/screens/plan_screen.dart';
import '../../features/products/screens/barcode_screen.dart';
import '../../features/reminders/providers/reminder_provider.dart';
import '../../features/settings/settings_screen.dart';
import '../share/share_intake.dart';
import '../share/share_presenter.dart';
import '../shell/main_shell.dart';

part 'app_router.g.dart';

DateTime? _parseEatenAt(String? rawMs) {
  if (rawMs == null || rawMs.isEmpty) return null;
  final ms = int.tryParse(rawMs);
  if (ms == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(ms);
}

@riverpod
GoRouter router(Ref ref) {
  final notificationService = ref.watch(notificationServiceProvider);
  final goRouter = GoRouter(
    initialLocation: '/home',
    refreshListenable: notificationService.routeListenable,
    redirect: (context, state) async {
      final guard = ref.read(onboardingGuardProvider);
      final done = await guard.isComplete();
      if (!done && !state.matchedLocation.startsWith('/onboarding')) {
        return '/onboarding';
      }
      if (done) {
        final pending = notificationService.consumePendingRoute();
        if (pending != null && pending != state.uri.toString()) {
          return pending;
        }
      }
      return null;
    },
    routes: [
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      ShellRoute(
        builder: (_, _, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, state) {
              final qp = state.uri.queryParameters;
              return HomeScreen(
                drank: qp['drank'] ?? qp['bottle'],
                drankOn: qp['on'],
              );
            },
          ),
          GoRoute(
            path: '/plan',
            builder: (_, state) => PlanScreen(
              initialSlotId: state.uri.queryParameters['slot'],
              ateOn: state.uri.queryParameters['ate'],
            ),
          ),
          GoRoute(path: '/history', builder: (_, _) => const HistoryScreen()),
          GoRoute(
            path: '/analytics',
            builder: (_, _) => const AnalyticsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/capture',
        builder: (_, state) {
          final qp = state.uri.queryParameters;
          return CaptureScreen(
            planRef: qp['planRef'],
            planSlotId: qp['planSlotId'],
            judgePlan: qp['judge'] == '1',
            eatenAt: _parseEatenAt(qp['eatenAtMs']),
            returnTo: qp['returnTo'],
            sharedPath: state.extra is String ? state.extra! as String : null,
          );
        },
      ),
      GoRoute(
        path: '/confirm',
        builder: (_, state) {
          final qp = state.uri.queryParameters;
          final mealId = int.parse(qp['mealId'] ?? '0');
          return ConfirmMealScreen(
            mealId: mealId,
            returnTo: qp['returnTo'],
            keepOnExit: qp['keep'] == '1',
          );
        },
      ),
      GoRoute(
        path: '/barcode',
        builder: (_, state) {
          final qp = state.uri.queryParameters;
          return BarcodeScreen(
            planRef: qp['planRef'],
            planSlotId: qp['planSlotId'],
            eatenAt: _parseEatenAt(qp['eatenAtMs']),
            returnTo: qp['returnTo'],
          );
        },
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
    ],
  );
  ref.onDispose(goRouter.dispose);
  return goRouter;
}

/// Keeps shared content flowing into the current router.
final sharePresenterProvider = Provider.autoDispose<void>((ref) {
  ref.onDispose(
    presentSharedContent(
      router: ref.watch(routerProvider),
      intake: ref.watch(shareIntakeProvider),
      isOnboarded: () => ref.read(onboardingGuardProvider).isComplete(),
    ),
  );
});
