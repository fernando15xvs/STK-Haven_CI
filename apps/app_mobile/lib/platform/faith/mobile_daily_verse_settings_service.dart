import 'package:core/core/services/daily_verse_settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:gym_tracker/platform/reminders/mobile_verse_notification_service.dart';

import 'package:core/features/faith/services/verse_background_service.dart';
import 'package:core/features/faith/data/verse_schedule_repository.dart';
import 'package:core/features/faith/services/verse_notification_service.dart';

Future<bool> configureMobileDailyVerseNotifications(bool enable) =>
    _applyDailyVerseNotifications(enable, requestPermission: true);

Future<bool> _applyDailyVerseNotifications(bool enable, {
  required bool requestPermission,
}) async {
  final effectiveValue = enable && (requestPermission
      ? await VerseNotificationService.requestPermissions()
      : await VerseNotificationService.permissionEnabled());

  final hasBackground = defaultTargetPlatform != TargetPlatform.iOS && !kIsWeb;
  if (effectiveValue) {
    final prefs = await SharedPreferences.getInstance();
    await VerseNotificationService.schedule(
      await VerseScheduleRepository.read(),
    );
    try {
      if (!await prefs.setBool('verse_notifications_enabled', true)) {
        throw StateError('No se pudo guardar el consentimiento de avisos.');
      }
    } catch (_) {
      // Do not leave newly scheduled OS requests without a durable choice.
      try { await MobileVerseNotificationService.cancelRecurring(); } catch (_) {}
      rethrow;
    }
    if (hasBackground) {
      try {
        await VerseBackgroundService.scheduleDailyVerse(8, 0);
      } catch (_) {
        // Native local reminder was already scheduled successfully.
      }
    }
  } else {
    // Close the background consent before touching scheduled OS requests.
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool('verse_notifications_enabled', false)) {
        throw StateError('No se pudo guardar el consentimiento de avisos.');
      }
    } finally {
      try {
        if (requestPermission) {
          await VerseNotificationService.cancelDailyReminder();
        } else {
          await MobileVerseNotificationService.cancelRecurring();
        }
      } finally {
        if (hasBackground) {
          try {
            await VerseBackgroundService.cancelDailyVerse();
          } catch (_) {
            // Native cancellation and background cleanup are independent.
          }
        }
      }
    }
  }
  return effectiveValue;
}

class MobileDailyVerseSettingsBackend
    implements DailyVerseSettingsBackend, DailyVerseReconciliationBackend {
  const MobileDailyVerseSettingsBackend();

  @override
  Future<bool> configure(bool enable) =>
      configureMobileDailyVerseNotifications(enable);

  @override
  Future<void> reconcile(bool enabled) async {
    await _applyDailyVerseNotifications(enabled, requestPermission: false);
  }
}
