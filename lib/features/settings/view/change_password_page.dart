import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/form_widgets.dart';
import '../../../core/widgets/status_view.dart';
import '../viewmodel/change_password_viewmodel.dart';

/// "Enter Current Password → Is Valid? → Create New Password → Password Update Successful".
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final vm = ref.read(changePasswordViewModelProvider.notifier);
    if (ref.read(changePasswordViewModelProvider).isCurrentStep) {
      await vm.submitCurrentPassword(_current.text);
    } else {
      final updated = await vm.submitNewPassword(_new.text);
      if (updated && mounted) context.pushReplacement(Routes.passwordUpdated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final state = ref.watch(changePasswordViewModelProvider);
    final isCurrent = state.isCurrentStep;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Change Password'),
      ),
      body: SafeArea(
        child: ReadableContent(
          child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(Gap.xl),
            children: [
              _StepProgressBar(progress: isCurrent ? 0.5 : 1.0),
              const SizedBox(height: Gap.xl),
              Text(isCurrent ? 'Enter current password' : 'Create new password',
                  style: t.headlineSmall),
              const SizedBox(height: Gap.sm),
              Text(
                isCurrent
                    ? 'For your security, confirm your current password first.'
                    : 'Use at least 8 characters with a mix of letters and numbers.',
                style: t.bodyMedium?.copyWith(color: AppColors.gray),
              ),
              const SizedBox(height: Gap.xxl),
              if (isCurrent)
                LabeledField(
                  key: const ValueKey('current'),
                  label: 'Current password',
                  controller: _current,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  validator: (v) => Validators.required(v, 'Current password'),
                  errorText: state.error,
                  onChanged: (_) =>
                      ref.read(changePasswordViewModelProvider.notifier).clearError(),
                  onSubmitted: (_) => _submit(),
                )
              else ...[
                LabeledField(
                  key: const ValueKey('new'),
                  label: 'New password',
                  controller: _new,
                  obscure: true,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) {
                    final base = Validators.newPassword(v);
                    if (base != null) return base;
                    if (v == _current.text) return 'Choose a password you haven\'t used here';
                    return null;
                  },
                  errorText: state.error,
                ),
                const SizedBox(height: Gap.lg),
                LabeledField(
                  key: const ValueKey('confirm'),
                  label: 'Confirm new password',
                  controller: _confirm,
                  obscure: true,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => v != _new.text ? 'Passwords don\'t match' : null,
                  onSubmitted: (_) => _submit(),
                ),
              ],
              const SizedBox(height: Gap.xl),
              PrimaryButton(
                label: isCurrent ? 'Next' : 'Submit',
                loading: state.isLoading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.input),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: progress, end: progress),
        duration: AppMotion.of(context, const Duration(milliseconds: 220)),
        curve: Curves.easeOut,
        builder: (_, value, _) => LinearProgressIndicator(
          value: value,
          minHeight: 6,
          backgroundColor: AppColors.surfaceMuted,
          color: AppColors.action,
        ),
      ),
    );
  }
}

class PasswordUpdatedPage extends StatelessWidget {
  const PasswordUpdatedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return StatusView(
      tone: StatusTone.success,
      icon: Icons.check_rounded,
      title: 'Password updated',
      message: 'Use your new password the next time you sign in.',
      primaryLabel: 'Done',
      onPrimary: () => context.pop(),
      onClose: () => context.pop(),
    );
  }
}
