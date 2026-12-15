import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../viewmodel/attendance_viewmodel.dart';
import 'contact_absentees_page.dart';
import 'widgets/radial_charts.dart';

/// Row 2: Minimal `Attendance` screen:
/// - `style`: minimal
/// - `overall_attendances`: [RadialChartShape] (`temp/components/radical_chart-shape.txt`)
/// - `section_attendances`: [RadialChartText] (`temp/components/radical_chart-text.txt`)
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
    final overviewAsync = ref.watch(attendanceOverviewProvider(examId));

    return Scaffold(
      appBar: AppBar(
        title: overviewAsync.maybeWhen(
          data: (data) => data == null
              ? const Text('Attendance')
              : TwoLineAppBarTitle(
                  title: 'Attendance',
                  subtitle: '${data.session.code} · ${data.session.hallDisplay}',
                ),
          orElse: () => const Text('Attendance'),
        ),
        actions: [
          if (overviewAsync.value != null)
            Padding(
              padding: const EdgeInsets.only(right: Gap.lg),
              child: IncrementalRadialTween(
                value: overviewAsync.value!.overallPresent,
                total: overviewAsync.value!.overallTotal,
                initialDelay: const Duration(milliseconds: 220),
                duration: const Duration(milliseconds: 850),
                builder: (_, _, _, animatedPercentage) => StatusBadge(
                  label: '$animatedPercentage%',
                  tone: BadgeTone.success,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: overviewAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn\'t load attendance',
              message: 'Check your connection and try again.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(enrolledRosterProvider(examId)),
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
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, 20, Gap.xl, Gap.xl),
                    children: [
                      // 1. Minimal Overall Attendance Card (RadialChartShape)
                      _OverallAttendanceCard(data: data),
                      const SizedBox(height: Gap.xl),

                      // 2. Section Attendances Heading
                      SectionLabel('By Section (${data.sections.length})'),
                      const SizedBox(height: Gap.md),

                      // 3. Minimal Section Radial Cards (RadialChartText)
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

  final AttendanceOverviewData data;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SectionLabel('Overall Attendance'),
                StatusBadge(
                  label: '${data.overallAbsent} Absent',
                  tone: data.overallAbsent > 0 ? BadgeTone.error : BadgeTone.neutral,
                ),
              ],
            ),
            const SizedBox(height: Gap.lg),
            RadialChartShape(
              value: data.overallPresent,
              total: data.overallTotal,
              label: 'Attendees',
              size: 196,
              barColor: AppColors.ink,
              initialDelay: const Duration(milliseconds: 220),
              duration: const Duration(milliseconds: 850),
            ),
            const SizedBox(height: Gap.lg),
            const Divider(),
            const SizedBox(height: Gap.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _MiniMetric(
                  label: 'Present',
                  value: '${data.overallPresent}',
                  valueColor: AppColors.success,
                ),
                _MiniMetric(
                  label: 'Absent',
                  value: '${data.overallAbsent}',
                  valueColor: data.overallAbsent > 0 ? AppColors.error : AppColors.ink,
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
      crossAxisAlignment: CrossAxisAlignment.start,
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
    final barColor = section.absent == 0 ? AppColors.success : AppColors.blue;
    const sweepDuration = Duration(milliseconds: 780);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.offWhite,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: AppColors.divider),
      ),
      child: Padding(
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
              '${section.absent} absent · ${section.total} enrolled',
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(fontSize: 11.5, color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}
