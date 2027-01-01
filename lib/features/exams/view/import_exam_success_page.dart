import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/status_view.dart';

/// Confirmation screen shown after imported exams are saved to Firestore.
/// Both the close button and Back return to the Exams list.
class ImportExamSuccessPage extends StatelessWidget {
  const ImportExamSuccessPage({
    super.key,
    required this.importedCount,
    required this.fileName,
    required this.formatLabel,
    this.onDone,
  });

  final int importedCount;
  final String fileName;
  final String formatLabel;
  final VoidCallback? onDone;

  void _returnToExams(BuildContext context) {
    if (onDone != null) {
      onDone!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final examWord = importedCount == 1 ? 'exam' : 'exams';
    final detailRows = <(String, String)>[
      ('Source File', fileName),
      ('Format', formatLabel),
      ('Imported', '$importedCount $examWord'),
    ];

    return StatusView(
      tone: StatusTone.success,
      icon: Icons.check_rounded,
      title: 'Import Successful',
      message:
          '${importedCount == 1 ? '1 exam has' : '$importedCount exams have'} been added to the examination schedule.',
      primaryLabel: 'Back',
      onPrimary: () => _returnToExams(context),
      onClose: () => _returnToExams(context),
      details: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Gap.lg),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.card),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < detailRows.length; i++) ...[
              if (i > 0) const SizedBox(height: Gap.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    detailRows[i].$1,
                    style: t.bodySmall?.copyWith(fontSize: 13, color: AppColors.gray),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Text(
                      detailRows[i].$2,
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
