import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../../core/widgets/skeleton_screens.dart';
import '../model/exam_ai_inference_service.dart';
import '../model/exam_import_file_picker.dart';
import '../model/exam_import_parser.dart';
import '../model/pdf_ocr_service.dart';
import '../viewmodel/exams_list_viewmodel.dart';
import 'import_exam_preview_page.dart';
import 'widgets/exam_widgets.dart';
import 'widgets/exams_filter_top_sheet.dart';

/// Chronological exam schedule with search, top-sheet filters, pull-to-refresh,
/// and pagination. Shared by Invigilator and Exam Officer roles.
class ExamsListPage extends ConsumerStatefulWidget {
  const ExamsListPage({super.key});

  @override
  ConsumerState<ExamsListPage> createState() => _ExamsListPageState();
}

class _ExamsListPageState extends ConsumerState<ExamsListPage> {
  static final _chipDateFmt = DateFormat('d MMM yyyy');
  final ScrollController _scrollCtrl = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isImporting = false;
  String? _importStatus;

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
      ref.read(examsListViewModelProvider.notifier).loadMore();
    }
  }

  Future<void> _openFilterDrawer(ExamsListState state) async {
    FocusScope.of(context).unfocus();
    final vm = ref.read(examsListViewModelProvider.notifier);
    final result = await showExamsFilterTopSheet(
      context: context,
      initialFilter: state.filter,
      availableVenues: state.availableVenues,
      countMatches: vm.countMatches,
      now: state.now,
    );
    if (result != null && mounted) {
      vm.applyFilter(result);
    }
  }

  Future<void> _handleImportExam() async {
    if (_isImporting) return;
    final messenger = ScaffoldMessenger.of(context);

    PickedImportFile? picked;
    try {
      picked = await ref.read(examImportFilePickerProvider).pickFile();
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('File upload failed. Please try selecting the file again.'),
        ),
      );
      return;
    }

    if (picked == null || !mounted) return;

    setState(() {
      _isImporting = true;
      _importStatus = 'Preparing file…';
    });
    ExamImportParseResult parsed;
    try {
      parsed = await ExamImportParser.parseFile(
        fileName: picked.name,
        bytes: picked.bytes,
        pdfProcessor: ref.read(pdfDocumentProcessorProvider),
        aiService: ref.read(examScheduleAiServiceProvider),
        onProgress: (status) {
          if (mounted) setState(() => _importStatus = status);
        },
      );
    } finally {
      if (mounted) {
        setState(() {
          _isImporting = false;
          _importStatus = null;
        });
      }
    }

    if (!mounted) return;
    switch (parsed) {
      case ExamImportUnsupportedFormat(:final message):
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      case ExamImportValidationFailed(:final message):
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      case ExamImportSuccess(:final fileName, :final formatLabel, :final exams):
        final imported = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => ImportExamPreviewPage(
              fileName: fileName,
              formatLabel: formatLabel,
              exams: exams,
            ),
          ),
        );
        if (imported == true && mounted) {
          await ref.read(examsListViewModelProvider.notifier).refresh();
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(examsListViewModelProvider);
    final vm = ref.read(examsListViewModelProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(state.title),
        automaticallyImplyLeading: false,
      ),
      floatingActionButton: state.isExamOfficer
          ? FloatingActionButton(
              key: const ValueKey('exam-officer-import-btn'),
              tooltip: 'Import exams (CSV, Excel, PDF)',
              backgroundColor: AppColors.action,
              foregroundColor: AppColors.white,
              elevation: 2,
              onPressed: _isImporting ? null : _handleImportExam,
              child: _isImporting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.white,
                      ),
                    )
                  : const Icon(Icons.file_upload_outlined),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.sm),
            child: Row(
              children: [
                Expanded(
                  child: AppSearchBar(
                    fieldKey: const ValueKey('exams-search-field'),
                    clearButtonKey: const ValueKey('exams-search-clear'),
                    controller: _searchCtrl,
                    query: state.searchQuery,
                    hintText: 'Search course, venue, or section',
                    onChanged: vm.setSearchQuery,
                    onClear: () {
                      _searchCtrl.clear();
                      vm.setSearchQuery('');
                      FocusScope.of(context).unfocus();
                    },
                  ),
                ),
                const SizedBox(width: Gap.sm),
                _FilterDrawerButton(
                  activeCount: state.filter.activeFilterCount,
                  onTap: () => _openFilterDrawer(state),
                ),
              ],
            ),
          ),
          if (!state.filter.isDefault)
            _ActiveFilterStrip(
              filter: state.filter,
              dateFmt: _chipDateFmt,
              onRemoveStatus: vm.clearStatusFilter,
              onRemoveDate: vm.clearDateFilter,
              onRemoveVenue: vm.removeVenueFilter,
              onRemoveSort: vm.clearSortOrder,
              onResetAll: vm.resetFilters,
            ),
          if (_isImporting && _importStatus != null)
            Padding(
              key: const ValueKey('exams-import-progress-banner'),
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.xs, Gap.xl, Gap.sm),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.md,
                  vertical: Gap.sm,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(Radii.input),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.action,
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: Text(
                        _importStatus!,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.ink),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: state.rows.when(
              skipLoadingOnRefresh: true,
              loading: () => const ExamsListSkeleton(),
              error: (_, _) => Center(child: ExamsErrorState(onRetry: vm.retry)),
              data: (rows) {
                if (rows.isEmpty) {
                  if (state.hasActiveSearchOrFilter) {
                    return Center(
                      child: EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching exams',
                        message: 'Try a different search term or adjust your filters.',
                        actionLabel: 'Clear filters',
                        onAction: () {
                          _searchCtrl.clear();
                          vm.clearAllSearchAndFilters();
                        },
                      ),
                    );
                  }
                  return const Center(
                    child: EmptyState(
                      icon: Icons.event_note_outlined,
                      title: 'No exams scheduled',
                      message: 'Upcoming sessions will appear here.',
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: vm.refresh,
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      bottom: state.isExamOfficer ? 92 : Gap.xl,
                    ),
                    itemCount: rows.length + (state.hasMore ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= rows.length) {
                        return Padding(
                          key: const ValueKey('exams-load-more'),
                          padding: const EdgeInsets.symmetric(vertical: Gap.md),
                          child: Center(
                            child: TextButton(
                              onPressed: vm.loadMore,
                              child: const Text('Load more'),
                            ),
                          ),
                        );
                      }
                      return switch (rows[i]) {
                        ExamDayHeaderRow(:final label) => Padding(
                            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.sm),
                            child: Text(
                              label.toUpperCase(),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: AppColors.gray, letterSpacing: 0.4),
                            ),
                          ),
                        ExamItemRow(:final exam) => ExamTile(exam: exam, now: state.now),
                      };
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterDrawerButton extends StatelessWidget {
  const _FilterDrawerButton({
    required this.activeCount,
    required this.onTap,
  });

  final int activeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasFilters = activeCount > 0;
    return Semantics(
      button: true,
      label: hasFilters ? 'Filter exams, $activeCount active' : 'Filter exams',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(
                color: hasFilters ? AppColors.ink : AppColors.border,
                width: hasFilters ? 1.5 : 1,
              ),
              boxShadow: Shadows.level1,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: const ValueKey('exams-filter-btn'),
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.tune_rounded,
                    size: 20,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
          if (hasFilters)
            Positioned(
              top: -2,
              right: -2,
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('exams-filter-count-badge'),
                  constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: AppColors.action,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    border: Border.all(color: AppColors.white, width: 1.5),
                  ),
                  child: Center(
                    child: Text(
                      '$activeCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.white,
                        height: 1.0,
                      ),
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

class _ActiveFilterStrip extends StatelessWidget {
  const _ActiveFilterStrip({
    required this.filter,
    required this.dateFmt,
    required this.onRemoveStatus,
    required this.onRemoveDate,
    required this.onRemoveVenue,
    required this.onRemoveSort,
    required this.onResetAll,
  });

  final ExamsFilterCriteria filter;
  final DateFormat dateFmt;
  final VoidCallback onRemoveStatus;
  final VoidCallback onRemoveDate;
  final ValueChanged<String> onRemoveVenue;
  final VoidCallback onRemoveSort;
  final VoidCallback onResetAll;

  @override
  Widget build(BuildContext context) {
    final chips = <(String label, VoidCallback onRemove)>[
      if (filter.status != ExamFilterStatus.all)
        (filter.status.label, onRemoveStatus),
      if (filter.datePreset != ExamFilterDatePreset.all)
        (
          filter.datePreset == ExamFilterDatePreset.custom && filter.customDate != null
              ? dateFmt.format(filter.customDate!)
              : filter.datePreset.label,
          onRemoveDate,
        ),
      for (final v in filter.selectedVenues) (v, () => onRemoveVenue(v)),
      if (filter.sortOrder != ExamSortOrder.earliestFirst)
        (filter.sortOrder.label, onRemoveSort),
    ];

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: Gap.sm),
            _RemovableActiveChip(
              label: chips[i].$1,
              onRemove: chips[i].$2,
            ),
          ],
          const SizedBox(width: Gap.sm),
          Center(
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onResetAll,
              child: const Text(
                'Reset',
                style: TextStyle(fontSize: 12, color: AppColors.action),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemovableActiveChip extends StatelessWidget {
  const _RemovableActiveChip({
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(Radii.pill),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.pill),
          onTap: onRemove,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.white,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.close_rounded, size: 14, color: AppColors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
