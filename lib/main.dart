import 'package:device_preview/device_preview.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'Core/Services/AppEntry.dart';
import 'Core/Widgets/CountryCubit.dart';
import 'Core/utiles/LocaleCubit.dart';
import 'Feature/Auth/presentation/SocialPartnership.dart';
import 'Feature/Buyer/Home/presentation/view_model/views/HomeStructure.dart';
import 'Feature/Buyer/Notification/presentation/view_model/views/Notification.dart';
import 'Feature/Buyer/Notification/presentation/view_model/views/widgets/LocalNotificationService.dart';
import 'Feature/Buyer/Product/presentation/view_model/cart_cubit.dart';
import 'Feature/Buyer/MyPosts/presentation/view_model/MyPosts_Cubit.dart';
import 'Feature/Buyer/Product/presentation/view_model/favorite_cubit.dart';
import 'Feature/Seller/Home/presentation/view_model/views/HomeStructure.dart';
import 'Feature/Seller/Orders/presentation/view_model/views/SellerActiveOrdersPage.dart';
import 'Feature/Seller/Orders/presentation/view_model/views/SellerNewOrdersPage.dart';
import 'generated/l10n.dart';

// ✅ متغير Global للـ NotificationCubit
late NotificationCubit notificationCubit;

// ✅ Global Key للتنقل
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print("📩 BACKGROUND: ${message.notification?.title ?? message.data['title']}");

  await LocalNotificationService.showNotification(message);
  await _saveNotificationForLater(message);
}

Future<void> _saveNotificationForLater(RemoteMessage message) async {
  try {
    const storage = FlutterSecureStorage();
    List<String> savedNotifications = [];

    String? existing = await storage.read(key: 'pending_notifications');
    if (existing != null && existing.isNotEmpty) {
      savedNotifications = existing.split('|||');
    }

    String notificationData = "${message.notification?.title}|${message.notification?.body}|${DateTime.now().millisecondsSinceEpoch}";
    savedNotifications.add(notificationData);

    if (savedNotifications.length > 20) {
      savedNotifications = savedNotifications.sublist(savedNotifications.length - 20);
    }

    await storage.write(key: 'pending_notifications', value: savedNotifications.join('|||'));
    print('✅ Notification saved for later: ${message.notification?.title}');
  } catch (e) {
    print('❌ Error saving notification: $e');
  }
}

Future<void> _processPendingNotifications() async {
  try {
    const storage = FlutterSecureStorage();
    String? pending = await storage.read(key: 'pending_notifications');

    if (pending != null && pending.isNotEmpty) {
      List<String> savedNotifications = pending.split('|||');

      for (String notif in savedNotifications) {
        List<String> parts = notif.split('|');
        if (parts.length >= 2) {
          String title = parts[0];
          String body = parts[1];

          final newNotification = NotificationModel.fromFCM(
            title: title,
            body: body,
            createdAt: DateTime.now(),
          );

          notificationCubit.addExistingNotification(newNotification);
        }
      }

      await storage.delete(key: 'pending_notifications');
      print('✅ Processed ${savedNotifications.length} pending notifications');
    }
  } catch (e) {
    print('❌ Error processing pending notifications: $e');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  await FirebaseMessaging.instance.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );

  await LocalNotificationService.init();

  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  notificationCubit = NotificationCubit(NotificationRepository());

  await notificationCubit.loadNotifications();
  await _processPendingNotifications();

  // ✅ استقبال الإشعارات في المقدمة
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('📱 [FOREGROUND] New notification: ${message.notification?.title}');
    LocalNotificationService.showNotification(message);
    notificationCubit.addNewNotificationFromFCM(message);
  });

  // ✅ الضغط على الإشعار (التطبيق في الخلفية)
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    print('📱 [OPENED] Notification clicked: ${message.notification?.title}');
    notificationCubit.refreshNotifications();
    _navigateToNotificationsPage();
  });

  // ✅ فتح التطبيق من الإشعار (التطبيق مقفول)
  RemoteMessage? initialMessage = await FirebaseMessaging.instance.getInitialMessage();
  if (initialMessage != null) {
    print('📱 [TERMINATED] Started from notification: ${initialMessage.notification?.title}');
    notificationCubit.addNewNotificationFromFCM(initialMessage);
    Future.delayed(const Duration(milliseconds: 500), () {
      _navigateToNotificationsPage();
    });
  }

  // ✅ الحصول على FCM Token
  String? fcmToken = await FirebaseMessaging.instance.getToken();
  if (fcmToken != null) {
    print('╔════════════════════════════════════════════════════════════════╗');
    print('║                    🔥 FCM TOKEN 🔥                             ║');
    print('╠════════════════════════════════════════════════════════════════╣');
    print('║ $fcmToken ║');
    print('╚════════════════════════════════════════════════════════════════╝');
    await notificationCubit.registerDeviceToken(fcmToken);
  }

  FirebaseMessaging.instance.onTokenRefresh.listen((String newToken) {
    print('🔄 FCM Token refreshed: $newToken');
    notificationCubit.registerDeviceToken(newToken);
  });

  runApp(
    DevicePreview(
      enabled: false,
      builder: (context) => ScreenUtilInit(
        designSize: const Size(360, 690),
        minTextAdapt: true,
        builder: (context, child) {
          return MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => BottomNavBCubit()),
              BlocProvider(create: (_) => BottomNavSCubit()),
              BlocProvider(create: (_) => LocaleCubit()),
              BlocProvider(create: (_) => CountryCubit()),
              BlocProvider(create: (_) => MyPostsCubit()),
              BlocProvider(create: (_) => FavoriteCubit()),
              BlocProvider(create: (_) => CartCubit()),
              BlocProvider(create: (context) => NewOrdersCubit(NewOrdersApi())),
              BlocProvider(create: (context) => ActiveOrdersCubit(ActiveOrdersApi())),
              BlocProvider(create: (context) => SocialPartnershipCubit(dio: Dio())),
              BlocProvider<NotificationCubit>.value(value: notificationCubit),
            ],
            child: const MyApp(),
          );
        },
      ),
    ),
  );
}

void _navigateToNotificationsPage() {
  final context = navigatorKey.currentContext;
  if (context != null) {
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => const NotificationsPage()),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      locale: context.watch<LocaleCubit>().state,
      supportedLocales: S.delegate.supportedLocales,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        fontFamily: 'Tajawal',
      ),
      home: const AppEntry(),
    );
  }
}