import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'common_widgets.dart';

/// Shared ring skeleton mimicking [RadialChartShape] and [RadialChartText].
class _SkeletonRing extends StatelessWidget {
  const _SkeletonRing({required this.size, required this.strokeWidth});

  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.surfaceMuted,
                width: strokeWidth,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SkeletonBox(width: size * 0.28, height: size * 0.14, radius: 6),
              const SizedBox(height: 6),
              SkeletonBox(width: size * 0.36, height: 11, radius: 4),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact tile skeleton matching [ExamTile] (48×52 date block + 2 text lines).
class _ExamTileSkeleton extends StatelessWidget {
  const _ExamTileSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.md),
      child: Row(
        children: [
          SkeletonBox(width: 48, height: 52, radius: Radii.card),
          SizedBox(width: Gap.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 190, height: 16, radius: 4),
                SizedBox(height: 6),
                SkeletonBox(width: 150, height: 12, radius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Matches [InvigilatorHomePage]: Current exam hero card + Upcoming exams tile list.
class InvigilatorHomeSkeleton extends StatelessWidget {
  const InvigilatorHomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('invigilator-home-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(
                height: 44,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SkeletonBox(width: 116, height: 18, radius: 4),
                ),
              ),
              const SizedBox(height: Gap.sm),
              const AppCard(
                padding: EdgeInsets.all(Gap.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SkeletonBox(width: 78, height: 12, radius: 4),
                        SkeletonBox(width: 110, height: 12, radius: 4),
                      ],
                    ),
                    SizedBox(height: Gap.md),
                    SkeletonBox(width: 220, height: 20, radius: 4),
                    SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        SkeletonBox(width: 16, height: 16, radius: 4),
                        SizedBox(width: Gap.xs),
                        SkeletonBox(width: 140, height: 14, radius: 4),
                      ],
                    ),
                    SizedBox(height: Gap.xl),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SkeletonBox(width: 100, height: 12, radius: 4),
                        SkeletonBox(width: 48, height: 14, radius: 4),
                      ],
                    ),
                    SizedBox(height: Gap.sm),
                    SkeletonBox(height: 8, radius: 4),
                  ],
                ),
              ),
              const SizedBox(height: Gap.xl),
              const SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonBox(width: 132, height: 18, radius: 4),
                    SkeletonBox(width: 58, height: 14, radius: 4),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const Divider(indent: Gap.xl, endIndent: Gap.xl),
          const _ExamTileSkeleton(),
        ],
        const SizedBox(height: Gap.xl),
      ],
    );
  }
}

/// Matches [ExamOfficerDashboardPage]: 3 horizontal stat cards + Today's exams tiles.
class ExamOfficerDashboardSkeleton extends StatelessWidget {
  const ExamOfficerDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('exam-officer-dashboard-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: Gap.md),
                    const Expanded(
                      child: AppCard(
                        padding: EdgeInsets.symmetric(
                          horizontal: Gap.md,
                          vertical: Gap.lg,
                        ),
                        child: Column(
                          children: [
                            SkeletonBox(width: 30, height: 24, radius: 4),
                            SizedBox(height: Gap.xs),
                            SkeletonBox(width: 54, height: 12, radius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: Gap.xl),
              const SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonBox(width: 118, height: 18, radius: 4),
                    SkeletonBox(width: 58, height: 14, radius: 4),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const Divider(indent: Gap.xl, endIndent: Gap.xl),
          const _ExamTileSkeleton(),
        ],
        const SizedBox(height: Gap.xl),
      ],
    );
  }
}

/// Matches [ExamsListPage]: day header bars + grouped [ExamTile] rows.
class ExamsListSkeleton extends StatelessWidget {
  const ExamsListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('exams-list-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: Gap.xl),
      children: const [
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.sm),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SkeletonBox(width: 64, height: 12, radius: 4),
          ),
        ),
        _ExamTileSkeleton(),
        _ExamTileSkeleton(),
        _ExamTileSkeleton(),
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.xl, Gap.xl, Gap.xl, Gap.sm),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SkeletonBox(width: 92, height: 12, radius: 4),
          ),
        ),
        _ExamTileSkeleton(),
        _ExamTileSkeleton(),
      ],
    );
  }
}

