import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../model/scan_outcome_data.dart';
import 'widgets/holographic_ticket.dart';

/// Row 3: `Ticket Info` screen displaying the scalloped holographic seat pass.
/// Both the top-left Cross (`×`) button and bottom `Close` CTA return to `Scan NFC`.
class TicketInfoPage extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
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
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: HolographicTicket(ticket: ticket),
                  ),
                ),
              ),
              const SizedBox(height: Gap.md),
              Text(
                'Show this seat pass to the student.',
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
