import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

typedef TabSpec = ({IconData icon, IconData selectedIcon, String label});

/// Bottom-navigation scaffold shared by the Invigilator and Exam Officer areas.
class RoleShell extends StatelessWidget {
  const RoleShell({super.key, required this.shell, required this.destinations});

  final StatefulNavigationShell shell;
  final List<TabSpec> destinations;

  static const List<TabSpec> invigilatorTabs = [
    (icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Home'),
    (icon: Icons.event_note_outlined, selectedIcon: Icons.event_note, label: 'Exams'),
  ];

  static const List<TabSpec> examOfficerTabs = [
    (icon: Icons.space_dashboard_outlined, selectedIcon: Icons.space_dashboard, label: 'Dashboard'),
    (icon: Icons.event_note_outlined, selectedIcon: Icons.event_note, label: 'Exams'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      ),
    );
  }
}
