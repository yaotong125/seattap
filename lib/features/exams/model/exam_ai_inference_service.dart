import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Input sent to the schedule extraction model.
/// CSV, XLSX, and digital PDF go straight to the model; scanned PDFs pass through OCR first.
sealed class ExamScheduleInput {
  const ExamScheduleInput({required this.fileName});
  final String fileName;
}

class DirectCsvScheduleInput extends ExamScheduleInput {
  const DirectCsvScheduleInput({
    required super.fileName,
    required this.csvBytes,
    required this.csvText,
    required this.rowCount,
  });

  final Uint8List csvBytes;
  final String csvText;
  final int rowCount;
}

class DirectXlsxScheduleInput extends ExamScheduleInput {
  const DirectXlsxScheduleInput({
    required super.fileName,
    required this.xlsxBytes,
    required this.sheetsSummary,
  });

  final Uint8List xlsxBytes;
  final String sheetsSummary;
}

class DirectDigitalPdfScheduleInput extends ExamScheduleInput {
  const DirectDigitalPdfScheduleInput({
    required super.fileName,
    required this.pdfBytes,
  });

  final Uint8List pdfBytes;
}

class ScannedPdfOcrScheduleInput extends ExamScheduleInput {
  const ScannedPdfOcrScheduleInput({
    required super.fileName,
    required this.ocrText,
  });

  final String ocrText;
}

/// Model + thinking configuration pair evaluated in priority order during extraction.
class AiModelCandidate {
  const AiModelCandidate(this.model, this.thinkingLevel);

  final String model;
  final ThinkingLevel? thinkingLevel;

  @override
  bool operator ==(Object other) =>
      other is AiModelCandidate &&
      other.model == model &&
      other.thinkingLevel == thinkingLevel;

  @override
  int get hashCode => Object.hash(model, thinkingLevel);
}

/// Raw streaming attempt outcome returned by the Firebase AI runner.
class AiStreamAttemptResult {
  const AiStreamAttemptResult({
    required this.text,
    this.finishReason,
  });

  final String text;
  final FinishReason? finishReason;
}

typedef AiModelAttemptRunner = Future<AiStreamAttemptResult> Function({
  required AiModelCandidate candidate,
  required List<Content> promptContent,
  required Duration streamChunkTimeout,
  required Duration attemptTimeout,
  required bool useThinkingConfig,
});

abstract class ExamScheduleAiService {
  Future<List<Map<String, dynamic>>> extractRawSchedules(ExamScheduleInput input);
}

/// Optional sub-interface for AI services that report live extraction/failover progress.
abstract class ExamScheduleProgressAiService extends ExamScheduleAiService {
  Future<List<Map<String, dynamic>>> extractRawSchedulesWithProgress(
    ExamScheduleInput input, {
    void Function(String status)? onProgress,
  });
}

/// Firebase AI Logic schedule extractor with SSE streaming and multi-model failover.
///
/// Sprint 3 investigation findings:
/// - `gemini-4-hydrogen` on Free Tier is capped at 20 RPD per model (`PerModel`) and
///   does not support `ThinkingLevel.minimal`, causing 75–120+s unary latency and 429
///   lockouts on the 73-row (~12K output token) 10-page UTM PDF.
/// - `gemini-3.5-flash-lite` (`ThinkingLevel.minimal`) via SSE `generateContentStream`
///   extracts all 73/73 rows in ~21–23s while keeping the socket active.
/// - Automatic failover cycles through distinct Free-Tier model quota buckets on 429,
///   overload, timeout, or transient network errors, while failing fast on auth/config errors.
class FirebaseAiExamScheduleService implements ExamScheduleProgressAiService {
  FirebaseAiExamScheduleService({
    String? modelName,
    this.timeout = requestTimeout,
    this.chunkTimeout = streamChunkTimeout,
    this.enableFallback = true,
    this.modelChain = defaultModelChain,
    this._attemptRunner,
  })  : modelName = modelName ??
            (envModelName.isNotEmpty ? envModelName : defaultModelName);

  static const String envModelName = String.fromEnvironment('GEMINI_MODEL');
  static const String defaultModelName = 'gemini-3.5-flash-lite';
  static const Duration streamChunkTimeout = Duration(seconds: 45);
  static const Duration requestTimeout = Duration(seconds: 90);
  static const int maxInlinePdfBytes = 20 * 1024 * 1024;
  static const int maxOutputTokens = 65536;

