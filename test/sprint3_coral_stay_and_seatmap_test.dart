import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_colors.dart';
import 'package:seattap/core/theme/app_spacing.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/view/allocate_seats_page.dart';
import 'package:seattap/features/current_exam/view/current_exam_page.dart';
import 'package:seattap/features/exams/model/exam_ai_inference_service.dart';

Widget _wrap(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      inAppMessagingServiceProvider.overrideWithValue(NoopInAppMessagingService()),
      soundEffectServiceProvider.overrideWithValue(NoopSoundEffectService()),
      ...overrides,
    ].cast(),
    child: MaterialApp(
      key: UniqueKey(),
      theme: AppTheme.light(),
      home: child,
    ),
  );
}

void main() {
  group('Coral Stay Design Tokens & AI Model Configuration', () {
    test('AppColors and Radii match coral-stay-DESIGN.md tokens', () {
      expect(AppColors.action, const Color(0xFFFF5A5F));
      expect(AppColors.actionPressed, const Color(0xFFE04E52));
      expect(AppColors.blue, const Color(0xFF00A699));
      expect(AppColors.secondary, const Color(0xFF00A699));
      expect(AppColors.ink, const Color(0xFF222222));
      expect(AppColors.gray, const Color(0xFF717171));
      expect(AppColors.grayTertiary, const Color(0xFF767676));
      expect(AppColors.canvas, const Color(0xFFFFFFFF));
      expect(AppColors.surfaceMuted, const Color(0xFFF7F7F7));
      expect(AppColors.border, const Color(0xFFDDDDDD));
      expect(AppColors.success, const Color(0xFF008A05));
      expect(AppColors.warning, const Color(0xFFE07912));
      expect(AppColors.error, const Color(0xFFC13515));
      expect(Radii.card, 12.0);
      expect(Radii.pill, 9999.0);
    });

    test('FirebaseAiExamScheduleService uses gemini-3.5-flash-lite model with failover', () {
      expect(FirebaseAiExamScheduleService.defaultModelName, 'gemini-3.5-flash-lite');
    });
  });

  group('Seat Map First-Frame Positioning (No Initial Jump/Shift)', () {
    testWidgets(
      'CurrentExamPage renders seat map already centered on first frame (portrait)',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
        await tester.pumpWidget(
          _wrap(
            const CurrentExamPage(examId: 'exam-1'),
            overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
          ),
        );
        // Single pump to deliver the stream emission — before any post-frame refit.
        await tester.pump();

        final viewerFirstFrame =
            tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
        final firstMatrix = viewerFirstFrame.transformationController!.value.clone();
        expect(firstMatrix, isNot(equals(Matrix4.identity())));

        await tester.pumpAndSettle();
        final viewerSettled =
            tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
        final settledMatrix = viewerSettled.transformationController!.value;

        expect(firstMatrix.getTranslation().x,
            closeTo(settledMatrix.getTranslation().x, 0.5));
        expect(firstMatrix.getTranslation().y,
            closeTo(settledMatrix.getTranslation().y, 0.5));
        expect(firstMatrix.getMaxScaleOnAxis(),
            closeTo(settledMatrix.getMaxScaleOnAxis(), 0.001));
      },
    );

    testWidgets(
      'AllocateSeatsPage renders seat map already centered on first frame (portrait)',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
        await tester.pumpWidget(
          _wrap(
            const AllocateSeatsPage(examId: 'exam-1'),
            overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
          ),
        );
        await tester.pump();

        final viewerFirstFrame =
            tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
        final firstMatrix = viewerFirstFrame.transformationController!.value.clone();
        expect(firstMatrix, isNot(equals(Matrix4.identity())));

        await tester.pumpAndSettle();
        final viewerSettled =
            tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
        final settledMatrix = viewerSettled.transformationController!.value;

        expect(firstMatrix.getTranslation().x,
            closeTo(settledMatrix.getTranslation().x, 0.5));
        expect(firstMatrix.getTranslation().y,
            closeTo(settledMatrix.getTranslation().y, 0.5));
        expect(firstMatrix.getMaxScaleOnAxis(),
            closeTo(settledMatrix.getMaxScaleOnAxis(), 0.001));
      },
    );

    testWidgets(
      'CurrentExamPage renders seat map already centered on first frame (landscape)',
      (tester) async {
        tester.view.physicalSize = const Size(844, 390);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
        await tester.pumpWidget(
          _wrap(
            const CurrentExamPage(examId: 'exam-1'),
            overrides: [currentExamRepositoryProvider.overrideWithValue(repo)],
          ),
        );
        await tester.pump();

        final viewerFirstFrame =
            tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
        final firstMatrix = viewerFirstFrame.transformationController!.value.clone();
        expect(firstMatrix, isNot(equals(Matrix4.identity())));

        await tester.pumpAndSettle();
        final viewerSettled =
            tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
        final settledMatrix = viewerSettled.transformationController!.value;

        expect(firstMatrix.getTranslation().x,
            closeTo(settledMatrix.getTranslation().x, 0.5));
        expect(firstMatrix.getTranslation().y,
            closeTo(settledMatrix.getTranslation().y, 0.5));
        expect(firstMatrix.getMaxScaleOnAxis(),
            closeTo(settledMatrix.getMaxScaleOnAxis(), 0.001));
      },
    );
  });
}
