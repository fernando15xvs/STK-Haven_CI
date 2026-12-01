import 'package:gym_tracker/platform/reminders/mobile_measurement_reminder_service.dart';
import 'package:gym_tracker/platform/reminders/mobile_local_notification_timezone.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:core/features/progress/services/measurement_reminder_service.dart';
import 'package:core/domain/models/body_measurement.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  const timezone = MethodChannel('stk_haven/timezone');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final pending = <int, Map<String, Object?>>{};
  final scheduled = <Map<dynamic, dynamic>>[];
  var permission = true;
  var failSchedule = false;

  setUp(() {
    MobileLocalNotificationTimezone.resetForTesting();
    IOSFlutterLocalNotificationsPlugin.registerWith();
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    pending.clear();
    scheduled.clear();
    permission = true;
    failSchedule = false;
    messenger.setMockMethodCallHandler(timezone, (_) async => 'America/Lima');
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'requestPermissions':
          return permission;
        case 'checkPermissions':
          return {'isEnabled': permission, 'isAlertEnabled': permission};
        case 'pendingNotificationRequests':
          return pending.values.toList();
        case 'cancel':
          pending.remove(call.arguments as int);
          return null;
        case 'zonedSchedule':
          final args = Map<dynamic, dynamic>.from(call.arguments as Map);
          if (failSchedule) throw PlatformException(code: 'schedule_failed');
          scheduled.add(args);
          pending[args['id'] as int] = {
            'id': args['id'],
            'title': args['title'],
            'body': args['body'],
            'payload': null,
          };
          return null;
      }
      throw StateError('Unexpected native call: ${call.method}');
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(timezone, null);
  });

  // Use an actual past observation and a future reminder date, independently
  // of the year or day when CI runs. Two calendar months from the previous
  // month's end always fall after today.
  final today = DateTime.now();
  final lastMonthEnd = DateTime(today.year,today.month,0);
  final measurements = [
    BodyMeasurement(id:'latest',date:lastMonthEnd,leftArmCm:30),
  ];
  final targetMonthEnd=DateTime(lastMonthEnd.year,lastMonthEnd.month+3,0);
  final dueDay=lastMonthEnd.day>targetMonthEnd.day?targetMonthEnd.day:lastMonthEnd.day;
  final expectedDue=DateTime(lastMonthEnd.year,lastMonthEnd.month+2,dueDay,18,30);
  final newDate=DateTime(today.year,today.month,1).subtract(const Duration(days:1));
  final newMeasurement=DateTime(today.year,today.month,1);
  // At midnight or on the first day, the first of the month is still valid.
  // The prior observation is strictly earlier.
  final expectedShiftMonth=DateTime(newMeasurement.year,newMeasurement.month+3,1,9);
  String localIso(DateTime date)=>date.toIso8601String().split('.').first;
  test('schedules calendar date and only replaces own notification', () async {
    pending[1310] = {'id': 1310};
    await MobileMeasurementReminderService.configure(
      const MeasurementReminderSettings(
        enabled: true,
        months: 2,
        hour: 18,
        minute: 30,
      ),
      measurements,
    );
    expect(pending.keys.toSet(), {1310, 1601});
    expect(
      scheduled.single['scheduledDateTime'],
      contains(localIso(expectedDue)),
    );
    expect(scheduled.single['timeZoneName'], 'America/Lima');
    expect((await MobileMeasurementReminderService.read()).enabled, true);
    await MobileMeasurementReminderService.configure(
      const MeasurementReminderSettings(),
      measurements,
    );
    expect(pending.keys.toSet(), {1310});
    expect((await MobileMeasurementReminderService.read()).enabled, false);
  });
  test('permission denial does not save enabled consent', () async {
    permission = false;
    await expectLater(
      MobileMeasurementReminderService.configure(
        const MeasurementReminderSettings(enabled: true),
        measurements,
      ),
      throwsStateError,
    );
    expect(scheduled, isEmpty);
    expect((await MobileMeasurementReminderService.read()).enabled, false);
  });
  test(
    'full iOS queue preserves other notifications and existing configuration',
    () async {
      for (var i = 0; i < 60; i++) {
        pending[i] = {'id': i};
      }
      await expectLater(
        MobileMeasurementReminderService.configure(
          const MeasurementReminderSettings(enabled: true),
          measurements,
        ),
        throwsStateError,
      );
      expect(pending.length, 60);
      expect((await MobileMeasurementReminderService.read()).enabled, false);
    },
  );
  test(
    'new measurement shifts the reminder; deleting all cancels it',
    () async {
      await MobileMeasurementReminderService.configure(
        const MeasurementReminderSettings(enabled: true, months: 3),
        measurements,
      );
      await MobileMeasurementReminderService.synchronize([
        BodyMeasurement(id:'previous',date:newDate),
        BodyMeasurement(id: 'new', date: newMeasurement),
      ]);
      expect(
        scheduled.last['scheduledDateTime'],
        contains(localIso(expectedShiftMonth)),
      );
      await MobileMeasurementReminderService.synchronize([]);
      expect(pending, isEmpty);
    },
  );
  test('future records cannot create or postpone a reminder', () async {
    final future=BodyMeasurement(id:'future',date:today.add(const Duration(days:365)),leftArmCm:50);
    pending[1310]={'id':1310};
    await MobileMeasurementReminderService.configure(
      const MeasurementReminderSettings(enabled:true,months:2,hour:18,minute:30),
      [future],
    );
    expect(pending.keys.toSet(),{1310});
    expect(scheduled,isEmpty);
    expect((await MobileMeasurementReminderService.read()).enabled,isTrue);
    await MobileMeasurementReminderService.synchronize([...measurements,future]);
    expect(pending.keys.toSet(),{1310,1601});
    expect(scheduled.single['scheduledDateTime'],contains(localIso(expectedDue)));
  });
  test(
    'overdue reminder is scheduled once, not resent on every startup',
    () async {
      final old = [BodyMeasurement(id: 'old', date: DateTime(2020, 1))];
      await MobileMeasurementReminderService.configure(
        const MeasurementReminderSettings(enabled: true),
        old,
      );
      await MobileMeasurementReminderService.synchronize(old);
      expect(scheduled.length, 1);
    },
  );
  test(
    'native scheduling failure is reported without enabling preference',
    () async {
      failSchedule = true;
      await expectLater(
        MobileMeasurementReminderService.configure(
          const MeasurementReminderSettings(enabled: true),
          measurements,
        ),
        throwsA(isA<PlatformException>()),
      );
      expect((await MobileMeasurementReminderService.read()).enabled, false);
    },
  );
}
