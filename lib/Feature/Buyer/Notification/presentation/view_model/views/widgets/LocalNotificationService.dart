import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
  FlutterLocalNotificationsPlugin();

  /// ✅ init
  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');

    const ios = DarwinInitializationSettings();

    const settings = InitializationSettings(
      android: android,
      iOS: ios,
    );

    await _plugin.initialize(settings);

    // ✅ إنشاء القناة مرة واحدة فقط
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'high_importance_channel',
      'الإشعارات العامة',
      description: 'قناة استقبال الإشعارات',
      importance: Importance.high,
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(channel);

    print('✅ LocalNotificationService initialized');
  }

  /// ✅ Firebase notification
  static Future<void> showNotification(RemoteMessage message) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'high_importance_channel',
        'الإشعارات العامة',
        channelDescription: 'قناة استقبال الإشعارات',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
      );

      const details = NotificationDetails(android: androidDetails);

      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        message.notification?.title ?? 'إشعار جديد',
        message.notification?.body ?? '',
        details,
      );

      print('✅ Notification shown');
    } catch (e) {
      print('❌ Error: $e');
    }
  }

  /// ✅ Local notification
  static Future<void> showLocalNotification({
    required String title,
    required String body,
    int? id,
  }) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'high_importance_channel',
        'الإشعارات العامة',
        channelDescription: 'قناة استقبال الإشعارات',
        importance: Importance.high,
        priority: Priority.high,
        enableVibration: true,
        playSound: true,
      );

      const details = NotificationDetails(android: androidDetails);

      await _plugin.show(
        id ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title,
        body,
        details,
      );

      print('✅ Local notification shown');
    } catch (e) {
      print('❌ Error: $e');
    }
  }
}