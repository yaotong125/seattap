import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

enum StatusTone { neutral, success, error, info }

/// Full-screen outcome page used for Auth Failed, Access Denied, IT Contact,
/// Reset Link Sent and Password Updated — one consistent pattern.
class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.tone = StatusTone.neutral,
    this.details,
    this.secondaryLabel,
    this.onSecondary,
    this.onClose,
  });

  final IconData icon;
  final String title;
  final String message;
  final StatusTone tone;
  final Widget? details;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final VoidCallback? onClose;

  (Color, Color) get _colors => switch (tone) {
        StatusTone.success => (AppColors.successBg, AppColors.success),
        StatusTone.error => (AppColors.errorBg, AppColors.error),
        StatusTone.info => (AppColors.infoBg, AppColors.blue),
        StatusTone.neutral => (AppColors.surfaceMuted, AppColors.ink),
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (bg, fg) = _colors;
    return Scaffold(
      appBar: onClose == null
          ? null
          : AppBar(
              shape: const Border(),
              automaticallyImplyLeading: false,
              leading: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: onClose,
              ),
            ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Spacer(),
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                          child: Icon(icon, color: fg, size: 32),
                        ),
                        const SizedBox(height: Gap.xl),
                        Text(title, style: t.headlineSmall, textAlign: TextAlign.center),
                        const SizedBox(height: Gap.md),
                        Text(
                          message,
                          style: t.bodyMedium?.copyWith(color: AppColors.gray),
                          textAlign: TextAlign.center,
                        ),
                        if (details != null) ...[const SizedBox(height: Gap.xl), details!],
                        const Spacer(flex: 2),
                        const SizedBox(height: Gap.lg),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(onPressed: onPrimary, child: Text(primaryLabel)),
                        ),
                        if (secondaryLabel != null) ...[
                          const SizedBox(height: Gap.sm),
                          TextButton(onPressed: onSecondary, child: Text(secondaryLabel!)),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
