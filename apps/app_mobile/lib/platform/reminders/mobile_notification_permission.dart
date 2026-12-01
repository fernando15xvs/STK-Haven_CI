import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// OS authorization, never inferred from a stored preference or null response.
class MobileNotificationPermission {
  const MobileNotificationPermission._();

  static Future<bool?> status(FlutterLocalNotificationsPlugin plugin) async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      final options = await ios?.checkPermissions();
      return options == null ? null : options.isEnabled && options.isAlertEnabled;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled();
    }
    return null;
  }

  static Future<bool> isEnabled(FlutterLocalNotificationsPlugin plugin) async =>
      await status(plugin) == true;
}
