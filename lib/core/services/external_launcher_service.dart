import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Builds WhatsApp deep links and opens external URLs via the native Android
/// `MethodChannel` configured in `MainActivity.kt` (requiring zero extra packages).
class ExternalLauncherService {
  const ExternalLauncherService();

  static const _channel = MethodChannel('com.utm.seattap/external_launcher');

  /// Normalizes a phone number into digits suitable for `https://wa.me/<digits>`.
  /// Converts local Malaysian numbers starting with `01...` to `601...`.
  static String normalizeWhatsAppPhone(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('00')) return digits.substring(2);
    if (digits.startsWith('0') && digits.length >= 9) {
      return '60${digits.substring(1)}';
    }
    return digits;
  }

  static String buildAbsenteeWhatsAppUrl({
    required String phone,
    required String studentName,
    required String courseCode,
    required String venue,
  }) {
    final cleanPhone = normalizeWhatsAppPhone(phone);
    final greetingName = studentName.trim().isEmpty ? 'Student' : studentName.trim();
    final examLabel = courseCode.trim().isEmpty ? 'your scheduled exam' : courseCode.trim();
    final venueLabel = venue.trim().isEmpty ? 'the assigned exam hall' : venue.trim();
    final message = Uri.encodeComponent(
      'Hi $greetingName, please report to $venueLabel immediately for $examLabel.',
    );
    return 'https://wa.me/$cleanPhone?text=$message';
  }

  Future<bool> openUrl(String url) async {
    try {
      final opened = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return opened ?? false;
    } catch (_) {
      return false;
    }
  }
}

final externalLauncherServiceProvider =
    Provider<ExternalLauncherService>((_) => const ExternalLauncherService());