  static const List<AiModelCandidate> defaultModelChain = [
    AiModelCandidate('gemini-3.5-flash-lite', ThinkingLevel.minimal),
    AiModelCandidate('gemini-helium', ThinkingLevel.minimal),
    AiModelCandidate('gemini-3.8-flash', ThinkingLevel.low),
    AiModelCandidate('gemini-4-hydrogen', ThinkingLevel.low),
  ];

  final String modelName;
  final Duration timeout;
  final Duration chunkTimeout;
  final bool enableFallback;
  final List<AiModelCandidate> modelChain;
  final AiModelAttemptRunner? _attemptRunner;

  static const String _systemPrompt = '''
You are an expert university examination timetable extractor for SeatTap (UTM Faculty of Computing).
Extract every individual exam session row from the uploaded schedule (CSV, Excel workbook, digital PDF, or scanned PDF OCR text) regardless of column order, header wording, or visual table layout.

Important UTM timetable rules grounded in real schedules:
1. Merged cells: DATE, TIME, COURSE, INVIGILATOR, and VENUE cells may span multiple rows. Propagate merged DATE, TIME, COURSE, INVIGILATOR, and VENUE values down to every child row beneath them until the next value appears. A single page may contain more than one separate day table (e.g., two dates stacked vertically).
2. Dates & times:
   - Normalize `date` to ISO `YYYY-MM-DD` (e.g. "SUNDAY 31 JANUARY 2027" -> "2027-01-31").
   - Normalize `startTime` to 24-hour `HH:mm` (e.g. "9:00 AM" -> "09:00", "2:30 PM" -> "14:30", "3:00 PM" -> "15:00").
   - If the document provides an explicit end time, normalize `endTime` to 24-hour `HH:mm`. If no end time is shown, return `endTime` as an empty string `""` (do not guess).
3. Cross-listed / combined courses:
   - Split combined course codes such as "SECI2143 and SECI1143", "SCSE3203/SECJ3303", or "SCSR1033 and SECR1033" into `courseCodes` array (e.g., ["SECI2143", "SECI1143"]).
   - Put the course title (without course codes) into `courseName`.
4. Sections:
   - If SECTION says "ALL", return `["ALL"]`.
   - If SECTION lists comma-separated values like "01,02,03,06", return `["01", "02", "03", "06"]`.
   - If SECTION uses a leading asterisk like "*01", keep the clean code (e.g. `["01"]`).
   - If SECTION names a specific student (e.g., "1. DEVINDA WEERASINGHE DOLAPIHILLEGE"), preserve that exact string in `sections`.
5. Total students:
   - Extract `totalStudents` as a string (e.g., "152", "31", or "STUDENT FKT" if non-numeric). Return `""` if absent.
6. Venue & building:
   - Preserve the full hall/venue string including college names and Block/Blok identifiers (e.g. "KTHO (Kolej Tun Hussein Onn) Block L01", "KTF (Kolej Tun Fatimah) Blok H01", "BK 1-6 Block N24", "DK PRZS (Perpustakaan Raja Zarith Sofiah) Block T04", "MPK I Block N28", "ACADEMIC OFFICE, Level 3, Block N28", or "FKT").
   - Separate `building` (e.g., "L01", "H01", "N24", "N28", "P19", "L50", "K27", "G01", "M01", "T04", "K01") and `hall` when identifiable. If no Block/Blok code is present (e.g., "FKT"), put the venue in `hall` and set `building` to `""`.
7. Invigilators:
   - Extract each invigilator name in `invigilators`, stripping leading `*` bullets and trailing `(P)` chief markers. Do not list the same person twice in the same row.
8. Distinct rows:
   - Output one object per distinct (course/cross-listed group, date, startTime, section group, venue) row. Do not merge distinct courses that share a merged venue cell (e.g., SECR1013 and SCSR1013 both in BK 1-6 Block N24 at 2:30 PM must be two separate objects).
   - Return strictly JSON conforming to the provided response schema.
''';

  static final Schema _responseSchema = Schema.object(
    properties: {
      'exams': Schema.array(
        items: Schema.object(
          properties: {
            'courseCodes': Schema.array(
              items: Schema.string(),
              description: 'All course codes for this row (supports cross-listed codes).',
            ),
            'courseName': Schema.string(description: 'Course name/title.'),
            'date': Schema.string(description: 'Exam date in YYYY-MM-DD format.'),
            'startTime': Schema.string(description: 'Start time in 24-hour HH:mm format.'),
            'endTime': Schema.string(description: 'End time in 24-hour HH:mm format, or empty string if absent.'),
            'sections': Schema.array(
              items: Schema.string(),
              description: 'Section codes, ["ALL"], or named student section.',
            ),
            'totalStudents': Schema.string(description: 'Total students value from document or empty string.'),
            'building': Schema.string(description: 'Block/building code (e.g. N24, H01, L50) or empty string.'),
            'hall': Schema.string(description: 'Hall or room name (e.g. DK 8, BK 1-6, KTHO).'),
            'invigilators': Schema.array(
              items: Schema.string(),
              description: 'List of invigilator names.',
            ),
          },
          optionalProperties: [
            'endTime',
            'totalStudents',
            'building',
            'invigilators',
          ],
        ),
      ),
    },
  );

