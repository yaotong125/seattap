import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../model/current_exam_repository.dart';
import '../../model/scan_outcome_data.dart';
import '../../model/sprint2_models.dart';

/// Action sheet for choosing between Take Attendance and Check Out.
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
              Text('Select Action', style: t.titleLarge?.copyWith(color: AppColors.ink)),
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
                  minimumSize: const Size.fromHeight(48),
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
      color: AppColors.white,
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

/// Confirmation dialog for swapping two students or moving one to an empty seat.
Future<bool> showSwapConfirmDialog(
  BuildContext context, {
  required String seatA,
  required String seatB,
  required ExamAttendance? occupantA,
  required ExamAttendance? occupantB,
}) {
  final String title;
  final String message;
  if (occupantA != null && occupantB != null) {
    title = 'Swap Seats?';
    message = 'Swap ${occupantA.studentName} (Seat $seatA) with '
        '${occupantB.studentName} (Seat $seatB)? Both seat assignments will update immediately.';
  } else if (occupantA != null) {
    title = 'Move Student?';
    message = 'Move ${occupantA.studentName} from Seat $seatA to empty Seat $seatB? '
        'The seat assignment will update immediately.';
  } else if (occupantB != null) {
    title = 'Move Student?';
    message = 'Move ${occupantB.studentName} from Seat $seatB to empty Seat $seatA? '
        'The seat assignment will update immediately.';
  } else {
    return Future.value(false);
  }

  return showAppConfirmDialog(
    context,
    title: title,
    message: message,
    confirmLabel: 'Confirm',
    cancelLabel: 'Cancel',
    destructive: false,
  );
}

/// Confirmation dialog for removing a student from their assigned seat.
Future<bool> showRemoveConfirmDialog(
  BuildContext context, {
  required ExamAttendance occupant,
}) {
  return showAppConfirmDialog(
    context,
    title: 'Remove Student?',
    message:
        'Remove ${formatStudentIdentity(occupant.studentName, occupant.matricId)} from Seat ${occupant.seatCode}? '
        'This will clear their seat allocation without removing their attendance record.',
    confirmLabel: 'Confirm',
    cancelLabel: 'Cancel',
    destructive: true,
  );
}

/// Confirmation dialog previewing single or batch manual seat assignments.
Future<bool> showAssignSeatsConfirmDialog(
  BuildContext context, {
  required List<ManualSeatAssignment> assignments,
}) async {
  if (assignments.isEmpty) return false;
  final isSingle = assignments.length == 1;
  final title = isSingle ? 'Assign Seat?' : 'Assign ${assignments.length} Seats?';

  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return Dialog(
        key: const ValueKey('assign-seats-confirm-modal'),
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
              Text(title, style: t.titleLarge?.copyWith(color: AppColors.ink)),
              const SizedBox(height: Gap.xs),
              Text(
                isSingle
                    ? 'Confirm assigning the selected student to this seat in the manual plan.'
                    : 'Confirm the seat assignments in the manual plan below.',
                style: t.bodySmall?.copyWith(color: AppColors.gray, height: 1.4),
              ),
              const SizedBox(height: Gap.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.card),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
                      child: Column(
                        children: [
                          for (var i = 0; i < assignments.length; i++) ...[
                            if (i > 0) const Divider(height: 12),
                            Row(
                              children: [
                                StatusBadge(
                                  label: 'Seat ${assignments[i].seatCode}',
                                  tone: BadgeTone.info,
                                ),
                                const SizedBox(width: Gap.sm),
                                Expanded(
                                  child: Text(
                                    formatStudentIdentity(
                                      assignments[i].student.name,
                                      assignments[i].student.matricId,
                                    ),
                                    style: t.bodySmall?.copyWith(
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gap.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Confirm'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return res ?? false;
}

/// Confirmation dialog for removing one or more students from selected seats.
Future<bool> showBatchRemoveSeatsConfirmDialog(
  BuildContext context, {
  required List<ExamAttendance> occupants,
}) async {
  if (occupants.isEmpty) return false;
  if (occupants.length == 1) {
    return showRemoveConfirmDialog(context, occupant: occupants.first);
  }

  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return Dialog(
        key: const ValueKey('batch-remove-seats-confirm-modal'),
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
              Text(
                'Remove ${occupants.length} Students?',
                style: t.titleLarge?.copyWith(color: AppColors.ink),
              ),
              const SizedBox(height: Gap.xs),
              Text(
                'This will clear the seat allocations for all selected students.',
                style: t.bodySmall?.copyWith(color: AppColors.gray, height: 1.4),
              ),
              const SizedBox(height: Gap.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.card),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
                      child: Column(
                        children: [
                          for (var i = 0; i < occupants.length; i++) ...[
                            if (i > 0) const Divider(height: 12),
                            Row(
                              children: [
                                StatusBadge(
                                  label: 'Seat ${occupants[i].seatCode}',
                                  tone: BadgeTone.neutral,
                                ),
                                const SizedBox(width: Gap.sm),
                                Expanded(
                                  child: Text(
                                    formatStudentIdentity(
                                      occupants[i].studentName,
                                      occupants[i].matricId,
                                    ),
                                    style: t.bodySmall?.copyWith(
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gap.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.error,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Confirm'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return res ?? false;
}

/// Manual Matric ID entry dialog used as a fallback when NFC is unavailable.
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
                  Tooltip(
                    message: 'Close',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: AppColors.surfaceMuted,
                              shape: BoxShape.circle,
                            ),
                            child: const SizedBox(
                              width: 36,
                              height: 36,
                              child: Icon(Icons.close_rounded, size: 18, color: AppColors.ink),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.xs),
                  Expanded(
                    child: Text(
                      'Enter Matric ID',
                      style: t.titleLarge?.copyWith(fontSize: 18, color: AppColors.ink),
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
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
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
