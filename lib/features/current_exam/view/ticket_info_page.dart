import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../model/scan_outcome_data.dart';
import '../model/sprint2_models.dart';
import '../viewmodel/current_exam_viewmodel.dart';
import 'widgets/holographic_ticket.dart';
import 'widgets/seat_map_renderer.dart';

/// Displays the allocated seat pass after check-in. Tapping the pass opens a
/// read-only seat location dialog highlighting the assigned seat.
class TicketInfoPage extends ConsumerWidget {
  const TicketInfoPage({
    super.key,
    required this.ticket,
    this.onClose,
  });

  final TicketInfoArgs ticket;
  final VoidCallback? onClose;

  void _dismiss(BuildContext context) {
    if (onClose != null) {
      onClose!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _showSeatLocationModal(BuildContext context) {
    HapticFeedback.mediumImpact();
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close seat location',
      barrierColor: Colors.black.withValues(alpha: 0.45),
      transitionDuration: AppMotion.of(context, AppMotion.normal),
      pageBuilder: (dialogCtx, _, _) => _SeatLocationDialog(ticket: ticket),
      transitionBuilder: (_, animation, _, child) {
        final isReverse = animation.status == AnimationStatus.reverse;
        final scaleCurve = isReverse ? Curves.easeInCubic : Curves.easeOutBack;
        final fadeCurve = isReverse ? Curves.easeInCubic : Curves.easeOutCubic;
        final scale = Tween<double>(begin: 0.86, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: scaleCurve),
        );
        final opacity = Tween<double>(begin: 0.0, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: fadeCurve),
        );
        return FadeTransition(
          opacity: opacity,
          child: ScaleTransition(
            scale: scale,
            child: child,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        shape: const Border(),
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => _dismiss(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xs, Gap.xl, Gap.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Center(
                child: StatusBadge(label: 'Attendance Recorded', tone: BadgeTone.success),
              ),
              const SizedBox(height: Gap.md),
              Expanded(
                child: Center(
                  child: Semantics(
                    button: true,
                    hint: 'Tap to view seat location',
                    child: GestureDetector(
                      key: const ValueKey('ticket-info-card'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _showSeatLocationModal(context),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: HolographicTicket(ticket: ticket),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gap.md),
              Text(
                'Tap pass to view seat location',
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(fontSize: 13, color: AppColors.gray),
              ),
              const SizedBox(height: Gap.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => _dismiss(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeatLocationDialog extends ConsumerWidget {
  const _SeatLocationDialog({required this.ticket});

  final TicketInfoArgs ticket;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final sessionAsync = ref.watch(examSessionStreamProvider(ticket.examId));
    final attendancesAsync = ref.watch(examAttendancesStreamProvider(ticket.examId));

    final session = sessionAsync.value;
    final venue = session?.venue ??
        ticket.venue ??
        Venue.fallback(venueName: ticket.venueDisplay);

    final attendances = attendancesAsync.value ?? const <ExamAttendance>[];
    final normalizedSeat = ticket.seatCode.trim().toUpperCase();
    final bySeat = <String, ExamAttendance>{
      for (final a in attendances) a.seatCode.trim().toUpperCase(): a,
    };
    bySeat.putIfAbsent(
      normalizedSeat,
      () => ExamAttendance(
        matricId: ticket.matricId,
        studentName: ticket.studentName,
        section: ticket.section,
        seatCode: normalizedSeat,
        checkedInAt: ticket.startTime,
      ),
    );

    final screenSize = MediaQuery.sizeOf(context);
    final dialogHeight = math.min(
      screenSize.height * 0.78,
      math.max(380.0, screenSize.height - 96.0),
    );

    return Dialog(
      key: const ValueKey('seat-location-dialog'),
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.xl),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.dialog),
        side: const BorderSide(color: AppColors.divider),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 460,
          maxHeight: dialogHeight,
        ),
        child: SizedBox(
          height: dialogHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.md, Gap.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Seat Location',
                            style: t.titleLarge?.copyWith(fontSize: 18, color: AppColors.ink),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Seat $normalizedSeat · ${ticket.venueDisplay}',
                            style: t.bodySmall?.copyWith(color: AppColors.gray),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Tooltip(
                      message: 'Close',
                      child: Semantics(
                        button: true,
                        label: 'Close seat location',
                        child: InkWell(
                          key: const ValueKey('seat-location-close-icon'),
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(context).pop(),
                          child: const SizedBox(
                            width: 48,
                            height: 48,
                            child: Center(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceMuted,
                                  shape: BoxShape.circle,
                                ),
                                child: SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Icon(Icons.close_rounded, size: 18, color: AppColors.ink),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ClipRect(
                  child: SeatMapRenderer(
                    examId: ticket.examId,
                    venue: venue,
                    bySeat: bySeat,
                    selectedSeats: const [],
                    highlightedSeatCode: normalizedSeat,
                    readOnly: true,
                    showInlineLegend: true,
                    onSeatTap: (_) {},
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.lg),
                child: FilledButton(
                  key: const ValueKey('seat-location-close-btn'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
