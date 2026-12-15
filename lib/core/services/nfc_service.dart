import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart';

enum NfcScanAvailability { enabled, disabled, unsupported }

/// Lightweight, self-contained NDEF record representation so SeatTap can parse
/// and unit-test Type 2 (NTAG215) records without importing transitive packages.
class RawNdefRecord {
  const RawNdefRecord({
    required this.tnf,
    required this.type,
    required this.payload,
  });

  /// TNF values per NFC Forum NDEF spec:
  /// 0 = Empty, 1 = Well-Known, 2 = MIME Media, 3 = Absolute URI, 4 = External, 5 = Unknown.
  final int tnf;
  final Uint8List type;
  final Uint8List payload;
}

/// Pure parser for NFC Forum Type 2 (NTAG215, 504 bytes total / 496 bytes user NDEF)
/// payloads so tag decoding can be exhaustively unit-tested without hardware.
abstract final class Ntag215PayloadParser {
  static const List<String> _uriPrefixes = [
    '',
    'http://www.',
    'https://www.',
    'http://',
    'https://',
    'tel:',
    'mailto:',
    'ftp://anonymous:anonymous@',
    'ftp://ftp.',
    'ftps://',
    'sftp://',
    'smb://',
    'nfs://',
    'ftp://',
    'dav://',
    'news:',
    'telnet://',
    'imap:',
    'rtsp://',
    'urn:',
    'pop:',
    'sip:',
    'sips:',
    'tftp:',
    'btspp://',
    'btl2cap://',
    'btgoep://',
    'tcpobex://',
    'irdaobex://',
    'file://',
    'urn:epc:id:',
    'urn:epc:tag:',
    'urn:epc:pat:',
    'urn:epc:raw:',
    'urn:epc:',
    'urn:nfc:',
  ];

  /// Extracts a student Matric ID from a list of [RawNdefRecord]s.
  static String? extractMatricId(Iterable<RawNdefRecord> records) {
    for (final record in records) {
      final parsed = extractFromRecord(record);
      if (parsed != null && parsed.isNotEmpty) return parsed;
    }
    return null;
  }

  /// Extracts a Matric ID from a single [RawNdefRecord].
  static String? extractFromRecord(RawNdefRecord record) {
    final payload = record.payload;
    if (payload.isEmpty) return null;

    // TNF 0x01: NFC Forum Well-Known Type
    if (record.tnf == 0x01) {
      // Well-Known Text Record ('T' == 0x54)
      if (record.type.length == 1 && record.type[0] == 0x54) {
        return _decodeWellKnownText(payload);
      }
      // Well-Known URI Record ('U' == 0x55)
      if (record.type.length == 1 && record.type[0] == 0x55) {
        return _decodeWellKnownUri(payload);
      }
    }

    // TNF 0x02 (Media), 0x03 (Absolute URI), 0x04 (External), 0x05 (Unknown)
    if (record.tnf >= 0x02 && record.tnf <= 0x05) {
      final raw = _tryDecodeUtf8(payload);
      if (raw != null) return _sanitizeMatricCandidate(raw);
    }

    return null;
  }

  /// Decodes binary NDEF message wire bytes into [RawNdefRecord]s.
  static List<RawNdefRecord> decodeNdefWireBytes(Uint8List bytes) {
    final records = <RawNdefRecord>[];
    var offset = 0;

    while (offset < bytes.length) {
      final header = bytes[offset++];
      final messageEnd = (header & 0x40) != 0;
      final shortRecord = (header & 0x10) != 0;
      final hasId = (header & 0x08) != 0;
      final tnf = header & 0x07;

      if (offset >= bytes.length) break;
      final typeLength = bytes[offset++];

      int payloadLength;
      if (shortRecord) {
        if (offset >= bytes.length) break;
        payloadLength = bytes[offset++];
      } else {
        if (offset + 3 >= bytes.length) break;
        payloadLength = (bytes[offset] << 24) |
            (bytes[offset + 1] << 16) |
            (bytes[offset + 2] << 8) |
            bytes[offset + 3];
        offset += 4;
      }

      var idLength = 0;
      if (hasId) {
        if (offset >= bytes.length) break;
        idLength = bytes[offset++];
      }

      if (offset + typeLength + idLength + payloadLength > bytes.length) break;
      final type = bytes.sublist(offset, offset + typeLength);
      offset += typeLength;
      offset += idLength; // Skip optional record ID
      final payload = bytes.sublist(offset, offset + payloadLength);
      offset += payloadLength;

      records.add(RawNdefRecord(tnf: tnf, type: type, payload: payload));
      if (messageEnd) break;
    }

    return records;
  }

