import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flyer_chat_text_message/flyer_chat_text_message.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/chat_download_service.dart';
import 'package:seattap/core/services/in_app_messaging_service.dart';
import 'package:seattap/core/services/nfc_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/features/auth/model/app_user.dart';
import 'package:seattap/features/auth/model/user_repository.dart';
import 'package:seattap/features/current_exam/model/current_exam_repository.dart';
import 'package:seattap/features/current_exam/model/flyer_chat_mapper.dart';
import 'package:seattap/features/current_exam/model/scan_outcome_data.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';
import 'package:seattap/features/current_exam/view/attendance_page.dart';
import 'package:seattap/features/current_exam/view/chat_room_page.dart';
import 'package:seattap/features/current_exam/view/contact_absentees_page.dart';
import 'package:seattap/features/current_exam/view/current_exam_page.dart';
import 'package:seattap/features/current_exam/view/scan_nfc_page.dart';
import 'package:seattap/features/current_exam/view/ticket_info_page.dart';
import 'package:seattap/features/current_exam/view/widgets/chat_media_viewer.dart';
import 'package:seattap/features/current_exam/view/widgets/holographic_ticket.dart';
import 'package:seattap/core/widgets/radial_charts.dart';
import 'package:seattap/features/current_exam/view/widgets/seat_map_renderer.dart';

final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeNfcService implements NfcService {
  ValueChanged<String>? onMatric;

  @override
  Future<NfcScanAvailability> checkAvailability() async => NfcScanAvailability.enabled;

  @override
  Future<void> startSession({
    required ValueChanged<String> onMatricId,
    required ValueChanged<String> onTagError,
  }) async {
    onMatric = onMatricId;
  }

  @override
  Future<void> stopSession() async {
    onMatric = null;
  }
}

class _FakeChatDownloadService implements ChatDownloadService {
  final List<String> savedImages = [];
  final List<String> savedFiles = [];
  final List<String> openedUris = [];

  @override
  Future<DownloadOutcome> saveImage({
    required String source,
    required String fileName,
    String? mimeType,
  }) async {
    savedImages.add(fileName.isEmpty ? source : fileName);
    return DownloadOutcome(
      saved: true,
      fileName: fileName.isEmpty ? 'seattap_image.png' : fileName,
      contentUri: 'content://media/external/images/media/1',
      displayLocation: 'Pictures/SeatTap',
    );
  }

  @override
  Future<DownloadOutcome> saveFile({
    required String source,
    required String fileName,
    String? mimeType,
  }) async {
    savedFiles.add(fileName);
    return DownloadOutcome(
      saved: true,
      fileName: fileName,
      contentUri: 'content://media/external/downloads/1',
      displayLocation: 'Downloads/SeatTap',
    );
  }

  @override
  Future<bool> openSavedUri(String contentUri, {String? mimeType}) async {
    openedUris.add(contentUri);
    return true;
  }
}

Widget _buildTestHarness({
  required Widget home,
  required CurrentExamRepository repo,
  NoopSoundEffectService? sound,
  _FakeNfcService? nfc,
  _FakeChatDownloadService? downloader,
}) {
  final soundService = sound ?? NoopSoundEffectService();
  final nfcService = nfc ?? _FakeNfcService();
  final downloadService = downloader ?? _FakeChatDownloadService();
  const testUser = AppUser(
    uid: 'inv-test',
    email: 'ahmad@graduate.utm.my',
    role: UserRole.invigilator,
    displayName: 'Dr. Ahmad Faiz',
    staffId: 'UTM-INV-1042',
  );

  return ProviderScope(
    overrides: [
      currentExamRepositoryProvider.overrideWithValue(repo),
      soundEffectServiceProvider.overrideWithValue(soundService),
      nfcServiceProvider.overrideWithValue(nfcService),
      inAppMessagingServiceProvider.overrideWithValue(NoopInAppMessagingService()),
      chatDownloadServiceProvider.overrideWithValue(downloadService),
      currentUserProvider.overrideWithValue(testUser),
    ],
    child: MaterialApp(
      key: UniqueKey(),
      theme: AppTheme.light(),
      home: home,
    ),
  );
}

