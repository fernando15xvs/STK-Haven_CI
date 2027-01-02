/// A named, saved view of historical dates. It is not a training prescription
/// and never creates routines, goals, scheduled exercises or workout records.
class ActivityReviewPeriod {
  const ActivityReviewPeriod._(this.id, this.name, this.fromDay, this.throughDay);

  final String id;
  final String name;
  final DateTime fromDay;
  final DateTime throughDay;

  static DateTime day(DateTime date) => DateTime(date.year, date.month, date.day);

  static ActivityReviewPeriod? create({
    required String id,
    required String name,
    required DateTime fromDay,
    required DateTime throughDay,
    required DateTime now,
  }) {
    final from = day(fromDay);
    final through = day(throughDay);
    final label = name.trim();
    if (id.trim().isEmpty || id.length > 100 || label.isEmpty || label.length > 80 ||
        from.year < 1900 || through.year > 9999 || through.isBefore(from) || through.isAfter(day(now.toLocal()))) {
      return null;
    }
    return ActivityReviewPeriod._(id, label, from, through);
  }

  bool contains(DateTime instant) {
    final local = day(instant.toLocal());
    return !local.isBefore(fromDay) && !local.isAfter(throughDay);
  }

  static ActivityReviewPeriod? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['name'] is! String ||
        raw['fromDay'] is! String || raw['throughDay'] is! String) return null;
    final from = _parseDay(raw['fromDay'] as String);
    final through = _parseDay(raw['throughDay'] as String);
    if (from == null || through == null) return null;
    // Do not discard an existing saved view when restoring on a device whose
    // clock is incorrect. Creation/edit validates against the current date.
    return create(id: raw['id'] as String, name: raw['name'] as String,
      fromDay: from, throughDay: through, now: through);
  }

  static List<ActivityReviewPeriod> readList(Object? raw) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final periods = <ActivityReviewPeriod>[];
    for (final value in raw) {
      final period = fromJson(value);
      if (period != null && seen.add(period.id)) periods.add(period);
    }
    return List.unmodifiable(periods);
  }

  // Accept the first candidate's local-midnight representation as well as
  // the calendar-only schema. Reject invalid date normalization on import.
  static DateTime? _parseDay(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:T00:00:00\.000)?$')
        .firstMatch(value);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) return null;
    return parsed;
  }

  static String _encodeDay(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'fromDay': _encodeDay(fromDay),
    'throughDay': _encodeDay(throughDay),
  };
}
