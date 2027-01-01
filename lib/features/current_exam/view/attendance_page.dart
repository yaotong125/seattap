import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/radial_charts.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../viewmodel/attendance_viewmodel.dart';
import 'contact_absentees_page.dart';

/// Exam attendance overview with overall and per-section radial charts.
class AttendancePage extends ConsumerWidget {
  const AttendancePage({
    super.key,
    required this.examId,
    this.onViewAbsentees,
  });

  final String examId;
  final VoidCallback? onViewAbsentees;

  void _openAbsentees(BuildContext context) {
    if (onViewAbsentees != null) {
      onViewAbsentees!();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => ContactAbsenteesPage(examId: examId)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(attendanceCountsSummaryProvider(examId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance'),
      ),
      body: SafeArea(
        child: overviewAsync.when(
          loading: () => const AttendanceSkeleton(),
          error: (_, _) => Center(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn\'t load attendance',
              message: 'Check your connection and try again.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(attendanceCountsSummaryProvider(examId)),
            ),
          ),
          data: (data) {
            if (data == null) {
              return const Center(
                child: EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Exam session not found',
                ),
              );
            }

            return Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () =>
                        ref.refresh(attendanceCountsSummaryProvider(examId).future),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(Gap.xl, 20, Gap.xl, Gap.xl),
                      children: [
                        _OverallAttendanceCard(data: data),
                        const SizedBox(height: Gap.xl),
                        const SectionLabel('By Section'),
                        const SizedBox(height: Gap.md),
                        if (data.sections.isEmpty)
                          const EmptyState(
                            icon: Icons.pie_chart_outline_rounded,
                            title: 'No sections configured',
                            message: 'Enrolled section breakdowns will appear here.',
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final twoColumn = constraints.maxWidth >= 320;
                              final cardWidth = twoColumn
                                  ? (constraints.maxWidth - Gap.md) / 2
                                  : constraints.maxWidth;
                              return Wrap(
                                spacing: Gap.md,
                                runSpacing: Gap.md,
                                children: [
                                  for (var i = 0; i < data.sections.length; i++)
                                    SizedBox(
                                      width: cardWidth,
                                      child: _SectionRadialCard(
                                        section: data.sections[i],
                                        index: i,
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: AppColors.white,
                    border: Border(top: BorderSide(color: AppColors.divider)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.lg),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () => _openAbsentees(context),
                        child: const Text('View Absentees'),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OverallAttendanceCard extends StatelessWidget {
  const _OverallAttendanceCard({required this.data});

  final AttendanceCountsSummary data;

  @override
  Widget build(BuildContext context) {
    final progressColor = TrafficLightProgress.colorForRatio(data.overallRatio);
    final badgeTone = TrafficLightProgress.badgeToneForRatio(data.overallRatio);

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SectionLabel('Overall Attendance'),
              IncrementalRadialTween(
                value: data.overallPresent,
                total: data.overallTotal,
                initialDelay: const Duration(milliseconds: 220),
                duration: const Duration(milliseconds: 850),
                builder: (_, _, _, animatedPercentage) => StatusBadge(
                  label: '$animatedPercentage%',
                  tone: badgeTone,
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.lg),
          RadialChartShape(
            value: data.overallPresent,
            total: data.overallTotal,
            label: 'Attendees',
            size: 196,
            barColor: progressColor,
            initialDelay: const Duration(milliseconds: 220),
            duration: const Duration(milliseconds: 850),
          ),
          const SizedBox(height: Gap.lg),
          const Divider(),
          const SizedBox(height: Gap.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _MiniMetric(
                label: 'Absent',
                value: '${data.overallAbsent}',
                valueColor: AppColors.ink,
              ),
              _MiniMetric(
                label: 'Enrolled',
                value: '${data.overallTotal}',
                valueColor: AppColors.ink,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          value,
          style: t.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
        Text(label, style: t.bodySmall),
      ],
    );
  }
}

class _SectionRadialCard extends StatelessWidget {
  const _SectionRadialCard({
    required this.section,
    required this.index,
  });

  final SectionAttendanceSummary section;
  final int index;

  Duration get _staggerDelay => Duration(milliseconds: 340 + (index.clamp(0, 8) * 110));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final barColor = TrafficLightProgress.colorForRatio(section.ratio);
    const sweepDuration = Duration(milliseconds: 780);

    return AppCard(
      padding: const EdgeInsets.all(Gap.lg),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  section.sectionLabel,
                  style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IncrementalRadialTween(
                value: section.present,
                total: section.total,
                initialDelay: _staggerDelay,
                duration: sweepDuration,
                builder: (_, _, _, animatedPercentage) => Text(
                  '$animatedPercentage%',
                  style: t.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          RadialChartText(
            value: section.present,
            total: section.total,
            label: 'of ${section.total}',
            size: 118,
            barColor: barColor,
            initialDelay: _staggerDelay,
            duration: sweepDuration,
          ),
          const SizedBox(height: Gap.md),
          Text(
            section.absent == 0 ? 'All present' : '${section.absent} absent',
            textAlign: TextAlign.center,
            style: t.bodySmall?.copyWith(fontSize: 11.5, color: AppColors.gray),
          ),
        ],
      ),
    );
  }
}