void main() {
  testWidgets(
    'AttendancePage loads RadialChartShape and RadialChartText incrementally before settling',
    (tester) async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      await tester.pumpWidget(
        _buildTestHarness(
          home: const AttendancePage(examId: 'exam-1'),
          repo: repo,
        ),
      );
      // Let stream & roster futures resolve, before chart entrance sweeps complete.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('OVERALL ATTENDANCE'), findsOneWidget);
      expect(find.byType(RadialChartShape), findsOneWidget);
      expect(find.byType(RadialChartText), findsNWidgets(3));
      // During entrance delay, charts have not jumped immediately to their final values.
      expect(find.text('0%'), findsWidgets);

      await tester.pumpAndSettle();

      expect(find.text('Section 01'), findsOneWidget);
      expect(find.text('Section 02'), findsOneWidget);
      expect(find.text('Section 03'), findsOneWidget);
      expect(find.text('View Absentees'), findsOneWidget);
      expect(find.text('75%'), findsNWidgets(2));
    },
  );

  testWidgets('ContactAbsenteesPage filters absentees by section header tabs', (tester) async {
    final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
    await tester.pumpWidget(
      _buildTestHarness(
        home: const ContactAbsenteesPage(examId: 'exam-1'),
        repo: repo,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Absentees'), findsOneWidget);
    expect(find.text('6 Absent'), findsNothing);
    expect(find.text('Nadia Azman'), findsOneWidget);
    expect(find.text('Jason Lim'), findsOneWidget);

    await tester.tap(find.text('Section 01').first);
    await tester.pumpAndSettle();
    expect(find.text('1 Absent'), findsNothing);
    expect(find.text('Nadia Azman'), findsOneWidget);
    expect(find.text('Jason Lim'), findsNothing);
  });

  testWidgets(
    'CurrentExamPage removes FAB shadow box, renders cinema-chair seats without student names, and animates bottom sheet smoothly',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      await tester.pumpWidget(
        _buildTestHarness(
          home: const CurrentExamPage(examId: 'exam-1'),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('current-exam-ellipsis-menu')), findsOneWidget);
      expect(find.text('Current'), findsNothing);
      expect(find.text('Ongoing'), findsNothing);
      expect(find.byKey(const ValueKey('current-exam-search-field')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.text('WHITEBOARD · INVIGILATOR DESK'),
        ),
        findsOneWidget,
      );

      // FAB must have NO shadow box
      final fabInk = tester.widget<Ink>(
        find.descendant(
          of: find.byKey(const ValueKey('nav-scan-fab')),
          matching: find.byType(Ink),
        ),
      );
      final fabDecoration = fabInk.decoration as BoxDecoration;
      expect(fabDecoration.boxShadow, isNull);

      // Cinema chairs render ONLY seat codes (never student names on seats)
      expect(find.byKey(const ValueKey('seat-A1')), findsOneWidget);
      expect(find.text('A1'), findsOneWidget);
      expect(find.text('Farah'), findsNothing);
      expect(find.text('Aina'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('seat-A1')),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is CinemaChairPainter,
          ),
        ),
        findsOneWidget,
      );

      // Select 1 occupied seat (B2 -> Aina Sofea) -> smooth slide-up sheet
      await tester.tap(find.byKey(const ValueKey('seat-B2')));
      await tester.pumpAndSettle();
      expect(find.text('Aina Sofea'), findsOneWidget);
      expect(find.text('Verify'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);

      // Expand to full sheet and collapse back smoothly
      await tester.tap(find.byKey(const ValueKey('sheet-handle')));
      await tester.pumpAndSettle();
      expect(find.text('Pending'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sheet-handle')));
      await tester.pumpAndSettle();

      // Select 2nd seat (B3 -> Daniel Lim) -> Swap sheet
      await tester.tap(find.byKey(const ValueKey('seat-B3')));
      await tester.pumpAndSettle();
      expect(find.text('Swap'), findsOneWidget);

      await tester.tap(find.text('Swap'));
      await tester.pumpAndSettle();
      expect(find.text('Swap Seats?'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Swap Successful'), findsOneWidget);
    },
  );

  testWidgets(
    'TicketInfoPage single-tap pops in non-searchable Seat Location with highlighted seat box and closes via X or Close button',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final now = DateTime.now();
      final ticket = TicketInfoArgs(
        examId: 'exam-1',
        courseCode: 'SECJ3033',
        studentName: 'Aina Sofea',
        matricId: '2210482',
        section: '01',
        seatCode: 'B2',
        venueDisplay: 'N28A · Exam Hall A',
        startTime: now.subtract(const Duration(minutes: 30)),
        endTime: now.add(const Duration(hours: 2)),
      );

      await tester.pumpWidget(
        _buildTestHarness(
          home: TicketInfoPage(ticket: ticket),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();

      // Single-tap the holographic ticket -> pops in Seat Location dialog.
      await tester.tap(find.byKey(const ValueKey('ticket-info-card')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('seat-location-dialog')), findsOneWidget);
      expect(find.text('Seat Location'), findsOneWidget);
      expect(find.text('Seat B2 · N28A · Exam Hall A'), findsOneWidget);
      // Not searchable: no search icon or search field inside the Seat Location modal.
      expect(find.byIcon(Icons.search_rounded), findsNothing);
      expect(find.byType(TextField), findsNothing);
      // Assigned seat B2 has the orange highlight box; other seats do not.
      expect(find.byKey(const ValueKey('seat-highlight-B2')), findsOneWidget);
      expect(find.byKey(const ValueKey('seat-highlight-A1')), findsNothing);
      expect(find.byKey(const ValueKey('seat-highlight-B3')), findsNothing);
      // Read-only: tapping another seat does NOT open any selection/helper banner.
      await tester.tap(find.byKey(const ValueKey('seat-B4')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Empty seat B4 selected'), findsNothing);

      // Close using the Cross (X) icon -> pops out cleanly.
      await tester.tap(find.byKey(const ValueKey('seat-location-close-icon')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('seat-location-dialog')), findsNothing);

      // Re-open via single-tap and close using the alternative Close button.
      await tester.tap(find.byKey(const ValueKey('ticket-info-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('seat-location-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('seat-location-close-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('seat-location-dialog')), findsNothing);
    },
  );

  testWidgets(
    'SeatMapRenderer displays lecture hall curved stage and multi-aisle layout for VenueType.lectureHall',
    (tester) async {
      const lectureVenue = Venue(
        hall: 'DK 1',
        building: 'N28A',
        type: VenueType.lectureHall,
        row: 8,
        column: 8,
        aisle: 2,
        aisles: [2, 6],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SeatMapRenderer(
              venue: lectureVenue,
              bySeat: const {},
              selectedSeats: const [],
              onSeatTap: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.text('LECTERN · FRONT STAGE'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('seat-A1')), findsOneWidget);
      expect(find.byKey(const ValueKey('seat-H8')), findsOneWidget);

      // Recenter button starts hidden at the default fit view.
      final resetFinder = find.byKey(const ValueKey('seatmap-reset-view-btn'));
      expect(resetFinder, findsOneWidget);
      final opacityBefore = tester.widget<AnimatedOpacity>(
        find.ancestor(of: resetFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(opacityBefore.opacity, 0.0);

      // Pan the InteractiveViewer away from default -> Reset View button reveals, then resets on tap.
      final viewer = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer));
      viewer.transformationController!.value = Matrix4.identity()
        ..translateByDouble(-40.0, -30.0, 0.0, 1.0)
        ..scaleByDouble(1.6, 1.6, 1.0, 1.0);
      await tester.pumpAndSettle();

      final opacityAfterPan = tester.widget<AnimatedOpacity>(
        find.ancestor(of: resetFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(opacityAfterPan.opacity, 1.0);

      await tester.tap(resetFinder);
      await tester.pumpAndSettle();

      final opacityAfterReset = tester.widget<AnimatedOpacity>(
        find.ancestor(of: resetFinder, matching: find.byType(AnimatedOpacity)),
      );
      expect(opacityAfterReset.opacity, 0.0);
    },
  );

  testWidgets(
    'ScanNfcPage routes Take Attendance, Check Out, and Verify Seat with standardized name (matric_id) formatting',
    (tester) async {
      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final sound = NoopSoundEffectService();

      // 1. Take Attendance mode -> valid absentee checks in and shows HolographicTicket
      await tester.pumpWidget(
        _buildTestHarness(
          home: const ScanNfcPage(
            examId: 'exam-1',
            mode: ScanActionMode.takeAttendance,
          ),
          repo: repo,
          sound: sound,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Take Attendance'), findsOneWidget);

      await tester.tap(find.text('Enter Manually'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '2210118');
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();

      expect(find.text('Attendance Recorded'), findsOneWidget);
      expect(find.byType(HolographicTicket), findsOneWidget);
      expect(sound.playedCues.last, SoundCue.success);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Take Attendance'), findsOneWidget);

      // 2. Stage 2 failure -> wrong section student shows Info Mismatched
      await tester.tap(find.text('Enter Manually'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '2210999');
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(find.text('Info Mismatched'), findsOneWidget);
      expect(find.text('Section Assignment (Stage 2)'), findsOneWidget);
      expect(sound.playedCues.last, SoundCue.error);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // 3. Check Out mode -> standardized name (matric_id) + Seat Number row
      await tester.pumpWidget(
        _buildTestHarness(
          home: const ScanNfcPage(
            examId: 'exam-1',
            mode: ScanActionMode.checkOut,
          ),
          repo: repo,
          sound: sound,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Check Out'), findsOneWidget);

      await tester.tap(find.text('Enter Manually'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '2210482');
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(find.text('Check Out Successful'), findsOneWidget);
      expect(find.text('Aina Sofea (2210482)'), findsOneWidget);
      expect(find.text('Seat Number'), findsOneWidget);
      expect(find.text('B2'), findsOneWidget);

      // 4. Verify Seat mode -> Info Matched displays name (matric_id) on the same line
      await tester.pumpWidget(
        _buildTestHarness(
          home: const ScanNfcPage(
            examId: 'exam-1',
            mode: ScanActionMode.verifySeat,
            targetSeatCode: 'B2',
          ),
          repo: repo,
          sound: sound,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Verifying · Seat B2'), findsOneWidget);

      await tester.tap(find.text('Enter Manually'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '2210482');
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();

      expect(find.text('Info Matched'), findsOneWidget);
      expect(find.text('Student'), findsOneWidget);
      expect(find.text('Aina Sofea (2210482)'), findsOneWidget);
      expect(find.text('Seat Number'), findsOneWidget);
      expect(find.text('B2'), findsOneWidget);
      expect(find.text('Matric ID'), findsNothing);
    },
  );

  testWidgets(
    'ChatRoomPage groups member messages with WhatsApp avatars, opens full-screen downloadable images, and downloads files',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = InMemoryCurrentExamRepository.seededDemo(examId: 'exam-1');
      final downloader = _FakeChatDownloadService();
      final dataUri = 'data:image/png;base64,${base64Encode(_kTinyPng)}';

      await repo.sendMessage(
        examId: 'exam-1',
        senderId: 'inv-2',
        senderName: 'Ms. Joanne',
        text: '',
        kind: ExamChatMessageKind.image,
        attachmentUrl: dataUri,
        fileName: 'hall_photo.png',
        fileSize: _kTinyPng.length,
        mimeType: 'image/png',
        width: 100,
        height: 100,
      );
      await repo.sendMessage(
        examId: 'exam-1',
        senderId: 'inv-2',
        senderName: 'Ms. Joanne',
        text: '',
        kind: ExamChatMessageKind.file,
        attachmentUrl: 'data:application/pdf;base64,${base64Encode(utf8.encode('%PDF-1.4'))}',
        fileName: 'seating_plan.pdf',
        fileSize: 2048,
        mimeType: 'application/pdf',
      );

      await tester.pumpWidget(
        _buildTestHarness(
          home: const ChatRoomPage(examId: 'exam-1'),
          repo: repo,
          downloader: downloader,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.call), findsNothing);
      expect(find.byIcon(Icons.phone), findsNothing);
      expect(find.byType(Chat), findsOneWidget);
      expect(find.byType(FlyerChatTextMessage), findsWidgets);

      // WhatsApp-style grouping: Dr. Razak has 2 consecutive messages (m1, m1b) ->
      // avatar & sender name appear ONLY on m1, NOT duplicated on m1b!
      expect(find.byKey(const ValueKey('chat-avatar-m1')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-avatar-m1b')), findsNothing);
      expect(find.text('Dr. Razak (Chief)'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-avatar-m2')), findsOneWidget);

      // Download file attachment via inline download button
      expect(find.text('seating_plan.pdf'), findsOneWidget);
      final fileDownloadFinder = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('download-file-'),
      );
      expect(fileDownloadFinder, findsOneWidget);
      await tester.tap(fileDownloadFinder);
      await tester.pumpAndSettle();
      expect(downloader.savedFiles, contains('seating_plan.pdf'));

      // Tap image attachment -> opens full-screen viewer with working download button
      await tester.tap(find.byWidgetPredicate((w) => w is Hero && w.tag.toString().startsWith('chat-image-')));
      await tester.pumpAndSettle();
      expect(find.byType(FullScreenImageViewerPage), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('fullscreen-image-download')));
      await tester.pumpAndSettle();
      expect(downloader.savedImages.length, 1);

      // Navigate back and send a text message
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Row B verification completed.');
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Row B verification completed.'), findsOneWidget);
    },
  );
}