  /// Resolves the ordered list of model candidates, placing [modelName] first
  /// (when overridden via constructor or `--dart-define=GEMINI_MODEL=...`).
  List<AiModelCandidate> get resolvedModelChain {
    final trimmed = modelName.trim();
    final primaryName = trimmed.isNotEmpty ? trimmed : defaultModelName;
    final primaryThinking = _defaultThinkingLevelFor(primaryName);
    final candidates = <AiModelCandidate>[
      AiModelCandidate(primaryName, primaryThinking),
    ];
    if (enableFallback) {
      for (final item in modelChain) {
        if (item.model != primaryName &&
            candidates.every((c) => c.model != item.model)) {
          candidates.add(item);
        }
      }
    }
    return candidates;
  }

  static ThinkingLevel _defaultThinkingLevelFor(String model) {
    final lower = model.toLowerCase();
    if (lower.contains('flash-lite') || lower.contains('helium')) {
      return ThinkingLevel.minimal;
    }
    return ThinkingLevel.low;
  }

  /// Classifies whether an error warrants failing over to the next model bucket.
  /// Auth/config/TLS/validation failures fail fast immediately.
  static bool isRetryableModelFailure(Object error) {
    if (error is InvalidApiKey ||
        error is ServiceApiNotEnabled ||
        error is UnsupportedUserLocation ||
        error is HandshakeException ||
        error is FormatException) {
      return false;
    }
    if (error is QuotaExceeded ||
        error is TimeoutException ||
        error is SocketException ||
        error is ServerException ||
        error is FirebaseAIException) {
      return true;
    }
    final typeName = error.runtimeType.toString();
    final detail = error.toString().toLowerCase();
    if (typeName == 'ClientException' || detail.contains('connection closed')) {
      return true;
    }
    return false;
  }

  @override
  Future<List<Map<String, dynamic>>> extractRawSchedules(
    ExamScheduleInput input,
  ) =>
      extractRawSchedulesWithProgress(input);

  @override
  Future<List<Map<String, dynamic>>> extractRawSchedulesWithProgress(
    ExamScheduleInput input, {
    void Function(String status)? onProgress,
  }) async {
    if (input is DirectDigitalPdfScheduleInput &&
        input.pdfBytes.length > maxInlinePdfBytes) {
      throw const FormatException(
        'PDF file exceeds the 20 MB inline limit. Please upload a smaller schedule file.',
      );
    }

    final promptContent = _buildPromptContent(input);
    final candidates = resolvedModelChain;
    final runner = _attemptRunner ?? _runLiveStreamAttempt;

    Object? lastError;
    StackTrace? lastStackTrace;

    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      if (i > 0) {
        onProgress?.call('Retrying with fallback AI model (${candidate.model})…');
      } else {
        onProgress?.call('Extracting exam schedule with AI…');
      }

      try {
        final result = await _executeWithThinkingFallback(
          runner: runner,
          candidate: candidate,
          promptContent: promptContent,
        );

        if (result.finishReason == FinishReason.maxTokens) {
          throw const FormatException(
            'This schedule exceeds the single-pass AI output limit. Please split the document into smaller files.',
          );
        }

        final rawText = result.text.trim();
        if (rawText.isEmpty) {
          throw FirebaseAIException(
            'AI returned an empty response for this schedule.',
          );
        }

        return _decodeExamsList(rawText);
      } catch (e, st) {
        lastError = e;
        lastStackTrace = st;
        if (!isRetryableModelFailure(e) || i == candidates.length - 1) {
          rethrow;
        }
      }
    }

