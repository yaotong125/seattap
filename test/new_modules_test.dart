import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flyer_chat_file_message/flyer_chat_file_message.dart';
import 'package:flyer_chat_image_message/flyer_chat_image_message.dart';
import 'package:flyer_chat_text_message/flyer_chat_text_message.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seattap/core/services/chat_download_service.dart';
import 'package:seattap/core/services/sound_effect_service.dart';
import 'package:seattap/core/theme/app_theme.dart';
import 'package:seattap/core/widgets/radial_charts.dart';
import 'package:seattap/features/current_exam/model/chat_attachment_repository.dart';
import 'package:seattap/features/current_exam/model/flyer_chat_mapper.dart';
import 'package:seattap/features/current_exam/model/seatchart_bridge_payload.dart';
import 'package:seattap/features/current_exam/model/sprint2_models.dart';
import 'package:seattap/features/current_exam/view/widgets/seatchart_webview.dart';

// 1x1 transparent PNG bytes for testing inline image rendering in FlyerChatImageMessage.
final Uint8List _kTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

int _readWavPeakAmplitude(String relativePath) {
  final bytes = File(relativePath).readAsBytesSync();
  var maxAmp = 0;
  for (var i = 44; i <= bytes.length - 2; i += 2) {
    final sample = ByteData.sublistView(bytes, i, i + 2).getInt16(0, Endian.little);
    final absVal = sample.abs();
    if (absVal > maxAmp) maxAmp = absVal;
  }
  return maxAmp;
}

