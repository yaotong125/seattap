import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../viewmodel/invigilator_home_viewmodel.dart';
import 'widgets/exam_widgets.dart';

class InvigilatorHomePage extends ConsumerWidget {
  const InvigilatorHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(invigilatorHomeViewModelProvider);
    final user = state.user;
    if (user == null) return const SizedBox.shrink();
    final vm = ref.read(invigilatorHomeViewModelProvider.notifier);

    return ExamHomeScaffold<InvigilatorHomeData>(
      user: user,
      now: state.now,
      dataAsync: state.exams,
      onRefresh: vm.refresh,
      onRetry: vm.retry,
      loadingSliver: const SliverToBoxAdapter(child: InvigilatorHomeSkeleton()),
      sliversBuilder: (data) => [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
          sliver: SliverList.list(children: [
            const SectionHeader(title: 'Current exam'),
            const SizedBox(height: Gap.sm),
            if (data.ongoing.isEmpty)
              const AppCard(
                child: EmptyState(
                  icon: Icons.event_available_outlined,
                  title: 'No exam in progress',
                  message: 'Your next session will appear here when it starts.',
                ),
              )
            else
              for (final e in data.ongoing) ...[
                OngoingExamCard(exam: e),
                const SizedBox(height: Gap.md),
              ],
            const SizedBox(height: Gap.xl),
            SectionHeader(
              title: 'Upcoming exams',
              actionLabel: data.hasUpcoming ? 'View All' : null,
              onAction: () => context.go(Routes.exams),
            ),
          ]),
        ),
        if (!data.hasUpcoming)
          const SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.event_note_outlined,
              title: 'No upcoming exams',
              message: 'Assigned sessions will show up here.',
            ),
          )
        else
          SliverList.separated(
            itemCount: data.upcomingPreview.length,
            separatorBuilder: (_, _) => const Divider(indent: Gap.xl, endIndent: Gap.xl),
            itemBuilder: (_, i) => ExamTile(exam: data.upcomingPreview[i], now: state.now),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Gap.xl)),
      ],
    );
  }
}