  /// Encodes a list of [RawNdefRecord]s into NDEF binary wire format (for tests & tag helpers).
  static Uint8List encodeNdefWireBytes(List<RawNdefRecord> records) {
    final builder = BytesBuilder();
    for (var i = 0; i < records.length; i++) {
      final r = records[i];
      final shortRecord = r.payload.length <= 255;
      var header = r.tnf & 0x07;
      if (i == 0) header |= 0x80; // MB
      if (i == records.length - 1) header |= 0x40; // ME
      if (shortRecord) header |= 0x10; // SR

      builder.addByte(header);
      builder.addByte(r.type.length);
      if (shortRecord) {
        builder.addByte(r.payload.length);
      } else {
        final len = r.payload.length;
        builder
          ..addByte((len >> 24) & 0xFF)
          ..addByte((len >> 16) & 0xFF)
          ..addByte((len >> 8) & 0xFF)
          ..addByte(len & 0xFF);
      }
      builder.add(r.type);
      builder.add(r.payload);
    }
    return builder.toBytes();
  }

  /// Parses raw Type 2 (NTAG215) memory bytes starting from user memory Page 4
  /// (TLV format: 0x00 NULL, 0x01 Lock Control, 0x02 Memory Control, 0x03 NDEF, 0xFE Terminator).
  static String? extractFromType2UserMemory(Uint8List userMemory) {
    var i = 0;
    while (i < userMemory.length) {
      final tag = userMemory[i++];
      if (tag == 0x00) continue;
      if (tag == 0xFE) break;

      if (i >= userMemory.length) break;
      int length = userMemory[i++];
      if (length == 0xFF) {
        if (i + 1 >= userMemory.length) break;
        length = (userMemory[i] << 8) | userMemory[i + 1];
        i += 2;
      }

      if (i + length > userMemory.length) break;
      final value = userMemory.sublist(i, i + length);
      i += length;

      if (tag == 0x03 && value.isNotEmpty) {
        final records = decodeNdefWireBytes(value);
        final matric = extractMatricId(records);
        if (matric != null && matric.isNotEmpty) return matric;

        final fallback = _tryDecodeUtf8(value);
        if (fallback != null) {
          final clean = _sanitizeMatricCandidate(fallback);
          if (clean != null) return clean;
        }
      }
    }
    return null;
  }

  /// Builds a standard NFC Forum Well-Known Text [RawNdefRecord].
  static RawNdefRecord createTextRecord(String text, {String languageCode = 'en'}) {
    final langBytes = ascii.encode(languageCode);
    final textBytes = utf8.encode(text);
    final statusByte = langBytes.length & 0x3F; // UTF-8 (bit 7 = 0)
    final payload = Uint8List(1 + langBytes.length + textBytes.length)
      ..[0] = statusByte
      ..setRange(1, 1 + langBytes.length, langBytes)
      ..setRange(1 + langBytes.length, 1 + langBytes.length + textBytes.length, textBytes);
    return RawNdefRecord(
      tnf: 0x01,
      type: Uint8List.fromList(const [0x54]),
      payload: payload,
    );
  }

  static String? _decodeWellKnownText(Uint8List payload) {
    if (payload.isEmpty) return null;
    final status = payload[0];
    final isUtf16 = (status & 0x80) != 0;
    final langLength = status & 0x3F;
    if (1 + langLength > payload.length) return null;
    final textBytes = payload.sublist(1 + langLength);
    if (textBytes.isEmpty) return null;

    final decoded = isUtf16 ? _tryDecodeUtf16(textBytes) : _tryDecodeUtf8(textBytes);
    return decoded == null ? null : _sanitizeMatricCandidate(decoded);
  }

  static String? _decodeWellKnownUri(Uint8List payload) {
    if (payload.isEmpty) return null;
    final prefixCode = payload[0];
    final prefix = prefixCode < _uriPrefixes.length ? _uriPrefixes[prefixCode] : '';
    final rest = _tryDecodeUtf8(payload.sublist(1));
    if (rest == null) return null;
    final fullUri = '$prefix$rest'.trim();
    return _extractMatricFromUriOrText(fullUri);
  }

