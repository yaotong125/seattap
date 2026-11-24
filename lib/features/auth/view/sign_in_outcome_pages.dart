import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/status_view.dart';
import '../model/auth_config.dart';

void _backToSignIn(BuildContext context) => context.go(Routes.signIn);

class ResetLinkSentPage extends StatelessWidget {
  const ResetLinkSentPage({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context) {
    return StatusView(
      tone: StatusTone.success,
      icon: Icons.mark_email_read_outlined,
      title: 'Check your email',
      message: 'If an account exists for ${email.isEmpty ? 'that address' : email}, '
          'we\'ve sent a link to reset your password. It may take a minute to arrive.',
      primaryLabel: 'Back to Sign In',
      onPrimary: () => _backToSignIn(context),
      onClose: () => _backToSignIn(context),
    );
  }
}

class AuthFailedPage extends StatelessWidget {
  const AuthFailedPage({super.key});

  @override
  Widget build(BuildContext context) {
    return StatusView(
      tone: StatusTone.error,
      icon: Icons.error_outline,
      title: 'Google sign-in failed',
      message: 'We couldn\'t verify your Google account. Check your connection and try '
          'again, or sign in with your email and password.',
      primaryLabel: 'Back to Sign In',
      onPrimary: () => _backToSignIn(context),
    );
  }
}

class AccessDeniedPage extends StatelessWidget {
  const AccessDeniedPage({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context) {
    return StatusView(
      tone: StatusTone.error,
      icon: Icons.block_outlined,
      title: 'Access denied',
      message: 'SeatTap is only available to @${AuthConfig.allowedGoogleDomain} accounts.'
          '${email.isEmpty ? '' : ' You tried to sign in as $email.'}',
      primaryLabel: 'Back to Sign In',
      onPrimary: () => _backToSignIn(context),
    );
  }
}

class ItContactPage extends StatelessWidget {
  const ItContactPage({super.key, required this.email});
  final String email;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StatusView(
      tone: StatusTone.info,
      icon: Icons.support_agent_outlined,
      title: 'Account not registered',
      message: '${email.isEmpty ? 'This account' : email} isn\'t registered in SeatTap yet. '
          'Contact the IT Department to request access.',
      details: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Gap.lg),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Row(
          children: [
            const Icon(Icons.mail_outline, size: 20, color: AppColors.gray),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('IT Department', style: t.bodySmall),
                  Text(AuthConfig.itSupportEmail, style: t.bodyMedium),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copy email',
              icon: const Icon(Icons.copy_rounded, size: 20),
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: AuthConfig.itSupportEmail));
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Email copied')));
              },
            ),
          ],
        ),
      ),
      primaryLabel: 'Back to Sign In',
      onPrimary: () => _backToSignIn(context),
    );
  }
}