    if (lastError != null) {
      Error.throwWithStackTrace(lastError, lastStackTrace ?? StackTrace.current);
    }
    throw FirebaseAIException('No AI models were configured for exam extraction.');
  }

  Future<AiStreamAttemptResult> _executeWithThinkingFallback({
    required AiModelAttemptRunner runner,
    required AiModelCandidate candidate,
    required List<Content> promptContent,
  }) async {
    try {
      return await runner(
        candidate: candidate,
        promptContent: promptContent,
        streamChunkTimeout: chunkTimeout,
        attemptTimeout: timeout,
        useThinkingConfig: candidate.thinkingLevel != null,
      );
    } on ServerException catch (e) {
      final msg = e.message.toLowerCase();
      if (candidate.thinkingLevel != null && msg.contains('thinking')) {
        return runner(
          candidate: candidate,
          promptContent: promptContent,
          streamChunkTimeout: chunkTimeout,
          attemptTimeout: timeout,
          useThinkingConfig: false,
        );
      }
      rethrow;
    }
  }

  Future<AiStreamAttemptResult> _runLiveStreamAttempt({
    required AiModelCandidate candidate,
    required List<Content> promptContent,
    required Duration streamChunkTimeout,
    required Duration attemptTimeout,
    required bool useThinkingConfig,
  }) async {
    final httpClient = http.Client();
    final buffer = StringBuffer();
    FinishReason? lastFinishReason;
    var receivedAnyChunk = false;

    try {
      final config = GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: _responseSchema,
        maxOutputTokens: maxOutputTokens,
        thinkingConfig: useThinkingConfig && candidate.thinkingLevel != null
            ? ThinkingConfig.withThinkingLevel(candidate.thinkingLevel)
            : null,
      );
      final model = FirebaseAI.googleAI().generativeModel(
        model: candidate.model,
        systemInstruction: Content.system(_systemPrompt),
        generationConfig: config,
        httpClient: httpClient,
      );

      final deadline = DateTime.now().add(attemptTimeout);
      final stream = model
          .generateContentStream(promptContent)
          .timeout(streamChunkTimeout);

      await for (final chunk in stream) {
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException(
            'AI stream exceeded ${attemptTimeout.inSeconds}s attempt limit.',
          );
        }
        final text = chunk.text;
        if (text != null && text.isNotEmpty) {
          receivedAnyChunk = true;
          buffer.write(text);
        }
        final reason = chunk.candidates.firstOrNull?.finishReason;
        if (reason != null) {
          lastFinishReason = reason;
        }
      }

      return AiStreamAttemptResult(
        text: buffer.toString(),
        finishReason: lastFinishReason,
      );
    } on FormatException catch (e) {
      // Proxy HTML errors (e.g., 502/503) before any JSON chunk arrive as FormatException.
      if (!receivedAnyChunk) {
        throw ServerException('Transient AI stream error: ${e.message}');
      }
      rethrow;
    } finally {
      httpClient.close();
    }
  }

  static List<Content> _buildPromptContent(ExamScheduleInput input) => switch (input) {
        DirectDigitalPdfScheduleInput(:final fileName, :final pdfBytes) => [
            Content.multi([
              TextPart(
                'Extract all exam sessions from this digital PDF timetable ($fileName). '
                'Carefully propagate merged DATE, TIME, COURSE, INVIGILATOR, and VENUE cells.',
              ),
              InlineDataPart('application/pdf', pdfBytes),
            ]),
          ],
        DirectCsvScheduleInput(:final fileName, :final csvText) => [
            Content.text(
              'Extract all exam sessions from this CSV timetable ($fileName).\n'
              'Raw CSV content:\n$csvText',
            ),
          ],
        DirectXlsxScheduleInput(:final fileName, :final sheetsSummary) => [
            Content.text(
              'Extract all exam sessions from this Excel workbook ($fileName).\n'
              'Decoded sheets and rows:\n$sheetsSummary',
            ),
          ],
        ScannedPdfOcrScheduleInput(:final fileName, :final ocrText) => [
            Content.text(
              'Extract all exam sessions from this OCR text extracted from scanned PDF ($fileName).\n'
              'OCR Text:\n$ocrText',
            ),
          ],
      };

  static List<Map<String, dynamic>> _decodeExamsList(String rawText) {
    final cleaned = _stripMarkdownFences(rawText);
    final decoded = jsonDecode(cleaned);
    final List<dynamic> list;
    if (decoded is Map && decoded['exams'] is List) {
      list = decoded['exams'] as List<dynamic>;
    } else if (decoded is List) {
      list = decoded;
    } else {
      throw const FormatException('AI response did not contain an exams array.');
    }

    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  static String _stripMarkdownFences(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      final lastFence = trimmed.lastIndexOf('```');
      if (firstNewline != -1 && lastFence > firstNewline) {
        return trimmed.substring(firstNewline + 1, lastFence).trim();
      }
    }
    return trimmed;
  }
}

final examScheduleAiServiceProvider = Provider<ExamScheduleAiService>(
  (_) => FirebaseAiExamScheduleService(),
);
