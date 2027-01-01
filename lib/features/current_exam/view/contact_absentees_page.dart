import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../model/sprint2_models.dart';
import '../viewmodel/attendance_viewmodel.dart';

/// Absentee list with section tabs, search, pagination, and WhatsApp outreach.
class ContactAbsenteesPage extends ConsumerStatefulWidget {
  const ContactAbsenteesPage({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<ContactAbsenteesPage> createState() => _ContactAbsenteesPageState();
}

class _ContactAbsenteesPageState extends ConsumerState<ContactAbsenteesPage> {
  static const int _pageSize = 20;

  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _showSearch = false;
  int _visibleCount = _pageSize;
  String _lastFilterKey = '';

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      setState(() => _visibleCount += _pageSize);
    }
  }

  void _syncFilterKey(String key) {
    if (key != _lastFilterKey) {
      _lastFilterKey = key;
      _visibleCount = _pageSize;
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(0);
      }
    }
  }

  Future<void> _contactStudent(AbsenteeEntry entry, ExamSessionInfo session) async {
    final messenger = ScaffoldMessenger.of(context);
    if (entry.student.phoneNo.trim().isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('No phone number recorded for ${entry.student.name}.')),
        );
      return;
    }

    final opened = await ref
        .read(contactAbsenteesViewModelProvider(widget.examId).notifier)
        .contactViaWhatsApp(entry: entry, session: session);

    if (!opened && mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Couldn\'t open WhatsApp on this device.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(attendanceOverviewProvider(widget.examId));
    final filterState = ref.watch(contactAbsenteesViewModelProvider(widget.examId));
    final vm = ref.read(contactAbsenteesViewModelProvider(widget.examId).notifier);

    final filterKey = '${filterState.activeSectionKey}|${filterState.searchQuery.trim().toLowerCase()}';
    _syncFilterKey(filterKey);

    final loadedData = overviewAsync.value;
    final visibleList =
        loadedData == null ? const <AbsenteeEntry>[] : vm.filterAbsentees(loadedData.allAbsentees);

    return Scaffold(
      appBar: AppBar(
        shape: const Border(),
        title: const Text('Absentees'),
        actions: [
          IconButton(
            tooltip: _showSearch ? 'Hide search' : 'Search absentees',
            icon: Icon(_showSearch ? Icons.close : Icons.search_rounded, size: 20),
            onPressed: () {
              setState(() => _showSearch = !_showSearch);
              if (!_showSearch) {
                _searchCtrl.clear();
                vm.setSearchQuery('');
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: overviewAsync.when(
          loading: () => const ContactAbsenteesSkeleton(),
          error: (_, _) => Center(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn\'t load absentees',
              message: 'Check your connection and try again.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(enrolledRosterProvider(widget.examId)),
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

            final tabs = <(String key, String label, int count)>[
              ('all', 'All', data.allAbsentees.length),
              for (final s in data.sections)
                (s.sectionCode, s.sectionLabel, s.absentees.length),
            ];
            final shownCount = _visibleCount.clamp(0, visibleList.length);
            final hasMore = shownCount < visibleList.length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SectionHeaderTabBar(
                  tabs: tabs,
                  activeKey: filterState.activeSectionKey,
                  onSelect: (key) {
                    setState(() => _visibleCount = _pageSize);
                    vm.selectSection(key);
                  },
                ),
                if (_showSearch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
                    child: AppSearchBar(
                      fieldKey: const ValueKey('absentees-search-field'),
                      clearButtonKey: const ValueKey('absentees-search-clear'),
                      controller: _searchCtrl,
                      query: filterState.searchQuery,
                      hintText: 'Search name or Matric ID',
                      autofocus: true,
                      onChanged: (q) {
                        setState(() => _visibleCount = _pageSize);
                        vm.setSearchQuery(q);
                      },
                      onClear: () {
                        _searchCtrl.clear();
                        setState(() => _visibleCount = _pageSize);
                        vm.setSearchQuery('');
                      },
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () => ref.refresh(enrolledRosterProvider(widget.examId).future),
                    child: visibleList.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xxl, Gap.xl, Gap.xl),
                            children: [
                              filterState.searchQuery.trim().isNotEmpty
                                  ? const EmptyState(
                                      icon: Icons.search_off_rounded,
                                      title: 'No matching absentees',
                                      message: 'Try a different name, Matric ID, or section.',
                                    )
                                  : const EmptyState(
                                      icon: Icons.check_circle_outline_rounded,
                                      title: 'No absentees',
                                      message: 'All enrolled students here have checked in.',
                                    ),
                            ],
                          )
                        : ListView.builder(
                            controller: _scrollCtrl,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xl),
                            itemCount: shownCount + (hasMore ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index >= shownCount) {
                                return Padding(
                                  key: const ValueKey('absentees-load-more'),
                                  padding: const EdgeInsets.symmetric(vertical: Gap.md),
                                  child: Center(
                                    child: TextButton(
                                      onPressed: () {
                                        setState(() {
                                          _visibleCount = (_visibleCount + _pageSize)
                                              .clamp(0, visibleList.length);
                                        });
                                      },
                                      child: Text(
                                        'Load more (${visibleList.length - shownCount} remaining)',
                                      ),
                                    ),
                                  ),
                                );
                              }

                              final isFirst = index == 0;
                              final isLast = index == shownCount - 1;
                              final topRadius = isFirst
                                  ? const Radius.circular(Radii.card)
                                  : Radius.zero;
                              final bottomRadius = isLast
                                  ? const Radius.circular(Radii.card)
                                  : Radius.zero;

                              return DecoratedBox(
                                decoration: BoxDecoration(
                                  color: AppColors.white,
                                  borderRadius: BorderRadius.vertical(
                                    top: topRadius,
                                    bottom: bottomRadius,
                                  ),
                                  border: Border(
                                    left: const BorderSide(color: AppColors.border),
                                    right: const BorderSide(color: AppColors.border),
                                    top: isFirst
                                        ? const BorderSide(color: AppColors.border)
                                        : BorderSide.none,
                                    bottom: BorderSide(
                                      color: isLast ? AppColors.border : AppColors.divider,
                                    ),
                                  ),
                                  boxShadow: isFirst || isLast ? Shadows.level1 : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  child: _AbsenteeRow(
                                    entry: visibleList[index],
                                    showSectionTag: filterState.activeSectionKey == 'all',
                                    onWhatsAppTap: () =>
                                        _contactStudent(visibleList[index], data.session),
                                  ),
                                ),
                              );
                            },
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

class _SectionHeaderTabBar extends StatelessWidget {
  const _SectionHeaderTabBar({
    required this.tabs,
    required this.activeKey,
    required this.onSelect,
  });

  final List<(String key, String label, int count)> tabs;
  final String activeKey;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: Gap.lg),
              _StandardTabItem(
                label: tabs[i].$2,
                count: tabs[i].$3,
                isActive: tabs[i].$1 == activeKey,
                onTap: () => onSelect(tabs[i].$1),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StandardTabItem extends StatelessWidget {
  const _StandardTabItem({
    required this.label,
    required this.count,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                      color: isActive ? AppColors.ink : AppColors.gray,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: isActive
                          ? AppColors.action.withValues(alpha: 0.12)
                          : AppColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isActive ? AppColors.action : AppColors.gray,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isActive)
              Positioned(
                left: 2,
                right: 2,
                bottom: 0,
                child: Container(
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: AppColors.action,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AbsenteeRow extends StatelessWidget {
  const _AbsenteeRow({
    required this.entry,
    required this.showSectionTag,
    required this.onWhatsAppTap,
  });

  final AbsenteeEntry entry;
  final bool showSectionTag;
  final VoidCallback onWhatsAppTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final phoneText =
        entry.student.phoneNo.isEmpty ? 'No phone number' : entry.student.phoneNo;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          UserAvatar(name: entry.student.name, size: 36),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.student.name,
                        style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (showSectionTag) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(Radii.tag),
                        ),
                        child: Text(
                          entry.sectionLabel,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: AppColors.gray,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.student.matricId} · $phoneText',
                  style: t.bodySmall?.copyWith(color: AppColors.gray),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: Gap.sm),
          Semantics(
            button: true,
            label: 'WhatsApp ${entry.student.name}',
            child: InkWell(
              key: ValueKey('whatsapp-${entry.student.matricId}'),
              borderRadius: BorderRadius.circular(Radii.card),
              onTap: onWhatsAppTap,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: SvgPicture.asset(
                    'assets/icons/whatsapp-icon.svg',
                    width: 32,
                    height: 32,
                    semanticsLabel: 'WhatsApp',
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
