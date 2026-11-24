import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/form_widgets.dart';
import '../viewmodel/forgot_password_viewmodel.dart';

/// "Enter Email → Is Registered? → Reset Link Sent".
class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final sentEmail =
        await ref.read(forgotPasswordViewModelProvider.notifier).submit(_email.text);
    if (!mounted || sentEmail == null) return;
    context.pushReplacement(
        Uri(path: Routes.resetSent, queryParameters: {'email': sentEmail}).toString());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final state = ref.watch(forgotPasswordViewModelProvider);

    return Scaffold(
      appBar: AppBar(shape: const Border()),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.xl),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Reset your password', style: t.headlineMedium),
                const SizedBox(height: Gap.sm),
                Text(
                  'Enter the email linked to your account and we\'ll send you a reset link.',
                  style: t.bodyMedium?.copyWith(color: AppColors.gray),
                ),
                const SizedBox(height: Gap.xxl),
                LabeledField(
                  label: 'Email',
                  controller: _email,
                  hint: 'name@graduate.utm.my',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                  errorText: state.error,
                  onChanged: (_) =>
                      ref.read(forgotPasswordViewModelProvider.notifier).clearError(),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: Gap.xl),
                PrimaryButton(label: 'Submit', loading: state.isLoading, onPressed: _submit),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
