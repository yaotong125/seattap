import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../viewmodel/exam_officer_dashboard_viewmodel.dart';
import 'widgets/exam_widgets.dart';

class ExamOfficerDashboardPage extends ConsumerWidget {
  const ExamOfficerDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(examOfficerDashboardViewModelProvider);
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    final vm = ref.read(examOfficerDashboardViewModelProvider.notifier);

    return ExamHomeScaffold<ExamOfficerDashboardData>(
      user: user,
      now: state.now,
      dataAsync: state.exams,
      onRefresh: vm.refresh,
      onRetry: vm.retry,
      loadingSliver: const SliverToBoxAdapter(child: ExamOfficerDashboardSkeleton()),
      sliversBuilder: (data) {
        const previewCap = 10;
        final visibleToday = data.todayExams.take(previewCap).toList();
        final hasMoreToday = data.todayExams.length > previewCap;
        return [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
            sliver: SliverList.list(children: [
              Row(
                children: [
                  Expanded(child: _StatCard(label: 'Today', value: data.todayExams.length)),
                  const SizedBox(width: Gap.md),
                  Expanded(child: _StatCard(label: 'Current', value: data.ongoingCount)),
                  const SizedBox(width: Gap.md),
                  Expanded(child: _StatCard(label: 'Invigilators', value: data.invigilatorCount)),
                ],
              ),
              const SizedBox(height: Gap.xl),
              SectionHeader(
                title: 'Today\'s exams',
                actionLabel: 'View All',
                onAction: () => context.go(Routes.examOfficerExams),
              ),
            ]),
          ),
          if (data.todayExams.isEmpty)
            SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.event_available_outlined,
                title: 'No exams today',
                message: '${Fmt.relativeDay(state.now, state.now)} is clear.',
              ),
            )
          else ...[
            SliverList.separated(
              itemCount: visibleToday.length,
              separatorBuilder: (_, _) => const Divider(indent: Gap.xl, endIndent: Gap.xl),
              itemBuilder: (_, i) => ExamTile(exam: visibleToday[i], now: state.now),
            ),
            if (hasMoreToday)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                  child: Center(
                    child: TextButton(
                      onPressed: () => context.go(Routes.examOfficerExams),
                      child: Text(
                        'Show all ${data.todayExams.length} exams',
                      ),
                    ),
                  ),
                ),
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: Gap.xl)),
        ];
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              '$value',
              style: t.headlineSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Gap.xs),
            Text(
              label,
              style: t.bodySmall,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
