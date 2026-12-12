import 'package:core/features/workout/application/unfinished_workout_reminder_policy.dart';
import 'package:test/test.dart';

void main() {
  final started = DateTime(2026, 10, 10, 10);
  test('three hour threshold is inclusive', () {
    expect(UnfinishedWorkoutReminderPolicy.isStale(
        started, started.add(const Duration(hours: 2))), isFalse);
    expect(UnfinishedWorkoutReminderPolicy.isStale(
        started, started.add(const Duration(hours: 3))), isTrue);
  });
  test('nudge and follow-up are based on last activity', () {
    expect(UnfinishedWorkoutReminderPolicy.upcoming(
      lastActivityAt: started, now: started.add(const Duration(hours: 1)),
    ), [
      started.add(const Duration(hours: 3)),
      started.add(const Duration(hours: 24)),
    ]);
  });
  test('cross-midnight finish review survives recent edits and uses actual finish',(){
    final friday=DateTime(2026,12,11,18);
    final saturday=DateTime(2026,12,12,9);
    expect(UnfinishedWorkoutReminderPolicy.requiresFinishReview(friday,saturday,saturday),isTrue);
    expect(UnfinishedWorkoutReminderPolicy.reviewedFinishAt(friday,saturday,75),DateTime(2026,12,11,19,15));
    expect(UnfinishedWorkoutReminderPolicy.reviewedFinishAt(saturday,saturday,75),isNull);
    expect(UnfinishedWorkoutReminderPolicy.reviewedFinishAt(friday,saturday,0),isNull);
    expect(UnfinishedWorkoutReminderPolicy.reviewedFinishAt(friday,saturday,721),isNull);
    expect(UnfinishedWorkoutReminderPolicy.requiresFinishReview(friday,friday,friday.add(const Duration(hours:1))),isFalse);
  });
  test('past reminders are never fired retroactively', () {
    expect(UnfinishedWorkoutReminderPolicy.upcoming(
      lastActivityAt: started, now: started.add(const Duration(days: 3)),
    ), isEmpty);
  });
}
