// Developed by @Ramana Code Softwares

/// Weekly opening hours of the driving school, stored in School Settings as
/// `timings: { mon: {open: true, from: "06:00", to: "20:00"}, ... }`.
class SchoolTimings {
  SchoolTimings._();

  static const days = <(String, String, String)>[
    ('mon', 'Monday', 'Mon'),
    ('tue', 'Tuesday', 'Tue'),
    ('wed', 'Wednesday', 'Wed'),
    ('thu', 'Thursday', 'Thu'),
    ('fri', 'Friday', 'Fri'),
    ('sat', 'Saturday', 'Sat'),
    ('sun', 'Sunday', 'Sun'),
  ];

  static Map<String, Map<String, dynamic>> defaults() => {
        for (final d in days) d.$1: {'open': d.$1 != 'sun', 'from': '06:00', 'to': '20:00'},
      };

  /// Saved timings merged over the defaults (so a missing day never breaks the page).
  static Map<String, Map<String, dynamic>> from(Object? raw) {
    final result = defaults();
    if (raw is Map) {
      for (final d in days) {
        final v = raw[d.$1];
        if (v is Map) {
          result[d.$1] = {
            'open': v['open'] != false,
            'from': (v['from'] as String?) ?? '06:00',
            'to': (v['to'] as String?) ?? '20:00',
          };
        }
      }
    }
    return result;
  }

  /// "18:30" -> "6:30 PM"
  static String clock(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first) ?? 0;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final suffix = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $suffix';
  }

  /// Readable lines, e.g. [("Mon - Sat", "6:00 AM - 8:00 PM"), ("Sun", "Closed")].
  static List<(String, String)> lines(Object? raw) {
    final t = from(raw);
    final groups = <(List<String>, String)>[];
    for (final d in days) {
      final day = t[d.$1]!;
      final text = day['open'] == true ? '${clock('${day['from']}')} - ${clock('${day['to']}')}' : 'Closed';
      if (groups.isNotEmpty && groups.last.$2 == text) {
        groups.last.$1.add(d.$3);
      } else {
        groups.add(([d.$3], text));
      }
    }
    return [
      for (final g in groups) (g.$1.length == 1 ? g.$1.first : '${g.$1.first} - ${g.$1.last}', g.$2),
    ];
  }
}
