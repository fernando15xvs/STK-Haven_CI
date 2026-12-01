import 'mobile_notification_permission.dart';
import 'package:core/core/services/personal_motivational_reminder_service.dart';
import 'package:gym_tracker/platform/reminders/mobile_local_notification_timezone.dart';
import 'package:core/features/profile/domain/personal_reminder_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Native local scheduling: up to 48 distinct daily time slots, one per
/// interval. Each slot repeats daily and displays only ONE message.
class MobilePersonalMotivationalReminderService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  // The previous single-message implementation used ID 42901.
  static const int legacyNotificationId = 42901;
  static const int testNotificationId = 42902;
  static const int firstDailySlotId = 42910;
  static const int maxDailySlots = 48;
  static Future<void>? _initialization;

  static Future<void> initialize() {
    if (kIsWeb) return Future<void>.value();
    return _initialization ??= _initialize();
  }

  static Future<void> _initialize() async {
    await MobileLocalNotificationTimezone.ensureInitialized();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  static Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final a = await android?.requestNotificationsPermission();
    final i = await ios?.requestPermissions(
      alert: true,
      badge: false,
      sound: true,
    );
    return a != false && i != false && await MobileNotificationPermission.isEnabled(_plugin);
  }

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'personal_motivational_reminders',
      'Mensajes personales',
      channelDescription: 'Avisos personales opcionales y privados',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      playSound: false,
      enableVibration: false,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentSound: false,
      presentBadge: false,
    ),
  );

  /// Report how many native notifications are actually registered.
  /// Useful after Sideloadly reinstalls or when iOS has exhausted pending slots.
  static Future<int> pendingSlots() async {
    if (kIsWeb) return 0;
    await initialize();
    final pending = await _plugin.pendingNotificationRequests();
    return pending
        .where(
          (item) =>
              item.id >= firstDailySlotId &&
              item.id < firstDailySlotId + maxDailySlots,
        )
        .length;
  }

  static int expectedSlots(PersonalReminderSettings settings) =>
      settings.dailySlots.length;

  static Future<void> cancel() async {
    if (kIsWeb) return;
    await initialize();
    await _plugin.cancel(id: legacyNotificationId);
    await _plugin.cancel(id: testNotificationId);
    for (var i = 0; i < maxDailySlots; i++) {
      await _plugin.cancel(id: firstDailySlotId + i);
    }
  }

  /// Daily time slots repeat when app is closed (subject to OS permissions and
  /// battery restrictions). Sequence begins with message 1 at the next slot.
  /// The ordered daily round-robin starts again at the day boundary for
  /// message counts that do not divide 24 or 48.
  static Future<void> synchronize(PersonalReminderSettings settings) async {
    if (kIsWeb) return;
    if (!settings.enabled) {
      await cancel();
      return;
    }
    if (!settings.isValid) throw ArgumentError('Invalid reminder');
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final pending = await _plugin.pendingNotificationRequests();
      final otherCount = pending
          .where(
            (p) =>
                p.id != legacyNotificationId &&
                p.id != testNotificationId &&
                !(p.id >= firstDailySlotId &&
                    p.id < firstDailySlotId + maxDailySlots),
          )
          .length;
      if (otherCount + expectedSlots(settings) > 60) {
        throw StateError(
          'No hay espacio para tantos avisos. Reduce la frecuencia de los mensajes o de los versículos.',
        );
      }
    }
    await cancel();
    final now = tz.TZDateTime.now(tz.local);
    final slots=settings.dailySlots;
    final slotCount=slots.length;
    final currentMinutes=now.hour*60+now.minute;
    final nextIndex=slots.indexWhere((minute)=>minute>currentMinutes);
    final firstNextSlot=nextIndex<0?0:nextIndex;
    for(var slot=0;slot<slotCount;slot++){
      final atMinutes=slots[slot];
      var next = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        atMinutes ~/ 60,
        atMinutes % 60,
      );
      if (!next.isAfter(now)) {
        next = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + 1,
          atMinutes ~/ 60,
          atMinutes % 60,
        );
      }
      final sequence = (slot - firstNextSlot + slotCount) % slotCount;
      final item = settings.messageAt(sequence);
      await _plugin.zonedSchedule(
        id: firstDailySlotId + slot,
        title: settings.notificationTitleFor(item),
        body: settings.notificationBodyFor(item),
        scheduledDate: next,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
  }

  static Future<void> showPreview(
    PersonalReminderSettings settings,
    PersonalReminderMessage item,
  ) async {
    if (kIsWeb) return;
    if (!item.isValid) throw ArgumentError('Invalid message');
    await initialize();
    await _plugin.show(
      id: testNotificationId,
      title: settings.notificationTitleFor(item),
      body: settings.notificationBodyFor(item),
      notificationDetails: _details,
    );
  }
}

class MobilePersonalMotivationalReminderBackend
    implements PersonalMotivationalReminderBackend {
  const MobilePersonalMotivationalReminderBackend();
  @override
  Future<void> initialize() => MobilePersonalMotivationalReminderService.initialize();
  @override
  Future<bool> requestPermission() => MobilePersonalMotivationalReminderService.requestPermission();
  @override
  Future<int> pendingSlots() => MobilePersonalMotivationalReminderService.pendingSlots();
  @override
  Future<void> cancel() => MobilePersonalMotivationalReminderService.cancel();
  @override
  Future<void> synchronize(PersonalReminderSettings settings) =>
      MobilePersonalMotivationalReminderService.synchronize(settings);
  @override
  Future<void> showPreview(PersonalReminderSettings settings, PersonalReminderMessage item) =>
      MobilePersonalMotivationalReminderService.showPreview(settings, item);
}
