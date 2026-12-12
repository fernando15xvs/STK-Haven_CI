/// A single inactivity nudge plus one later follow-up, without auto-finishing.
class UnfinishedWorkoutReminderPolicy {
  const UnfinishedWorkoutReminderPolicy._();
  static const firstDelay = Duration(hours: 3);
  static const followUpDelay = Duration(hours: 24);

  static bool isStale(DateTime lastActivityAt, DateTime now) =>
      !now.isBefore(lastActivityAt.add(firstDelay));

  /// Reopening or touching a draft after midnight must not suppress review.
  static bool requiresFinishReview(DateTime startedAt, DateTime lastActivityAt, DateTime now) {
    final start=startedAt.toLocal(), end=now.toLocal();
    return start.year!=end.year || start.month!=end.month || start.day!=end.day ||
      isStale(lastActivityAt,now);
  }

  static DateTime? reviewedFinishAt(DateTime startedAt,DateTime now,int minutes) {
    if(minutes<1 || minutes>720)return null;
    final end=startedAt.add(Duration(minutes:minutes));
    return end.isAfter(now)?null:end;
  }

  static List<DateTime> upcoming({
    required DateTime lastActivityAt,
    required DateTime now,
  }) => [
        lastActivityAt.add(firstDelay),
        lastActivityAt.add(followUpDelay),
      ].where((date) => date.isAfter(now)).toList(growable: false);
}
