import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../model/scan_outcome_data.dart';
import '../../model/sprint2_models.dart';

/// `Select Action` slide-up modal bottom sheet (`Take Attendance` | `Check Out`).
Future<ScanActionMode?> showSelectActionSheet(BuildContext context) {
  return showModalBottomSheet<ScanActionMode>(
    context: context,
    backgroundColor: AppColors.white,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 300),
      reverseDuration: Duration(milliseconds: 220),
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              Text('Select Action', style: t.titleLarge?.copyWith(color: AppColors.black)),
              const SizedBox(height: Gap.md),
              _ActionOptionTile(
                icon: Icons.fact_check_outlined,
                title: 'Take Attendance',
                subtitle: 'Scan matric card to assign a seat',
                onTap: () => Navigator.pop(ctx, ScanActionMode.takeAttendance),
              ),
              const SizedBox(height: 10),
              _ActionOptionTile(
                icon: Icons.logout_rounded,
                title: 'Check Out',
                subtitle: 'Record exam submission & exit',
                onTap: () => Navigator.pop(ctx, ScanActionMode.checkOut),
              ),
              const SizedBox(height: Gap.lg),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _ActionOptionTile extends StatelessWidget {
  const _ActionOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      color: AppColors.offWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: const BorderSide(color: AppColors.divider),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(Radii.input),
                ),
                child: Icon(icon, size: 20, color: AppColors.ink),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: t.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 20, color: AppColors.grayTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

/// `<Modal> Swap Confirmation` supporting both 2-occupied swaps and 1-occupied moves.
Future<bool> showSwapConfirmDialog(
  BuildContext context, {
  required String seatA,
  required String seatB,
  required ExamAttendance? occupantA,
  required ExamAttendance? occupantB,
}) {
  final String message;
  if (occupantA != null && occupantB != null) {
    message = 'Swap ${occupantA.studentName} (Seat $seatA) with '
        '${occupantB.studentName} (Seat $seatB)? Both seat assignments will update immediately.';
  } else if (occupantA != null) {
    message = 'Move ${occupantA.studentName} from Seat $seatA to empty Seat $seatB? '
        'The seat assignment will update immediately.';
  } else if (occupantB != null) {
    message = 'Move ${occupantB.studentName} from Seat $seatB to empty Seat $seatA? '
        'The seat assignment will update immediately.';
  } else {
    return Future.value(false);
  }

  return showAppConfirmDialog(
    context,
    title: 'Swap Seats?',
    message: message,
    confirmLabel: 'Confirm',
    cancelLabel: 'Cancel',
    destructive: false,
  );
}

/// `<Modal> Remove Confirmation` (destructive red Confirm CTA).
Future<bool> showRemoveConfirmDialog(
  BuildContext context, {
  required ExamAttendance occupant,
}) {
  return showAppConfirmDialog(
    context,
    title: 'Remove Student?',
    message:
        'Remove ${formatStudentIdentity(occupant.studentName, occupant.matricId)} from Seat ${occupant.seatCode}? '
        'This will clear their seat allocation for this exam.',
    confirmLabel: 'Confirm',
    cancelLabel: 'Cancel',
    destructive: true,
  );
}

/// `<Modal> Enter Matric ID` featuring the top-left circular close (`×`) button.
Future<String?> showEnterMatricIdDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _EnterMatricIdDialog(),
  );
}

class _EnterMatricIdDialog extends StatefulWidget {
  const _EnterMatricIdDialog();

  @override
  State<_EnterMatricIdDialog> createState() => _EnterMatricIdDialogState();
}

class _EnterMatricIdDialogState extends State<_EnterMatricIdDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _controller.text.trim().toUpperCase());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Gap.xl),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.dialog),
        side: const BorderSide(color: AppColors.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.xl),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: Material(
                      color: AppColors.surfaceMuted,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(context),
                        child: const Icon(Icons.close, size: 18, color: AppColors.ink),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Enter Matric ID',
                      style: t.titleLarge?.copyWith(fontSize: 18, color: AppColors.black),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.lg),
              Text(
                'Student Matric ID',
                style: t.bodyMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _controller,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  hintText: 'e.g. 2210482 or A22EC0123',
                ),
                validator: (v) {
                  final clean = v?.trim() ?? '';
                  if (clean.isEmpty) return 'Enter a student Matric ID';
                  if (!RegExp(r'^[A-Za-z0-9_-]{3,24}$').hasMatch(clean)) {
                    return 'Use 3–24 letters or numbers';
                  }
                  return null;
                },
              ),
              const SizedBox(height: Gap.lg),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: _submit,
                child: const Text('Submit'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
