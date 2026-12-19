import 'dart:convert';
import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:core/core/services/core_preferences.dart';
import '../domain/verse_notification_schedule.dart';

class VerseScheduleRepository {
  static const key = 'verse_notification_schedule_v1';

  static Future<VerseNotificationSchedule> read() async {
    final raw = (await CorePreferences.getInstance()).getString(key);
    if (raw == null) return const VerseNotificationSchedule();
    return VerseNotificationSchedule.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  }

  static Future<void> save(VerseNotificationSchedule schedule) async {
    schedule.minutes;
    final encoded = jsonEncode(schedule.toJson());
    await LocalRestoreWriteGate.run(() async {
      final saved = await (await CorePreferences.getInstance()).setString(key, encoded);
      if (!saved) throw StateError('No se pudieron guardar los horarios.');
    });
  }
}