/// Matches [ExamDetailsPage]: status pill, course title, 4 InfoRows, and radial card.
class ExamDetailsSkeleton extends StatelessWidget {
  const ExamDetailsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('exam-details-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Gap.xl),
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: SkeletonBox(width: 72, height: 24, radius: Radii.pill),
        ),
        const SizedBox(height: Gap.lg),
        const SkeletonBox(width: 82, height: 12, radius: 4),
        const SizedBox(height: Gap.sm),
        const SkeletonBox(width: 240, height: 24, radius: 4),
        const SizedBox(height: Gap.xl),
        const Divider(),
        for (var i = 0; i < 4; i++)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Gap.md),
            child: Row(
              children: [
                SkeletonBox(width: 20, height: 20, radius: 4),
                SizedBox(width: Gap.lg),
                SkeletonBox(width: 76, height: 14, radius: 4),
                Spacer(),
                SkeletonBox(width: 112, height: 14, radius: 4),
              ],
            ),
          ),
        const Divider(),
        const SizedBox(height: Gap.xl),
        const AppCard(
          padding: EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SkeletonBox(width: 92, height: 12, radius: 4),
                  SkeletonBox(width: 96, height: 22, radius: Radii.pill),
                ],
              ),
              SizedBox(height: Gap.lg),
              _SkeletonRing(size: 188, strokeWidth: 26),
              SizedBox(height: Gap.lg),
              Divider(),
              SizedBox(height: Gap.md),
              SkeletonBox(width: 150, height: 12, radius: 4),
            ],
          ),
        ),
      ],
    );
  }
}

/// Matches [CurrentExamPage] and [AllocateSeatsPage] in portrait or landscape.
class SeatMapPageSkeleton extends StatelessWidget {
  const SeatMapPageSkeleton({
    super.key,
    this.showSearchBar = false,
    this.showBottomNav = false,
    this.showBottomAssignBar = false,
    this.isLandscape = false,
  });

  final bool showSearchBar;
  final bool showBottomNav;
  final bool showBottomAssignBar;
  final bool isLandscape;

  @override
  Widget build(BuildContext context) {
    final rows = isLandscape ? 4 : 6;
    const cols = 4;

    return Column(
      key: ValueKey(
        isLandscape ? 'seat-map-landscape-skeleton' : 'seat-map-skeleton',
      ),
      children: [
        if (!isLandscape && showSearchBar)
          const Padding(
            padding: EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
            child: SkeletonBox(height: 48, radius: Radii.pill),
          ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(Gap.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SkeletonBox(width: 224, height: 30, radius: Radii.input),
                  const SizedBox(height: Gap.lg),
                  for (var r = 0; r < rows; r++) ...[
                    if (r > 0) const SizedBox(height: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var c = 0; c < cols; c++) ...[
                          if (c == 2)
                            const SizedBox(width: 24)
                          else if (c > 0)
                            const SizedBox(width: 10),
                          const SkeletonBox(
                            width: 40,
                            height: 40,
                            radius: Radii.input,
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (!isLandscape && showBottomNav)
          Container(
            height: 74 + MediaQuery.paddingOf(context).bottom,
            padding: EdgeInsets.fromLTRB(
              Gap.xxl,
              Gap.sm,
              Gap.xxl,
              Gap.sm + MediaQuery.paddingOf(context).bottom,
            ),
            decoration: const BoxDecoration(
              color: AppColors.white,
              border: Border(top: BorderSide(color: AppColors.divider)),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SkeletonBox(width: 22, height: 22, radius: 4),
                    SizedBox(height: 6),
                    SkeletonBox(width: 58, height: 10, radius: 4),
                  ],
                ),
                SkeletonCircle(size: 52),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SkeletonBox(width: 22, height: 22, radius: 4),
                    SizedBox(height: 6),
                    SkeletonBox(width: 40, height: 10, radius: 4),
                  ],
                ),
              ],
            ),
          ),
        if (!isLandscape && showBottomAssignBar)
          Container(
            height: 76 + MediaQuery.paddingOf(context).bottom,
            padding: EdgeInsets.fromLTRB(
              Gap.xl,
              14,
              Gap.xl,
              14 + MediaQuery.paddingOf(context).bottom,
            ),
            decoration: const BoxDecoration(
              color: AppColors.white,
              border: Border(top: BorderSide(color: AppColors.divider)),
            ),
            child: const SkeletonBox(height: 48, radius: Radii.button),
          ),
      ],
    );
  }
}

