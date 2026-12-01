import 'workout_notification_service.dart';

Future<bool> configureWorkoutReminder({
  required bool enabled,
  required int hour,
  required int minute,
  int daysMask = 127,
}) async {
  if (!enabled) {
    await WorkoutNotificationService.cancelDailyWorkoutReminder();
    return false;
  }

  return WorkoutNotificationService.scheduleWeeklyWorkoutReminder(
    hour: hour,
    minute: minute,
    daysMask: daysMask,
  );
}
