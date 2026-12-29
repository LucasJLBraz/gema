import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/background/background_tasks.dart';
import 'core/db/database.dart';
import 'core/l10n/pt_br_localizations.dart';
import 'core/notifications/notification_service.dart';
import 'core/router/app_router.dart';
import 'core/share/share_intake.dart';
import 'core/theme/app_theme.dart';
import 'features/meals/services/queue_processor.dart';
import 'features/reminders/providers/reminder_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDatabase();
  await initializeDateFormatting('pt_BR');
  await NotificationService.instance.init();
  await NotificationService.instance.syncAllRemindersSafe();
  await registerBackgroundTasks();
  QueueProcessor.instance.start();
  unawaited(ShareIntake.instance.init());
  runApp(const ProviderScope(child: GemaApp()));
}

class GemaApp extends ConsumerStatefulWidget {
  const GemaApp({super.key});

  @override
  ConsumerState<GemaApp> createState() => _GemaAppState();
}

class _GemaAppState extends ConsumerState<GemaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(notificationServiceProvider).syncAllRemindersSafe());
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    ref.watch(sharePresenterProvider);

    return MaterialApp.router(
      title: 'gema',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(dark: false),
      darkTheme: buildTheme(dark: true),
      themeMode: ThemeMode.system,
      locale: gemaLocale,
      supportedLocales: const [gemaLocale],
      localizationsDelegates: gemaLocalizationsDelegates,
      routerConfig: router,
    );
  }
}
