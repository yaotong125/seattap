import 'package:intl/intl.dart';

abstract final class Fmt {
  static final _time = DateFormat('h:mm a');
  static final _day = DateFormat('EEE, d MMM');

  static String time(DateTime d) => _time.format(d);

  static String timeRange(DateTime a, DateTime b) => '${time(a)} – ${time(b)}';

  /// "Today", "Tomorrow" or "Mon, 24 Nov".
  static String relativeDay(DateTime d, DateTime now) {
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = day.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    if (diff == -1) return 'Yesterday';
    return _day.format(d);
  }

  static String greeting(DateTime now) {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  static const _honorificTokens = {
    'assoc',
    'prof',
    'ts',
    'ir',
    'dr',
    'mr',
    'mrs',
    'ms',
    'miss',
    'en',
    'encik',
    'pn',
    'puan',
    'cik',
    'hj',
    'hjh',
    'haji',
    'hajah',
    'dato',
    "dato'",
    'datuk',
  };

  static const _connectorTokens = {'bin', 'binti', 'bt', 'a/l', 'a/p', '@'};

  static List<String> _nameTokensWithoutHonorifics(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return const [];
    var start = 0;
    while (start < parts.length - 1) {
      final cleaned = parts[start].toLowerCase().replaceAll(RegExp(r'[.,]'), '');
      if (_honorificTokens.contains(cleaned)) {
        start++;
      } else {
        break;
      }
    }
    return parts.sublist(start);
  }

  /// First given name after skipping leading academic or Malay honorifics.
  static String firstName(String name) {
    final tokens = _nameTokensWithoutHonorifics(name);
    if (tokens.isEmpty) return '';
    return tokens.first;
  }

  /// Up to two initials, ignoring honorific prefixes and patronymic connectors.
  static String initials(String name) {
    final tokens = _nameTokensWithoutHonorifics(name);
    if (tokens.isEmpty) return '?';
    final meaningful = tokens.where((p) {
      final cleaned = p.toLowerCase().replaceAll(RegExp(r'[.,]'), '');
      return !_connectorTokens.contains(cleaned) && !_honorificTokens.contains(cleaned);
    }).toList();
    final source = meaningful.isNotEmpty ? meaningful : tokens;
    if (source.length == 1) return source.first[0].toUpperCase();
    return (source.first[0] + source.last[0]).toUpperCase();
  }
}
