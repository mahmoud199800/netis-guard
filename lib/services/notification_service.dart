import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> init() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(settings);

    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
  }

  static Future<void> showNewDeviceNotification({
    required String name,
    required String mac,
    required String ip,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'netis_devices_channel',
      'أجهزة الشبكة',
      channelDescription: 'تنبيهات عند اتصال جهاز جديد بالراوتر',
      importance: Importance.high,
      priority: Priority.high,
    );

    const details = NotificationDetails(android: androidDetails);
    await _plugin.show(
      mac.hashCode & 0x7fffffff,
      'هاتف/جهاز جديد متصل بالشبكة',
      '$name — IP: $ip — MAC: $mac',
      details,
    );
  }
}
