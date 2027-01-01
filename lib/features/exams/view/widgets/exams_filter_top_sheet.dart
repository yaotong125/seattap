import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/common_widgets.dart';
import '../../viewmodel/exams_list_viewmodel.dart';

/// Slide-down filter sheet with status, date, venue, and sort options plus
/// a live matching count on the Apply button.
Future<ExamsFilterCriteria?> showExamsFilterTopSheet({
  required BuildContext context,
  required ExamsFilterCriteria initialFilter,
  required List<String> availableVenues,
  required int Function(ExamsFilterCriteria draft) countMatches,
  required DateTime now,
}) {
  return showGeneralDialog<ExamsFilterCriteria>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss filters',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: AppMotion.of(context, AppMotion.normal),
    pageBuilder: (dialogCtx, _, _) => _ExamsFilterTopSheet(
      initialFilter: initialFilter,
      availableVenues: availableVenues,
      countMatches: countMatches,
      now: now,
    ),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
}

class _ExamsFilterTopSheet extends StatefulWidget {
  const _ExamsFilterTopSheet({
    required this.initialFilter,
    required this.availableVenues,
    required this.countMatches,
    required this.now,
  });

  final ExamsFilterCriteria initialFilter;
  final List<String> availableVenues;
  final int Function(ExamsFilterCriteria draft) countMatches;
  final DateTime now;

  @override
  State<_ExamsFilterTopSheet> createState() => _ExamsFilterTopSheetState();
}

class _ExamsFilterTopSheetState extends State<_ExamsFilterTopSheet> {
  static final _dateFmt = DateFormat('d MMM yyyy');
  late ExamsFilterCriteria _draft = widget.initialFilter;

  Future<void> _pickCustomDate() async {
    final base = _draft.customDate ?? widget.now;
    final startOfToday = DateTime(widget.now.year, widget.now.month, widget.now.day);
    final initial = base.isBefore(startOfToday) ? startOfToday : base;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: startOfToday,
      lastDate: startOfToday.add(const Duration(days: 365 * 2)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _draft = _draft.copyWith(
        datePreset: ExamFilterDatePreset.custom,
        customDate: picked,
      );
    });
  }

  void _toggleVenue(String venue) {
    final next = Set<String>.of(_draft.selectedVenues);
    if (!next.add(venue)) {
      next.remove(venue);
    }
    setState(() => _draft = _draft.copyWith(selectedVenues: next));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final liveCount = widget.countMatches(_draft);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: maxHeight),
        child: Material(
          color: AppColors.white,
          elevation: 0,
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(Radii.sheet),
          ),
          clipBehavior: Clip.antiAlias,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(Radii.sheet),
              ),
              boxShadow: Shadows.level3,
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.sm, Gap.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Filter Exams',
                            style: t.titleLarge?.copyWith(color: AppColors.ink),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('exams-filter-close-btn'),
                          tooltip: 'Close filters',
                          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionLabel('Status'),
                          const SizedBox(height: Gap.sm),
                          Wrap(
                            spacing: Gap.sm,
                            runSpacing: Gap.sm,
                            children: [
                              for (final s in ExamFilterStatus.values)
                                _CoralFilterChip(
                                  key: ValueKey('filter-status-${s.name}'),
                                  label: s.label,
                                  selected: _draft.status == s,
                                  onTap: () => setState(
                                    () => _draft = _draft.copyWith(status: s),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: Gap.xl),

                          const SectionLabel('Date'),
                          const SizedBox(height: Gap.sm),
                          Wrap(
                            spacing: Gap.sm,
                            runSpacing: Gap.sm,
                            children: [
                              for (final d in ExamFilterDatePreset.values)
                                _CoralFilterChip(
                                  key: ValueKey('filter-date-${d.name}'),
                                  label: d == ExamFilterDatePreset.custom &&
                                          _draft.datePreset == ExamFilterDatePreset.custom &&
                                          _draft.customDate != null
                                      ? _dateFmt.format(_draft.customDate!)
                                      : d.label,
                                  icon: d == ExamFilterDatePreset.custom
                                      ? Icons.calendar_today_outlined
                                      : null,
                                  selected: _draft.datePreset == d,
                                  onTap: () {
                                    if (d == ExamFilterDatePreset.custom) {
                                      _pickCustomDate();
                                    } else {
                                      setState(() {
                                        _draft = _draft.copyWith(
                                          datePreset: d,
                                          clearCustomDate: true,
                                        );
                                      });
                                    }
                                  },
                                ),
                            ],
                          ),

                          if (widget.availableVenues.isNotEmpty) ...[
                            const SizedBox(height: Gap.xl),
                            const SectionLabel('Venue'),
                            const SizedBox(height: Gap.sm),
                            Wrap(
                              spacing: Gap.sm,
                              runSpacing: Gap.sm,
                              children: [
                                for (final venue in widget.availableVenues)
                                  _CoralFilterChip(
                                    key: ValueKey('filter-venue-$venue'),
                                    label: venue,
                                    selected: _draft.selectedVenues.contains(venue),
                                    onTap: () => _toggleVenue(venue),
                                  ),
                              ],
                            ),
                          ],

                          const SizedBox(height: Gap.xl),
                          const SectionLabel('Sort By'),
                          const SizedBox(height: Gap.sm),
                          Wrap(
                            spacing: Gap.sm,
                            runSpacing: Gap.sm,
                            children: [
                              for (final order in ExamSortOrder.values)
                                _CoralFilterChip(
                                  key: ValueKey('filter-sort-${order.name}'),
                                  label: order.label,
                                  selected: _draft.sortOrder == order,
                                  onTap: () => setState(
                                    () => _draft = _draft.copyWith(sortOrder: order),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.lg),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            key: const ValueKey('exams-filter-reset-btn'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: () {
                              setState(() => _draft = const ExamsFilterCriteria());
                            },
                            child: const Text('Reset'),
                          ),
                        ),
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: FilledButton(
                            key: const ValueKey('exams-filter-apply-btn'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: () => Navigator.of(context).pop(_draft),
                            child: Text('Apply ($liveCount)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoralFilterChip extends StatelessWidget {
  const _CoralFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.white : AppColors.ink;
    return Material(
      color: selected ? AppColors.ink : AppColors.white,
      shape: StadiumBorder(
        side: selected
            ? BorderSide.none
            : const BorderSide(color: AppColors.border, width: 1),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
