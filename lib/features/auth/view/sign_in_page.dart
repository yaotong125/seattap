import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/form_widgets.dart';
import '../model/sign_in_result.dart';
import '../viewmodel/sign_in_viewmodel.dart';

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _handleResult(SignInResult? result) {
    if (!mounted || result == null) return;
    switch (result) {
      case SignInSuccess() || SignInCancelled() || SignInInlineError():
        break; // Router redirects on success; cancel is a no-op; inline error is in state.
      case SignInAuthFailed():
        context.push(Routes.authFailed);
      case SignInAccessDenied(:final email):
        context.push(Uri(path: Routes.accessDenied, queryParameters: {'email': email}).toString());
      case SignInNotRegistered(:final email):
        context.push(Uri(path: Routes.itContact, queryParameters: {'email': email}).toString());
    }
  }

  Future<void> _signInWithEmail() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final result = await ref
        .read(signInViewModelProvider.notifier)
        .signInWithEmail(_email.text, _password.text);
    _handleResult(result);
  }

  Future<void> _signInWithGoogle() async {
    FocusScope.of(context).unfocus();
    final result = await ref.read(signInViewModelProvider.notifier).signInWithGoogle();
    _handleResult(result);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final state = ref.watch(signInViewModelProvider);
    final busy = state.isBusy;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xxxl, Gap.xl, Gap.xl),
          child: ReadableContent(
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 48)),
                    const SizedBox(height: Gap.xl),
                    Text('Sign In', style: t.headlineMedium),
                    const SizedBox(height: Gap.xxl),
                    if (state.error != null) ...[
                      _ErrorBanner(message: state.error!),
                      const SizedBox(height: Gap.lg),
                    ],
                    LabeledField(
                      label: 'Email',
                      controller: _email,
                      hint: 'name@graduate.utm.my',
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      validator: Validators.email,
                      onChanged: (_) =>
                          ref.read(signInViewModelProvider.notifier).clearError(),
                    ),
                    const SizedBox(height: Gap.lg),
                    LabeledField(
                      label: 'Password',
                      controller: _password,
                      obscure: true,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      validator: (v) => Validators.required(v, 'Password'),
                      onChanged: (_) =>
                          ref.read(signInViewModelProvider.notifier).clearError(),
                      onSubmitted: (_) => _signInWithEmail(),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: busy ? null : () => context.push(Routes.forgotPassword),
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    PrimaryButton(
                      label: 'Sign In',
                      loading: state.busy == SignInBusy.email,
                      onPressed: busy ? null : _signInWithEmail,
                    ),
                    const SizedBox(height: Gap.xl),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
                          child: Text('or', style: t.bodySmall),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: Gap.xl),
                    OutlinedButton(
                      onPressed: busy ? null : _signInWithGoogle,
                      child: state.busy == SignInBusy.google
                          ? const SizedBox.square(
                              dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _GoogleGlyph(),
                                SizedBox(width: Gap.md),
                                Text('Sign in with Google'),
                              ],
                            ),
                    ),
                    const SizedBox(height: Gap.md),
                    Text(
                      'Google sign-in is available for @graduate.utm.my accounts.',
                      style: t.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Gap.md),
        decoration: BoxDecoration(
          color: AppColors.errorBg,
          borderRadius: BorderRadius.circular(Radii.input),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 20),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.ink)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Google SVG icon from `assets/icons/logos-google-icon.svg`.
class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  static const _assetPath = 'assets/icons/logos-google-icon.svg';

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      _assetPath,
      width: 20,
      height: 20,
      semanticsLabel: 'Google logo',
    );
  }
}
