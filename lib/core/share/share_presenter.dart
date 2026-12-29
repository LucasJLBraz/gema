import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/meals/screens/describe_meal_sheet.dart';
import 'share_intake.dart';

/// Opens shared content over the current screen once onboarding is done, one
/// item at a time. Pushes instead of redirecting, so whatever is open (a
/// context sheet included) stays underneath. Returns a detach callback.
VoidCallback presentSharedContent({
  required GoRouter router,
  required ShareIntake intake,
  required Future<bool> Function() isOnboarded,
}) {
  var attached = true;
  var busy = false;
  // An image route was pushed and has not landed yet. A second push now would
  // be based on the old stack and drop the first.
  var pushing = false;

  late final void Function() scheduleDelivery;

  Future<void> deliver() async {
    if (!attached || busy || pushing || !intake.hasPending) return;
    busy = true;
    try {
      if (!await isOnboarded() || !attached) return;
      final delegate = router.routerDelegate;
      final config = delegate.currentConfiguration;
      final context = delegate.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;
      if (config.isEmpty || config.uri.path.startsWith('/onboarding')) return;

      switch (intake.consume()) {
        case SharedImage(:final path):
          pushing = true;
          unawaited(router.push<void>('/capture', extra: path));
        case SharedText(:final text):
          unawaited(
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              builder: (_) => DescribeMealSheet(initialText: text),
            ),
          );
          scheduleDelivery();
        case SharedImageError():
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text(sharedImageErrorMessage)),
          );
          scheduleDelivery();
        case null:
          break;
      }
    } finally {
      busy = false;
    }
  }

  scheduleDelivery = () {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => deliver())
      ..ensureVisualUpdate();
  };
  void onRouteChanged() {
    pushing = false;
    scheduleDelivery();
  }

  intake.addListener(scheduleDelivery);
  router.routerDelegate.addListener(onRouteChanged);
  scheduleDelivery();

  return () {
    attached = false;
    intake.removeListener(scheduleDelivery);
    router.routerDelegate.removeListener(onRouteChanged);
  };
}
