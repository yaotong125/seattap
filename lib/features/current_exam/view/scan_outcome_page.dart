import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/status_view.dart';
import '../model/scan_outcome_data.dart';

/// Status outcome screen for scan, swap, remove, and manual seat actions.
class ScanOutcomePage extends StatelessWidget {
  const ScanOutcomePage({
    super.key,
    required this.args,
    this.primaryLabel = 'Close',
    this.onDismiss,
  });

  final ScanOutcomeArgs args;
  final String primaryLabel;
  final VoidCallback? onDismiss;

  IconData get _icon => switch (args.iconKind) {
        OutcomeIconKind.check => Icons.check_rounded,
        OutcomeIconKind.verify => Icons.verified_user_outlined,
        OutcomeIconKind.error => Icons.error_outline_rounded,
        OutcomeIconKind.info => Icons.info_outline_rounded,
        OutcomeIconKind.userOff => Icons.person_off_outlined,
      };

  void _close(BuildContext context) {
    if (onDismiss != null) {
      onDismiss!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return StatusView(
      tone: args.tone,
      icon: _icon,
      title: args.title,
      message: args.message,
      primaryLabel: primaryLabel,
      onPrimary: () => _close(context),
      onClose: () => _close(context),
      details: args.detailRows.isEmpty
          ? null
          : Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Gap.lg),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(Radii.card),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < args.detailRows.length; i++) ...[
                    if (i > 0) const SizedBox(height: Gap.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          args.detailRows[i].$1,
                          style: t.bodySmall?.copyWith(fontSize: 13, color: AppColors.gray),
                        ),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Text(
                            args.detailRows[i].$2,
                            textAlign: TextAlign.end,
                            style: t.bodyMedium?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
