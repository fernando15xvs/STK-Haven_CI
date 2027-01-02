import 'package:core/domain/models/activity_review_period.dart';
import 'package:core/domain/models/workout_session.dart';

class CalendarHeatmapDay {
  final DateTime date;
  final int workoutCount;
  final bool isInPeriod;

  const CalendarHeatmapDay({
    required this.date,
    required this.workoutCount,
    required this.isInPeriod,
  });

  bool get isActive => isInPeriod && workoutCount > 0;
}

/// Calendar-ready snapshot of recorded workout days.
///
/// Every active day has the same visual meaning. Multiple sessions on one day
/// are retained for accessible detail, but do not receive a stronger score.
class CalendarHeatmapSnapshot {
  final DateTime startDate;
  final DateTime endDate;
  final List<CalendarHeatmapDay> days;
  final int activeDays;
  final int totalWorkouts;

  const CalendarHeatmapSnapshot({
    required this.startDate,
    required this.endDate,
    required this.days,
    required this.activeDays,
    required this.totalWorkouts,
  });

  factory CalendarHeatmapSnapshot.fromSessions(
    Iterable<WorkoutSession> sessions, {
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final normalizedStart = _dateOnly(startDate);
    final normalizedEnd = _dateOnly(endDate);

    if (normalizedEnd.isBefore(normalizedStart)) {
      throw ArgumentError.value(
        endDate,
        'endDate',
        'Must be on or after startDate.',
      );
    }

    final workoutCounts = <DateTime, int>{};
    for (final session in sessions) {
      final date = _dateOnly(session.finishedAt.toLocal());
      if (date.isBefore(normalizedStart) || date.isAfter(normalizedEnd)) {
        continue;
      }
      workoutCounts[date] = (workoutCounts[date] ?? 0) + 1;
    }

    final gridStart = DateTime(normalizedStart.year, normalizedStart.month,
      normalizedStart.day - normalizedStart.weekday + DateTime.monday);
    final gridEnd = DateTime(normalizedEnd.year, normalizedEnd.month,
      normalizedEnd.day + DateTime.sunday - normalizedEnd.weekday);

    final days = <CalendarHeatmapDay>[];
    for (
      var date = gridStart;
      !date.isAfter(gridEnd);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final isInPeriod =
          !date.isBefore(normalizedStart) && !date.isAfter(normalizedEnd);
      days.add(
        CalendarHeatmapDay(
          date: date,
          workoutCount: isInPeriod ? workoutCounts[date] ?? 0 : 0,
          isInPeriod: isInPeriod,
        ),
      );
    }

    return CalendarHeatmapSnapshot(
      startDate: normalizedStart,
      endDate: normalizedEnd,
      days: List<CalendarHeatmapDay>.unmodifiable(days),
      activeDays: workoutCounts.length,
      totalWorkouts: workoutCounts.values.fold(0, (total, count) => total + count),
    );
  }

  int get weekCount => days.length ~/ 7;

  bool get hasActivity => totalWorkouts > 0;

  CalendarHeatmapDay? dayFor(DateTime value) {
    final target = _dateOnly(value);
    for (final day in days) {
      if (day.date == target) return day;
    }
    return null;
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }
}

/// A month always retains its actual calendar geometry. Outside-window days
/// remain unobserved rather than being incorrectly counted as rest.
class CalendarActivityMonth {
  const CalendarActivityMonth(this.month, this.days);
  final DateTime month;
  final List<CalendarHeatmapDay> days;
  int get activeDays => days.where((d) => d.isActive).length;
  int get totalWorkouts => days.fold(0, (n,d) => n+d.workoutCount);
  int get leadingDays => month.weekday - DateTime.monday;
}

/// Shared month representation for rolling and annual calendars.
List<CalendarActivityMonth> activityMonths(CalendarHeatmapSnapshot snapshot, {bool fullYear=false}) {
  final byDate = {for (final day in snapshot.days) day.date: day};
  final result = <CalendarActivityMonth>[];
  for (var month = DateTime(snapshot.startDate.year,snapshot.startDate.month);
      !month.isAfter(fullYear ? DateTime(snapshot.startDate.year,12,31) : snapshot.endDate);
      month = DateTime(month.year,month.month+1)) {
    final count = DateTime(month.year,month.month+1,0).day;
    result.add(CalendarActivityMonth(month,List.unmodifiable([
      for(var d=1;d<=count;d++)
        byDate[DateTime(month.year,month.month,d)] ??
          CalendarHeatmapDay(date:DateTime(month.year,month.month,d),workoutCount:0,isInPeriod:false),
    ])));
  }
  return List.unmodifiable(result);
}

class ActivityYear {
  const ActivityYear(this.year,this.snapshot);
  final int year;
  final CalendarHeatmapSnapshot snapshot;
}

/// Indexed once per observation, not once per painted day. The view lazily
/// builds year sections, and the original sessions remain available by ID.
class ActivityHistory {
  const ActivityHistory._(this.years,this._byDay,this.asOf);
  final List<ActivityYear> years;
  final Map<DateTime,List<WorkoutSession>> _byDay;
  final DateTime asOf;

