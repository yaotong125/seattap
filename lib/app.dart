import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';

class SeatTapApp extends ConsumerWidget {
  const SeatTapApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep the in-app notification & chat audio cue watcher alive app-wide.
    ref.watch(inAppNotificationSoundWatcherProvider);

    return MaterialApp.router(
      title: 'SeatTap',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