/// Matches `_SectionStudentList` inside [AllocateSeatsPage]'s student sheet.
class StudentListSkeleton extends StatelessWidget {
  const StudentListSkeleton({super.key, this.itemCount = 5});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('student-list-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: itemCount,
      separatorBuilder: (_, _) =>
          const Divider(height: 1, indent: Gap.xl, endIndent: Gap.xl),
      itemBuilder: (_, _) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: Gap.xl, vertical: 10),
        child: Row(
          children: [
            SkeletonCircle(size: 36),
            SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 14, radius: 4),
                  SizedBox(height: 6),
                  SkeletonBox(width: 82, height: 11, radius: 4),
                ],
              ),
            ),
            SkeletonBox(width: 24, height: 24, radius: Radii.tag),
          ],
        ),
      ),
    );
  }
}

/// Matches [AttendancePage]: Overall radial card + 2-column section cards + bottom CTA.
class AttendanceSkeleton extends StatelessWidget {
  const AttendanceSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('attendance-skeleton'),
      children: [
        Expanded(
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(Gap.xl, 20, Gap.xl, Gap.xl),
            children: [
              const AppCard(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SkeletonBox(width: 138, height: 12, radius: 4),
                        SkeletonBox(width: 44, height: 22, radius: Radii.pill),
                      ],
                    ),
                    SizedBox(height: Gap.lg),
                    _SkeletonRing(size: 196, strokeWidth: 28),
                    SizedBox(height: Gap.lg),
                    Divider(),
                    SizedBox(height: Gap.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _MiniMetricSkeleton(),
                        _MiniMetricSkeleton(),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.xl),
              const Align(
                alignment: Alignment.centerLeft,
                child: SkeletonBox(width: 84, height: 12, radius: 4),
              ),
              const SizedBox(height: Gap.md),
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
                      for (var i = 0; i < 4; i++)
                        SizedBox(
                          width: cardWidth,
                          child: const AppCard(
                            padding: EdgeInsets.all(Gap.lg),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    SkeletonBox(width: 68, height: 14, radius: 4),
                                    SkeletonBox(width: 30, height: 12, radius: 4),
                                  ],
                                ),
                                SizedBox(height: Gap.md),
                                _SkeletonRing(size: 118, strokeWidth: 10),
                                SizedBox(height: Gap.md),
                                SkeletonBox(width: 64, height: 11, radius: 4),
                              ],
                            ),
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
          child: const Padding(
            padding: EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.lg),
            child: SkeletonBox(height: 48, radius: Radii.button),
          ),
        ),
      ],
    );
  }
}

class _MiniMetricSkeleton extends StatelessWidget {
  const _MiniMetricSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SkeletonBox(width: 34, height: 18, radius: 4),
        SizedBox(height: 6),
        SkeletonBox(width: 52, height: 11, radius: 4),
      ],
    );
  }
}

