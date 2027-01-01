import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/services/nfc_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../model/scan_outcome_data.dart';
import '../viewmodel/scan_nfc_viewmodel.dart';
import 'scan_outcome_page.dart';
import 'ticket_info_page.dart';
import 'widgets/current_exam_modals.dart';
import 'widgets/radar_loader.dart';

/// Mode-aware NFC scanning screen for Take Attendance, Check Out, and Verify Seat.
class ScanNfcPage extends ConsumerStatefulWidget {
  const ScanNfcPage({
    super.key,
    required this.examId,
    required this.mode,
    this.targetSeatCode,
  });

  final String examId;
  final ScanActionMode mode;
  final String? targetSeatCode;

  @override
  ConsumerState<ScanNfcPage> createState() => _ScanNfcPageState();
}

class _ScanNfcPageState extends ConsumerState<ScanNfcPage> {
  late final ScanSessionKey _key = ScanSessionKey(
    examId: widget.examId,
    mode: widget.mode,
    targetSeatCode: widget.targetSeatCode,
  );
  bool _initialArmScheduled = false;
  Animation<double>? _routeAnimation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialArmScheduled) return;
    _initialArmScheduled = true;

    final routeAnim = ModalRoute.of(context)?.animation;
    if (routeAnim != null && routeAnim.status == AnimationStatus.forward) {
      _routeAnimation = routeAnim;
      routeAnim.addStatusListener(_onRouteTransitionStatus);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _armScanner();
      });
    }
  }

  void _onRouteTransitionStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
      _routeAnimation?.removeStatusListener(_onRouteTransitionStatus);
      _routeAnimation = null;
      if (mounted && status == AnimationStatus.completed) {
        _armScanner();
      }
    }
  }

  @override
  void dispose() {
    _routeAnimation?.removeStatusListener(_onRouteTransitionStatus);
    _routeAnimation = null;
    super.dispose();
  }

  Future<void> _armScanner() async {
    await ref.read(scanNfcViewModelProvider(_key).notifier).startNfcListening(_handleDecision);
  }

  Future<void> _handleDecision(ScanNavigationDecision decision) async {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final vm = ref.read(scanNfcViewModelProvider(_key).notifier);
    await vm.stopNfcListening();
    if (!mounted) return;

    switch (decision) {
      case NavigateToTicketInfo(:final ticket):
        await navigator.push<void>(
          MaterialPageRoute(builder: (_) => TicketInfoPage(ticket: ticket)),
        );
        if (mounted) await _armScanner();

      case NavigateToScanOutcome(:final outcome):
        if (outcome.returnTarget == OutcomeReturnTarget.currentExam) {
          // Seat verification outcomes close directly back to Current Exam.
          await navigator.pushReplacement<void, void>(
            MaterialPageRoute(builder: (_) => ScanOutcomePage(args: outcome)),
          );
        } else {
          // Batch attendance and check-out outcomes return to Scan NFC.
          await navigator.push<void>(
            MaterialPageRoute(builder: (_) => ScanOutcomePage(args: outcome)),
          );
          if (mounted) await _armScanner();
        }
    }
  }

  Future<void> _openManualEntry() async {
    ref.read(scanNfcViewModelProvider(_key).notifier).clearTagError();
    final matricId = await showEnterMatricIdDialog(context);
    if (!mounted || matricId == null || matricId.isEmpty) return;

    final decision =
        await ref.read(scanNfcViewModelProvider(_key).notifier).submitMatricId(matricId);
    if (decision != null && mounted) {
      await _handleDecision(decision);
    }
  }

  BadgeTone get _modeBadgeTone => switch (widget.mode) {
        ScanActionMode.takeAttendance => BadgeTone.info,
        ScanActionMode.checkOut => BadgeTone.neutral,
        ScanActionMode.verifySeat => BadgeTone.info,
      };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final state = ref.watch(scanNfcViewModelProvider(_key));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan NFC'),
        shape: const Border(),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Center(
                child: StatusBadge(
                  label: widget.mode.badgeLabel(widget.targetSeatCode),
                  tone: _modeBadgeTone,
                ),
              ),
              if (state.availability != NfcScanAvailability.enabled) ...[
                const SizedBox(height: Gap.md),
                _NfcHintBanner(
                  icon: Icons.nfc_rounded,
                  tone: _BannerTone.neutral,
                  text: state.availability == NfcScanAvailability.disabled
                      ? 'NFC is off. Enable NFC or enter manually.'
                      : 'NFC unavailable. Enter Matric ID manually.',
                ),
              ],
              if (state.tagError != null) ...[
                const SizedBox(height: Gap.md),
                _NfcHintBanner(
                  icon: Icons.error_outline_rounded,
                  tone: _BannerTone.error,
                  text: state.tagError!,
                ),
              ],
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const RadarLoader(size: 180),
                        const SizedBox(height: Gap.xl),
                        Text(
                          state.isProcessing ? 'Verifying…' : 'Scanning…',
                          textAlign: TextAlign.center,
                          style: t.titleLarge?.copyWith(color: AppColors.ink),
                        ),
                        const SizedBox(height: Gap.sm),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: Text(
                            'Hold matric card near back of device',
                            textAlign: TextAlign.center,
                            style: t.bodyMedium?.copyWith(color: AppColors.gray, height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: state.isProcessing ? null : _openManualEntry,
                  child: const Text('Enter Manually'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _BannerTone { neutral, error }

class _NfcHintBanner extends StatelessWidget {
  const _NfcHintBanner({
    required this.icon,
    required this.tone,
    required this.text,
  });

  final IconData icon;
  final _BannerTone tone;
  final String text;

  @override
  Widget build(BuildContext context) {
    final bg = tone == _BannerTone.error ? AppColors.errorBg : AppColors.surfaceMuted;
    final fg = tone == _BannerTone.error ? AppColors.error : AppColors.gray;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                    height: 1.4,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
