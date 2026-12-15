import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../model/sprint2_models.dart';
import '../viewmodel/attendance_viewmodel.dart';

/// Row 2: `Contact Absentees` screen with minimal section header tabs
/// (`All`, `Section 01`…) and WhatsApp deep-link contact buttons.
class ContactAbsenteesPage extends ConsumerStatefulWidget {
  const ContactAbsenteesPage({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<ContactAbsenteesPage> createState() => _ContactAbsenteesPageState();
}

class _ContactAbsenteesPageState extends ConsumerState<ContactAbsenteesPage> {
  final _searchCtrl = TextEditingController();
  bool _showSearch = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
    final t = Theme.of(context).textTheme;
    final overviewAsync = ref.watch(attendanceOverviewProvider(widget.examId));
    final filterState = ref.watch(contactAbsenteesViewModelProvider(widget.examId));
    final vm = ref.read(contactAbsenteesViewModelProvider(widget.examId).notifier);

    return Scaffold(
      appBar: AppBar(
        shape: const Border(),
        title: overviewAsync.maybeWhen(
          data: (data) => data == null
              ? const Text('Contact Absentees')
              : TwoLineAppBarTitle(
                  title: 'Contact Absentees',
                  subtitle: '${data.session.code} · ${data.session.hallDisplay}',
                ),
          orElse: () => const Text('Contact Absentees'),
        ),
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
          if (overviewAsync.value != null)
            Padding(
              padding: const EdgeInsets.only(right: Gap.lg),
              child: StatusBadge(
                label: '${overviewAsync.value!.allAbsentees.length} Absent',
                tone: overviewAsync.value!.allAbsentees.isEmpty
                    ? BadgeTone.success
                    : BadgeTone.error,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: overviewAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn\'t load absentees',
              message: 'Check your connection and try again.',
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

            final tabs = <(String key, String label)>[
              ('all', 'All'),
              for (final s in data.sections) (s.sectionCode, s.sectionLabel),
            ];
            final visible = vm.filterAbsentees(data.allAbsentees);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Minimal Section Header Tab Bar
                _SectionHeaderTabBar(
                  tabs: tabs,
                  activeKey: filterState.activeSectionKey,
                  onSelect: vm.selectSection,
                ),
                if (_showSearch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      onChanged: vm.setSearchQuery,
                      decoration: const InputDecoration(
                        hintText: 'Search by student name or Matric ID…',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, 18, Gap.xl, Gap.xl),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Tap WhatsApp to contact an absentee.',
                              style: t.bodySmall?.copyWith(color: AppColors.gray),
                            ),
                          ),
                          Text(
                            '${visible.length} absent',
                            style: t.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: AppColors.grayTertiary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.md),
                      if (visible.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: Gap.xl),
                          child: filterState.searchQuery.trim().isNotEmpty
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
                        )
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.offWhite,
                            borderRadius: BorderRadius.circular(Radii.card),
                            border: Border.all(color: AppColors.divider),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                            child: Column(
                              children: [
                                for (var i = 0; i < visible.length; i++) ...[
                                  if (i > 0) const Divider(),
                                  _AbsenteeRow(
                                    entry: visible[i],
                                    showSectionTag: filterState.activeSectionKey == 'all',
                                    onWhatsAppTap: () =>
                                        _contactStudent(visible[i], data.session),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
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

  final List<(String key, String label)> tabs;
  final String activeKey;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++) ...[
              if (i > 0) const SizedBox(width: 22),
              _MinimalTabItem(
                label: tabs[i].$2,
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

class _MinimalTabItem extends StatelessWidget {
  const _MinimalTabItem({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                  color: isActive ? AppColors.ink : AppColors.gray,
                ),
              ),
            ),
            if (isActive)
              Positioned(
                left: 2,
                right: 2,
                bottom: 0,
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    color: AppColors.ink,
                    borderRadius: BorderRadius.circular(1),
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
                          borderRadius: BorderRadius.circular(4),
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
              borderRadius: BorderRadius.circular(10),
              onTap: onWhatsAppTap,
              child: SizedBox(
                width: 42,
                height: 42,
                child: Center(
                  child: Image.asset(
                    'assets/icons/whatsapp-icon.png',
                    width: 34,
                    height: 34,
                    semanticLabel: 'WhatsApp',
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
