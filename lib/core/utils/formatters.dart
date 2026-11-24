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

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}