  static String? _extractMatricFromUriOrText(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri != null && (uri.hasScheme || uri.hasQuery)) {
      final fromQuery = uri.queryParameters['matric_id'] ??
          uri.queryParameters['matricId'] ??
          uri.queryParameters['matric'] ??
          uri.queryParameters['id'];
      if (fromQuery != null && fromQuery.trim().isNotEmpty) {
        return _sanitizeMatricCandidate(fromQuery);
      }
      if (uri.pathSegments.isNotEmpty) {
        return _sanitizeMatricCandidate(uri.pathSegments.last);
      }
    }
    return _sanitizeMatricCandidate(raw);
  }

  static String? _sanitizeMatricCandidate(String raw) {
    final trimmed = raw.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          final v = decoded['matric_id'] ?? decoded['matricId'] ?? decoded['matric'];
          if (v is String && v.trim().isNotEmpty) {
            return v.trim().toUpperCase();
          }
        }
      } catch (_) {}
    }

    final kvMatch =
        RegExp(r'^(?:matric_id|matricid|matric|id)\s*[:=]\s*([A-Za-z0-9_-]+)$', caseSensitive: false)
            .firstMatch(trimmed);
    if (kvMatch != null) {
      return kvMatch.group(1)!.trim().toUpperCase();
    }

    if (!RegExp(r'^[A-Za-z0-9_-]{3,24}$').hasMatch(trimmed)) {
      return null;
    }
    return trimmed.toUpperCase();
  }

  static String? _tryDecodeUtf8(Uint8List bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: false);
    } catch (_) {
      return null;
    }
  }

  static String? _tryDecodeUtf16(Uint8List bytes) {
    if (bytes.length < 2) return null;
    var offset = 0;
    var littleEndian = false;
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
      littleEndian = true;
      offset = 2;
    } else if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
      littleEndian = false;
      offset = 2;
    }
    final units = <int>[];
    for (var i = offset; i + 1 < bytes.length; i += 2) {
      final code = littleEndian
          ? (bytes[i] | (bytes[i + 1] << 8))
          : ((bytes[i] << 8) | bytes[i + 1]);
      units.add(code);
    }
    return String.fromCharCodes(units);
  }
}

abstract class NfcService {
  Future<NfcScanAvailability> checkAvailability();

  Future<void> startSession({
    required ValueChanged<String> onMatricId,
    required ValueChanged<String> onTagError,
  });

  Future<void> stopSession();
}

/// Hardware NFC reader implementation for Type 2 (NTAG215) tags using `nfc_manager`.
class NfcManagerService implements NfcService {
  bool _sessionActive = false;

  @override
  Future<NfcScanAvailability> checkAvailability() async {
    try {
      final availability = await NfcManager.instance.checkAvailability();
      return switch (availability) {
        NfcAvailability.enabled => NfcScanAvailability.enabled,
        NfcAvailability.disabled => NfcScanAvailability.disabled,
        NfcAvailability.unsupported => NfcScanAvailability.unsupported,
      };
    } catch (_) {
      return NfcScanAvailability.unsupported;
    }
  }

  @override
  Future<void> startSession({
    required ValueChanged<String> onMatricId,
    required ValueChanged<String> onTagError,
  }) async {
    final availability = await checkAvailability();
    if (availability != NfcScanAvailability.enabled) return;

    if (_sessionActive) {
      await stopSession();
    }

    try {
      _sessionActive = true;
      await NfcManager.instance.startSession(
        pollingOptions: const {NfcPollingOption.iso14443},
        noPlatformSoundsAndroid: true,
        onDiscovered: (NfcTag tag) async {
          try {
            final matricId = await _readNtag215Tag(tag);
            if (matricId != null && matricId.isNotEmpty) {
              onMatricId(matricId);
            } else {
              onTagError(
                'Could not read a valid Matric ID from this NFC tag. '
                'Ensure the NTAG215 card contains an NDEF Text record.',
              );
            }
          } catch (_) {
            onTagError('Tag read interrupted. Hold the card steady against the device.');
          }
        },
      );
    } catch (_) {
      _sessionActive = false;
    }
  }

  Future<String?> _readNtag215Tag(NfcTag tag) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final ndef = NdefAndroid.from(tag);
      if (ndef != null) {
        final message = ndef.cachedNdefMessage ?? await ndef.getNdefMessage();
        if (message != null) {
          final rawRecords = message.records
              .map(
                (r) => RawNdefRecord(
                  tnf: r.typeNameFormat.index,
                  type: r.type,
                  payload: r.payload,
                ),
              )
              .toList();
          final parsed = Ntag215PayloadParser.extractMatricId(rawRecords);
          if (parsed != null) return parsed;
        }
      }

      // Fallback: Read Type 2 (NTAG215 / MIFARE Ultralight) user memory pages 4..36 directly.
      final ultralight = MifareUltralightAndroid.from(tag);
      if (ultralight != null) {
        final buffer = BytesBuilder();
        for (var page = 4; page <= 36; page += 4) {
          final chunk = await ultralight.readPages(pageOffset: page);
          buffer.add(chunk);
          if (chunk.contains(0xFE)) break;
        }
        return Ntag215PayloadParser.extractFromType2UserMemory(buffer.toBytes());
      }
    }
    return null;
  }

  @override
  Future<void> stopSession() async {
    if (!_sessionActive) return;
    _sessionActive = false;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }
}

final nfcServiceProvider = Provider<NfcService>((_) => NfcManagerService());