  factory ActivityHistory.fromSessions(Iterable<WorkoutSession> eligible,{required DateTime now}) {
    final today=CalendarHeatmapSnapshot._dateOnly(now.toLocal());
    final byYear=<int,List<WorkoutSession>>{};
    final byDay=<DateTime,List<WorkoutSession>>{};
    final seen=<String>{};
    for(final s in eligible) {
      if(s.finishedAt.isAfter(now)||!seen.add(s.id))continue;
      final date=CalendarHeatmapSnapshot._dateOnly(s.finishedAt.toLocal());
      byYear.putIfAbsent(date.year,()=>[]).add(s);
      byDay.putIfAbsent(date,()=>[]).add(s);
    }
    final keys=byYear.keys.toList()..sort((a,b)=>b.compareTo(a));
    return ActivityHistory._(List.unmodifiable([
      for(final year in keys)
        ActivityYear(year,CalendarHeatmapSnapshot.fromSessions(byYear[year]!,
          startDate:DateTime(year,1,1),
          endDate:year==today.year?today:DateTime(year,12,31))),
    ]),Map.unmodifiable(byDay.map((date,sessions)=>MapEntry(date,
      List<WorkoutSession>.unmodifiable(sessions..sort((a,b){
        final order=b.finishedAt.compareTo(a.finishedAt);
        return order==0?a.id.compareTo(b.id):order;
      }))))),today);
  }

  /// Filter the already eligible, deduplicated activity cohort, without
  /// consulting storage or re-evaluating the original observation instant.
  List<String> get gymNames => (_byDay.values.expand((sessions)=>sessions)
    .map((s)=>s.gymNameSnapshot).whereType<String>()
    .where((name)=>name.isNotEmpty).toSet().toList()..sort());

  ActivityHistory forGym(String? gym) {
    if(gym==null)return this;
    // All records were bounded by the original clock in fromSessions.
    // Rebuilding with the end of asOf retains its day, including late sessions.
    final end=DateTime(asOf.year,asOf.month,asOf.day+1)
      .subtract(const Duration(microseconds:1));
    return ActivityHistory.fromSessions(
      _byDay.values.expand((sessions)=>sessions)
        .where((session)=>(session.gymNameSnapshot??'')==gym),
      now:end,
    );
  }

  /// Reuse the history index, keeping saved date views free of record copies.
  List<DateTime> daysInPeriod(ActivityReviewPeriod period) =>
      _byDay.keys.where(period.contains).toList()
        ..sort((a, b) => b.compareTo(a));

  int get activeDays => _byDay.length;
  int get totalWorkouts => _byDay.values.fold(0,(n,s)=>n+s.length);
  int get maxActiveDays => years.fold(0,(n,y)=>y.snapshot.activeDays>n?y.snapshot.activeDays:n);
  List<WorkoutSession> sessionsOn(DateTime date) =>
      _byDay[CalendarHeatmapSnapshot._dateOnly(date.toLocal())]??const [];

  CalendarHeatmapSnapshot monthSnapshot(DateTime month) {
    final start=DateTime(month.year,month.month);
    final end=DateTime(month.year,month.month+1,0);
    if (start.isAfter(asOf)) throw ArgumentError('Future month');
    final observedEnd=end.isAfter(asOf)?asOf:end;
    return CalendarHeatmapSnapshot.fromSessions([
      for(var day=start;!day.isAfter(observedEnd);day=DateTime(day.year,day.month,day.day+1))
        ...sessionsOn(day),
    ],startDate:start,endDate:observedEnd);
  }
}
