import 'package:core/features/progress/services/measurement_reminder_service.dart';
import 'package:core/features/progress/data/body_measurement_repository.dart';
import 'package:core/database/hive/models/hive_body_measurement.dart';
import 'package:gym_tracker/platform/workout/mobile_workout_notification_service.dart';
import 'package:core/core/services/personal_motivational_reminder_service.dart';
import 'package:core/features/profile/data/personal_reminder_repository.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/faith/services/verse_background_service.dart';
import 'package:core/core/services/daily_verse_settings_service.dart';
import 'package:core/features/profile/data/settings_repository.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';

/// Android-only startup services.
///
/// Keep Android plugin registration/scheduling here so the iOS entrypoint never
/// imports this layer.
Future<void> initializeAndroidPlatformServices() async {
  try {
    await VerseBackgroundService.initialize();
  } catch (_) {
    // Background fetch is optional; local notification still runs.
  }

  final settings = SettingsRepository(
    Hive.box(HiveBoxes.metadata),
  ).getSettings();
  try {
    await DailyVerseSettingsService.reconcileStored();
  } catch (error) {
    debugPrint('Daily verse reminder restoration failed: $error');
  }

  // Personal messages are private Hive data and must be re-registered after
  // app updates or a device restart. One failing service must not block others.
  try {
    final personal = PersonalReminderRepository(
      Hive.box(HiveBoxes.personalReminders),
    ).read();
    if (personal.enabled) {
      await PersonalMotivationalReminderService.synchronize(personal);
    } else {
      await PersonalMotivationalReminderService.cancel();
    }
  } catch (error) {
    // Reportable in settings; never erase the user's private messages.
  }

  try {
    await MeasurementReminderService.synchronize(
      BodyMeasurementRepository(
        Hive.box<HiveBodyMeasurement>(HiveBoxes.bodyMeasurements),
      ).getAllMeasurements(),
    );
  } catch (error) {
    debugPrint('Measurement reminder restoration failed: $error');
  }

  if (settings.workoutRemindersEnabled) {
    await MobileWorkoutNotificationService.scheduleDailyWorkoutReminder(
      hour: settings.workoutReminderHour,
      minute: settings.workoutReminderMinute,
      daysMask: settings.workoutReminderDaysMask,
      requestPermission: false,
    );
  } else {
    await MobileWorkoutNotificationService.cancelDailyWorkoutReminder();
  }
}
