import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../current_exam/model/sprint2_models.dart';
import '../model/exam_import_parser.dart';
import '../model/exam_repository.dart';
import 'import_exam_success_page.dart';

/// Preview screen for reviewing extracted exams before saving them to Firestore.
/// Back or Cancel returns to Exams; Confirm saves the records and shows [ImportExamSuccessPage].
class ImportExamPreviewPage extends ConsumerStatefulWidget {
  const ImportExamPreviewPage({
    super.key,
    required this.fileName,
    required this.formatLabel,
    required this.exams,
  });

  final String fileName;
  final String formatLabel;
  final List<ImportedExamRecord> exams;

  @override
  ConsumerState<ImportExamPreviewPage> createState() => _ImportExamPreviewPageState();
}

class _ImportExamPreviewPageState extends ConsumerState<ImportExamPreviewPage> {
  static const int _pageSize = 20;
  static final _dateFmt = DateFormat('EEE, d MMM yyyy');
  final ScrollController _scrollCtrl = ScrollController();
  int _visibleCount = _pageSize;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients || _visibleCount >= widget.exams.length) return;
    final pos = _scrollCtrl.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      setState(() {
        _visibleCount = (_visibleCount + _pageSize).clamp(0, widget.exams.length);
      });
    }
  }

  Future<void> _confirmImport() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final count = await ref.read(examRepositoryProvider).importExams(widget.exams);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement<bool, void>(
        MaterialPageRoute(
          builder: (_) => ImportExamSuccessPage(
            importedCount: count,
            fileName: widget.fileName,
            formatLabel: widget.formatLabel,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not import exams right now. Please check your connection and try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final examCount = widget.exams.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Preview'),
        leading: IconButton(
          key: const ValueKey('import-preview-back-btn'),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.md),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(Radii.card),
                  border: Border.all(color: AppColors.divider),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.description_outlined, size: 22, color: AppColors.ink),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.fileName,
                            style: t.titleMedium?.copyWith(fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.formatLabel} · $examCount ${examCount == 1 ? 'exam' : 'exams'} detected',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Builder(
                builder: (context) {
                  final shownCount = _visibleCount.clamp(0, widget.exams.length);
                  final hasMore = shownCount < widget.exams.length;
                  return ListView.separated(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.xl),
                    itemCount: shownCount + (hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: Gap.md),
                    itemBuilder: (context, index) {
                      if (index >= shownCount) {
                        return Padding(
                          key: const ValueKey('import-preview-load-more'),
                          padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                          child: Center(
                            child: TextButton(
                              onPressed: () {
                                setState(() {
                                  _visibleCount =
                                      (_visibleCount + _pageSize).clamp(0, widget.exams.length);
                                });
                              },
                              child: Text('Load more (${widget.exams.length - shownCount} remaining)'),
                            ),
                          ),
                        );
                      }
                      final item = widget.exams[index];
                      final sectionLabels = item.sections.isEmpty
                          ? 'All Sections'
                          : item.sections.map(formatSectionLabel).join(', ');
                      return AppCard(
                        padding: const EdgeInsets.all(Gap.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                StatusBadge(label: item.courseCodesDisplay, tone: BadgeTone.info),
                                const Spacer(),
                                Text(
                                  '${item.totalSeats} seats',
                                  style: t.bodySmall?.copyWith(color: AppColors.gray),
                                ),
                              ],
                            ),
                            const SizedBox(height: Gap.sm),
                            Text(
                              item.courseName,
                              style: t.titleMedium,
                            ),
                            const SizedBox(height: Gap.md),
                            _PreviewMetaRow(
                              icon: Icons.calendar_today_outlined,
                              label: _dateFmt.format(item.startAt),
                            ),
                            const SizedBox(height: 6),
                            _PreviewMetaRow(
                              icon: Icons.schedule_rounded,
                              label: Fmt.timeRange(item.startAt, item.endAt),
                            ),
                            const SizedBox(height: 6),
                            _PreviewMetaRow(
                              icon: Icons.place_outlined,
                              label: item.venueDisplay,
                            ),
                            const SizedBox(height: 6),
                            _PreviewMetaRow(
                              icon: Icons.layers_outlined,
                              label: sectionLabels,
                            ),
                            if (item.invigilatorIds.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              _PreviewMetaRow(
                                icon: Icons.groups_outlined,
                                label:
                                    '${item.invigilatorIds.length} ${item.invigilatorIds.length == 1 ? 'invigilator' : 'invigilators'}',
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, Gap.lg),
              decoration: const BoxDecoration(
                color: AppColors.white,
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('import-preview-cancel-btn'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('import-preview-confirm-btn'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: _isSaving ? null : _confirmImport,
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : const Text('Confirm'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewMetaRow extends StatelessWidget {
  const _PreviewMetaRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.gray),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.ink),
          ),
        ),
      ],
    );
  }
}
