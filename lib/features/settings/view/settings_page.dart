import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../viewmodel/settings_viewmodel.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You\'ll need to sign in again to access your exams.',
      cancelLabel: 'Cancel',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    // The router sends the user to Sign In once the session clears.
    if (confirmed) await ref.read(settingsViewModelProvider.notifier).signOut();
  }

  void _showNoPasswordInfo(BuildContext context) {
    final t = Theme.of(context).textTheme;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.dialog),
          side: const BorderSide(color: AppColors.divider),
        ),
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('No password set', style: t.titleLarge?.copyWith(color: AppColors.ink)),
              const SizedBox(height: Gap.sm),
              Text(
                'This account currently signs in with Google only. To set a password, sign out '
                'and use "Forgot password?" on the sign-in screen.',
                style: t.bodyMedium?.copyWith(color: AppColors.gray, height: 1.5),
              ),
              const SizedBox(height: Gap.xl),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(settingsViewModelProvider);
    final vm = ref.read(settingsViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ReadableContent(
          child: ListView(
            children: [
              const _GroupLabel('Preferences'),
              SwitchListTile(
                secondary: const Icon(Icons.volume_up_outlined),
                title: const Text('Sound effects'),
                subtitle: const Text(
                  'Audio cues for scans, alerts, and chat',
                ),
                activeThumbColor: AppColors.action,
                value: state.soundEffectsEnabled,
                onChanged: vm.setSoundEffectsEnabled,
              ),
              if (state.isInvigilator)
                SwitchListTile(
                  key: const ValueKey('settings-random-seat-switch'),
                  secondary: const Icon(Icons.shuffle_rounded),
                  title: const Text('Random seat assignment'),
                  subtitle: const Text(
                    'Randomize seats; off uses manual plan',
                  ),
                  activeThumbColor: AppColors.action,
                  value: state.randomSeatAssignmentEnabled,
                  onChanged: vm.setRandomSeatAssignmentEnabled,
                ),
              const Divider(indent: Gap.xl, endIndent: Gap.xl),
              const _GroupLabel('Security'),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right, color: AppColors.grayTertiary),
                onTap: () => state.hasPassword
                    ? context.push(Routes.changePassword)
                    : _showNoPasswordInfo(context),
              ),
              const Divider(indent: Gap.xl, endIndent: Gap.xl),
              const _GroupLabel('Account'),
              ListTile(
                leading: const Icon(Icons.logout, color: AppColors.error),
                title: const Text('Sign out', style: TextStyle(color: AppColors.error)),
                onTap: () => _confirmSignOut(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.sm),
      child: SectionLabel(text),
    );
  }
}
