import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/common_widgets.dart';
import '../viewmodel/notifications_viewmodel.dart';

/// Sprint 1 placeholder — reachable from the bell icon on both home screens.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(notificationsViewModelProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: state.items.isEmpty
          ? const Center(
              child: EmptyState(
                icon: Icons.notifications_none_rounded,
                title: 'You\'re all caught up',
                message: 'Schedule and venue updates will appear here.',
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