/// Matches [ContactAbsenteesPage]: horizontal section tabs + card of absentee rows.
class ContactAbsenteesSkeleton extends StatelessWidget {
  const ContactAbsenteesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('contact-absentees-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
          decoration: const BoxDecoration(
            color: AppColors.white,
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: const Row(
            children: [
              SkeletonBox(width: 48, height: 14, radius: 4),
              SizedBox(width: 22),
              SkeletonBox(width: 78, height: 14, radius: 4),
              SizedBox(width: 22),
              SkeletonBox(width: 78, height: 14, radius: 4),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xl),
            children: [
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const Divider(),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            SkeletonCircle(size: 36),
                            SizedBox(width: Gap.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SkeletonBox(width: 146, height: 14, radius: 4),
                                  SizedBox(height: 6),
                                  SkeletonBox(width: 170, height: 11, radius: 4),
                                ],
                              ),
                            ),
                            SizedBox(width: Gap.sm),
                            SkeletonCircle(size: 32),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Matches [ChatRoomPage]: day divider pill, bottom-anchored message bubbles & pill composer.
class ChatRoomSkeleton extends StatelessWidget {
  const ChatRoomSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('chat-room-skeleton'),
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.lg, Gap.md, Gap.md),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: SkeletonBox(width: 68, height: 22, radius: Radii.pill),
                ),
                const SizedBox(height: Gap.lg),
                const _ChatBubbleSkeleton(isSentByMe: false, width: 220, height: 54),
                const SizedBox(height: 6),
                const _ChatBubbleSkeleton(
                  isSentByMe: false,
                  width: 180,
                  height: 38,
                  showAvatar: false,
                ),
                const SizedBox(height: Gap.md),
                const _ChatBubbleSkeleton(isSentByMe: true, width: 196, height: 42),
                const SizedBox(height: Gap.md),
                const _ChatBubbleSkeleton(isSentByMe: false, width: 236, height: 60),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
          child: Row(
            children: [
              SkeletonCircle(size: 32),
              SizedBox(width: Gap.sm),
              Expanded(child: SkeletonBox(height: 44, radius: Radii.pill)),
              SizedBox(width: Gap.sm),
              SkeletonCircle(size: 32),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChatBubbleSkeleton extends StatelessWidget {
  const _ChatBubbleSkeleton({
    required this.isSentByMe,
    required this.width,
    required this.height,
    this.showAvatar = true,
  });

  final bool isSentByMe;
  final double width;
  final double height;
  final bool showAvatar;

  @override
  Widget build(BuildContext context) {
    if (isSentByMe) {
      return Align(
        alignment: Alignment.centerRight,
        child: SkeletonBox(width: width, height: height, radius: 14),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showAvatar)
          const SkeletonCircle(size: 28)
        else
          const SizedBox(width: 28),
        const SizedBox(width: Gap.sm),
        Flexible(child: SkeletonBox(width: width, height: height, radius: 14)),
      ],
    );
  }
}

/// Matches [NotificationsPage]: divided rows with 38×38 icon block + title/body/time lines.
class NotificationsSkeleton extends StatelessWidget {
  const NotificationsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      key: const ValueKey('notifications-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 6,
      separatorBuilder: (_, _) =>
          const Divider(indent: Gap.xl, endIndent: Gap.xl),
      itemBuilder: (_, _) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(width: 38, height: 38, radius: Radii.input),
            SizedBox(width: Gap.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 170, height: 14, radius: 4),
                  SizedBox(height: 6),
                  SkeletonBox(height: 12, radius: 4),
                  SizedBox(height: 6),
                  SkeletonBox(width: 96, height: 10, radius: 4),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Matches [ProfilePage]: centered 88px avatar, name, role badge, and 3 InfoRows.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('profile-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Gap.xl),
      children: [
        const Center(child: SkeletonCircle(size: 88)),
        const SizedBox(height: Gap.lg),
        const Center(child: SkeletonBox(width: 168, height: 22, radius: 4)),
        const SizedBox(height: Gap.sm),
        const Center(child: SkeletonBox(width: 92, height: 24, radius: Radii.pill)),
        const SizedBox(height: Gap.xxl),
        const Divider(),
        for (var i = 0; i < 3; i++)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Gap.md),
            child: Row(
              children: [
                SkeletonBox(width: 20, height: 20, radius: 4),
                SizedBox(width: Gap.lg),
                SkeletonBox(width: 72, height: 14, radius: 4),
                Spacer(),
                SkeletonBox(width: 124, height: 14, radius: 4),
              ],
            ),
          ),
        const Divider(),
      ],
    );
  }
}

/// Matches [EditProfilePage]: avatar picker, form inputs, account rows, and CTA button.
class EditProfileSkeleton extends StatelessWidget {
  const EditProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('edit-profile-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(Gap.xl),
      children: const [
        Center(child: SkeletonCircle(size: 88)),
        SizedBox(height: Gap.md),
        Center(child: SkeletonBox(width: 100, height: 14, radius: 4)),
        SizedBox(height: Gap.xl),
        SkeletonBox(width: 72, height: 12, radius: 4),
        SizedBox(height: Gap.sm),
        SkeletonBox(height: 48, radius: Radii.input),
        SizedBox(height: Gap.lg),
        SkeletonBox(width: 96, height: 12, radius: 4),
        SizedBox(height: Gap.sm),
        SkeletonBox(height: 48, radius: Radii.input),
        SizedBox(height: Gap.xxl),
        SkeletonBox(height: 48, radius: Radii.button),
      ],
    );
  }
}
