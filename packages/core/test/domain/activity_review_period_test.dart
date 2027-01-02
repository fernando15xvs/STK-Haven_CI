import 'package:core/domain/models/activity_review_period.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime(2027, 1, 2);
  ActivityReviewPeriod? period({DateTime? from, DateTime? through, String name = 'Revisión'}) =>
      ActivityReviewPeriod.create(id: 'review', name: name,
        fromDay: from ?? DateTime(2026, 12, 31), throughDay: through ?? today, now: today);

  test('saved historical range includes both endpoints without creating sessions', () {
    final review = period()!;
    expect(review.contains(DateTime(2026, 12, 30, 23, 59)), isFalse);
    expect(review.contains(DateTime(2026, 12, 31)), isTrue);
    expect(review.contains(DateTime(2027, 1, 2, 23, 59)), isTrue);
    expect(review.contains(DateTime(2027, 1, 3)), isFalse);
    expect(period(through: DateTime(2027, 1, 3)), isNull);
    expect(period(from: DateTime(2027, 1, 3)), isNull);
    expect(period(name: ' '), isNull);
  });

  test('saved view preferences survive settings round-trip and old settings', () {
    final old = SettingsState.fromJson({});
    expect(old.activityReviewPeriods, isEmpty);
    final saved = old.copyWith(activityReviewPeriods: [period()!]);
    final restored = SettingsState.fromJson(saved.toJson());
    expect(restored.activityReviewPeriods.single.toJson(), saved.activityReviewPeriods.single.toJson());
    final changed = restored.copyWith(vibrationEnabled: false);
    expect(changed.activityReviewPeriods.single.id, 'review');
    expect(changed.vibrationEnabled, isFalse);
    final invalid = SettingsState.fromJson({'activityReviewPeriods': [
      period()!.toJson(), period()!.toJson(), {'id': 7}, null,
    ]});
    expect(invalid.activityReviewPeriods.length, 1);
  });

  test('calendar-only backup rejects impossible dates and accepts prior midnight schema', () {
    final saved = period()!.toJson();
    expect(saved['fromDay'], '2026-12-31');
    expect(saved['throughDay'], '2027-01-02');
    expect(ActivityReviewPeriod.fromJson({
      ...saved, 'fromDay': '2026-12-31T00:00:00.000',
    })?.toJson(), saved);
    for (final invalid in ['2026-02-30', '2026-13-01', '2026-12-31T23:00:00Z',
      '1899-12-31', '2026-00-01']) {
      expect(ActivityReviewPeriod.fromJson({...saved, 'fromDay': invalid}), isNull);
    }
  });

  test('period reuses the existing history index and excludes other dates', () {
    WorkoutSession record(String id, DateTime date) => WorkoutSession(
      id: id, routineNameSnapshot: 'Registro', startedAt: date,
      finishedAt: date, durationSeconds: 0, exercises: const [],
    );
    final history = ActivityHistory.fromSessions([
      record('before', DateTime(2026,12,30)),
      record('first', DateTime(2026,12,31)),
      record('last', DateTime(2027,1,2,12)),
    ], now: DateTime(2027,1,2,23));
    expect(history.daysInPeriod(period()!), [today, DateTime(2026,12,31)]);
    expect(history.sessionsOn(today).single.id, 'last');
    expect(history.totalWorkouts, 3);
  });
}