void main() {
  group('RandomSeatAllocator', () {
    test('picks only unoccupied seats and distributes across available seats randomly', () {
      const venue = Venue(hall: 'Exam Hall A', building: 'N28A', row: 3, column: 3, aisle: 1);
      final allSeats = venue.generateSeatCodes(); // A1..C3 (9 seats)
      final occupied = {'A1', 'A2', 'B1', 'B2', 'C1'};
      final expectedAvailable = {'A3', 'B3', 'C2', 'C3'};

      final rng = math.Random(42);
      final chosen = <String>{};
      for (var i = 0; i < 40; i++) {
        final pick = RandomSeatAllocator.pickAvailableSeat(
          allSeats: allSeats,
          occupiedSeats: occupied,
          random: rng,
        );
        expect(pick, isNotNull);
        expect(expectedAvailable, contains(pick));
        chosen.add(pick!);
      }
      // Over 40 draws across 4 seats, random allocation must visit multiple distinct seats.
      expect(chosen.length, greaterThan(1));
    });

    test('returns null when hall is full', () {
      final pick = RandomSeatAllocator.pickAvailableSeat(
        allSeats: const ['A1', 'A2'],
        occupiedSeats: const {'A1', 'A2'},
      );
      expect(pick, isNull);
    });
  });

  group('Seatchart WebView Bridge Contract', () {
    test('serializes Venue type, aisles, occupants, selection, and search query safely into JS script',
        () {
      const venue = Venue(
        hall: 'DK 1',
        building: 'N28A',
        type: VenueType.lectureHall,
        row: 8,
        column: 8,
        aisle: 2,
        aisles: [2, 6],
      );
      final occ = ExamAttendance(
        matricId: '2210482',
        studentName: "Aina O'Connor",
        section: '01',
        seatCode: 'B2',
        checkedInAt: DateTime(2026, 12, 10, 9, 0),
        isVerified: true,
      );
      final state = SeatMapBridgeState.fromDomain(
        venue: venue,
        bySeat: {'B2': occ},
        selectedSeats: const ['b2'],
        searchQuery: ' aina ',
      );

      final json = state.toJson();
      final venueJson = json['venue'] as Map;
      expect(venueJson['row'], 8);
      expect(venueJson['column'], 8);
      expect(venueJson['aisle'], 2);
      expect(venueJson['aisles'], [2, 6]);
      expect(venueJson['type'], 'lecture_hall');
      expect(json['selectedSeats'], ['B2']);
      expect(json['searchQuery'], 'aina');

      final script = buildSeatMapBridgeUpdateScript(state);
      expect(script, contains('window.SeatTapBridge.updateState('));
      expect(script, contains("O'Connor"));

      final uri = buildSeatMapWebUri(
        baseUrl: kDefaultSeatMapWebUrl,
        venue: venue,
        examId: 'exam-1',
      );
      expect(uri.queryParameters['mode'], 'webview');
      expect(uri.queryParameters['type'], 'lecture_hall');
      expect(uri.queryParameters['rows'], '8');
      expect(uri.queryParameters['cols'], '8');
      expect(uri.queryParameters['aisle'], '2');
      expect(uri.queryParameters['aisles'], '2,6');
    });

    test('infers classroom vs lecture hall venue types and formats student identity', () {
      expect(VenueType.fromRaw('classroom'), VenueType.classroom);
      expect(VenueType.fromRaw('lecture hall'), VenueType.lectureHall);
      expect(VenueType.fromRaw(null, hall: 'DK 1', row: 6, column: 4), VenueType.lectureHall);
      expect(VenueType.fromRaw(null, hall: 'MPK 1', row: 6, column: 4), VenueType.classroom);
      expect(formatStudentIdentity('Aina Sofea', '2210482'), 'Aina Sofea (2210482)');
      expect(formatStudentIdentity('', '2210482'), '2210482');
    });

    test('resolves inline data URI bytes and infers safe download file names', () async {
      final dataUri = 'data:image/png;base64,${base64Encode(_kTinyPng)}';
      final decoded = await DeviceChatDownloadService.resolveBytes(dataUri);
      expect(decoded, _kTinyPng);

      final inferred = DeviceChatDownloadService.inferFileName(
        rawName: 'desk photo',
        source: dataUri,
        isImage: true,
        mimeType: 'image/png',
      );
      expect(inferred, 'desk_photo.png');
    });

    test('parses incoming ready, seatTap, and selectionChanged bridge events', () {
      expect(
        SeatMapBridgeEvent.tryParse('{"type":"ready"}'),
        isA<SeatMapBridgeReadyEvent>(),
      );
      final tap = SeatMapBridgeEvent.tryParse('{"type":"seatTap","seatCode":"c3"}');
      expect(tap, isA<SeatMapBridgeSeatTapEvent>());
      expect((tap as SeatMapBridgeSeatTapEvent).seatCode, 'C3');

      final sel = SeatMapBridgeEvent.tryParse(
        '{"type":"selectionChanged","selectedSeats":["b2","b3"]}',
      );
      expect(sel, isA<SeatMapBridgeSelectionChangedEvent>());
      expect((sel as SeatMapBridgeSelectionChangedEvent).selectedSeats, ['B2', 'B3']);

      expect(SeatMapBridgeEvent.tryParse('not-json'), isNull);
    });
  });

  group('Flyer Chat SDK v2 Mapper & Widget Rendering', () {
    test('maps text, image, and file RichExamChatMessage models to flutter_chat_core Messages',
        () async {
      final attachRepo = InMemoryChatAttachmentRepository();
      final uploadedImg = await attachRepo.uploadAttachment(
        examId: 'exam-1',
        fileName: 'desk photo.png',
        bytes: _kTinyPng,
        mimeType: 'image/png',
      );

      final textMsg = FlyerChatMapper.toFlyerMessage(
        RichExamChatMessage(
          id: 'm1',
          senderId: 'u1',
          senderName: 'Dr. Razak',
          sentAt: DateTime(2026, 12, 10, 9, 15),
          text: 'Paper distribution complete.',
        ),
      );
      expect(textMsg, isA<TextMessage>());

      final imgMsg = FlyerChatMapper.toFlyerMessage(
        RichExamChatMessage(
          id: 'm2',
          senderId: 'u2',
          senderName: 'Ms. Joanne',
          sentAt: DateTime(2026, 12, 10, 9, 16),
          kind: ExamChatMessageKind.image,
          attachmentUrl: uploadedImg.downloadUrl,
          fileSize: uploadedImg.sizeBytes,
          width: 1,
          height: 1,
        ),
      );
      expect(imgMsg, isA<ImageMessage>());
      expect(
        FlyerChatMapper.resolveCustomImageProvider((imgMsg as ImageMessage).source),
        isA<MemoryImage>(),
      );

      final fileMsg = FlyerChatMapper.toFlyerMessage(
        RichExamChatMessage(
          id: 'm3',
          senderId: 'u1',
          senderName: 'Dr. Razak',
          sentAt: DateTime(2026, 12, 10, 9, 17),
          kind: ExamChatMessageKind.file,
          attachmentUrl: 'https://example.com/seating_plan.pdf',
          fileName: 'seating_plan.pdf',
          fileSize: 2048,
          mimeType: 'application/pdf',
        ),
      );
      expect(fileMsg, isA<FileMessage>());
    });

    testWidgets(
      'renders Chat with FlyerChatTextMessage, FlyerChatImageMessage, and FlyerChatFileMessage',
      (tester) async {
        final dataUri = 'data:image/png;base64,${base64Encode(_kTinyPng)}';
        final controller = InMemoryChatController(
          messages: [
            FlyerChatMapper.toFlyerMessage(
              RichExamChatMessage(
                id: 'm1',
                senderId: 'u1',
                senderName: 'Dr. Razak',
                sentAt: DateTime(2026, 12, 10, 9, 15),
                text: 'Welcome invigilators.',
              ),
            ),
            FlyerChatMapper.toFlyerMessage(
              RichExamChatMessage(
                id: 'm2',
                senderId: 'u2',
                senderName: 'Ms. Joanne',
                sentAt: DateTime(2026, 12, 10, 9, 16),
                kind: ExamChatMessageKind.image,
                attachmentUrl: dataUri,
                width: 100,
                height: 100,
              ),
            ),
            FlyerChatMapper.toFlyerMessage(
              RichExamChatMessage(
                id: 'm3',
                senderId: 'u1',
                senderName: 'Dr. Razak',
                sentAt: DateTime(2026, 12, 10, 9, 17),
                kind: ExamChatMessageKind.file,
                attachmentUrl: 'https://example.com/report.pdf',
                fileName: 'incident_report.pdf',
                fileSize: 4096,
              ),
            ),
          ],
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Chat(
                currentUserId: 'u1',
                chatController: controller,
                resolveUser: (id) async => FlyerChatMapper.toFlyerUser(
                  userId: id,
                  displayName: id == 'u1' ? 'Dr. Razak' : 'Ms. Joanne',
                ),
                builders: Builders(
                  textMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                      FlyerChatTextMessage(message: message, index: index),
                  imageMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                      FlyerChatImageMessage(
                        message: message,
                        index: index,
                        customImageProvider:
                            FlyerChatMapper.resolveCustomImageProvider(message.source),
                      ),
                  fileMessageBuilder: (ctx, message, index, {required isSentByMe, groupStatus}) =>
                      FlyerChatFileMessage(message: message, index: index),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FlyerChatTextMessage), findsOneWidget);
        expect(find.byType(FlyerChatImageMessage), findsOneWidget);
        expect(find.byType(FlyerChatFileMessage), findsOneWidget);
        expect(find.text('incident_report.pdf'), findsOneWidget);
      },
    );
  });

  group('ExamAttendanceRadialCard & Audio WAV Normalization', () {
    testWidgets('ExamAttendanceRadialCard loads RadialChartShape incrementally from 0 to target',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: ExamAttendanceRadialCard(checkedIn: 18, totalSeats: 24),
          ),
        ),
      );

      // Immediately after mount (during entrance delay), count and percentage start at 0.
      expect(find.text('0'), findsOneWidget);
      expect(find.text('0% Checked In'), findsOneWidget);
      expect(find.text('18'), findsNothing);

      // Mid-animation: value has started incrementing above 0 but has not reached 18 yet.
      await tester.pump(const Duration(milliseconds: 420));
      expect(find.text('0'), findsNothing);
      expect(find.text('18'), findsNothing);

      // Settled: reaches final target values.
      await tester.pumpAndSettle();

      expect(find.text('ATTENDANCE'), findsOneWidget);
      expect(find.text('75% Checked In'), findsOneWidget);
      expect(find.byType(RadialChartShape), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('Attendees'), findsOneWidget);
    });

    test('SoundCue asset paths point to the renamed audios/ directory', () {
      expect(SoundCue.success.assetPath, 'audios/scan_success.wav');
      expect(SoundCue.error.assetPath, 'audios/scan_error.wav');
      expect(SoundCue.info.assetPath, 'audios/scan_info.wav');
    });

    test('SeatMapBridgeEvent parses viewportChanged and builds resetView script', () {
      final event = SeatMapBridgeEvent.tryParse(
        '{"type":"viewportChanged","isDefaultView":false,"scale":1.65}',
      );
      expect(event, isA<SeatMapBridgeViewportChangedEvent>());
      final viewportEvent = event as SeatMapBridgeViewportChangedEvent;
      expect(viewportEvent.isDefaultView, isFalse);
      expect(viewportEvent.scale, closeTo(1.65, 0.001));
      expect(buildSeatMapBridgeResetViewScript(), contains('window.SeatTapBridge.resetView()'));
    });

    test('scan_error.wav and scan_info.wav have elevated peak amplitudes (>85% full scale)', () {
      final errorPeak = _readWavPeakAmplitude('assets/audios/scan_error.wav');
      final infoPeak = _readWavPeakAmplitude('assets/audios/scan_info.wav');
      final successPeak = _readWavPeakAmplitude('assets/audios/scan_success.wav');

      expect(errorPeak, greaterThan(28000));
      expect(infoPeak, greaterThan(28000));
      expect(errorPeak, greaterThan(successPeak * 2));
      expect(infoPeak, greaterThan(successPeak * 2));
    });
  });
}
