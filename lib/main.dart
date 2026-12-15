import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:screen_protector/screen_protector.dart';
import 'package:qr_code/core/app_theme/app_theme.dart';
import 'package:qr_code/core/provider/app_theme_provider.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/licence/presentation/widget/license_provider.dart';
import 'core/app_routes/app_routes.dart';
import 'features/notofication_service/notification.dart';
import 'features/notofication_service/push_service.dart';
import 'firebase_options.dart';
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await SharedPref.sharedInit();
  // لو الرسالة فيها notification، الموبايل بيعرضها لوحده وإحنا في الخلفية،
  // فبنحفظها في شاشة الإشعارات بس. لو data بس، بنعرضها ونحفظها.
  if (message.notification == null) {
    await NotificationService().init();
    await PushService.showFromMessage(message);
  } else {
    await PushService.saveToInbox(message);
  }
}
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
  await NotificationService().init();
  final messaging = FirebaseMessaging.instance;
  await messaging.requestPermission();
  final token = await messaging.getToken();
  debugPrint('FCM TOKEN: $token');
  // مؤقت للتجربة: نسخ الـ Token في الكليب بورد (يتشال بعد الاختبار)
  await Clipboard.setData(ClipboardData(text: token ?? ''));
  ApiProvider.init();
  await SharedPref.sharedInit();
  PushService.init(); // من غير await: مانأخرش فتح التطبيق على السيرفر
  // منع السكرين شوت على الآيفون (الصورة بتطلع سودا) + إخفاء محتوى الأبلكيشن
  // في قايمة الأبلكيشنات المفتوحة. أندرويد متقفل من MainActivity (FLAG_SECURE).
  if (Platform.isIOS) {
    try {
      await ScreenProtector.preventScreenshotOn();
      await ScreenProtector.protectDataLeakageWithBlur();
    } catch (e) {
      debugPrint('SCREEN PROTECTOR ERROR: $e');
    }
  }
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (BuildContext context) => LicenseProvider(),
        ),
        ChangeNotifierProvider(create: (context) => AppThemeProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    var themeProvider = Provider.of<AppThemeProvider>(context);
    return MaterialApp.router(
      locale: Locale('ar'),
      supportedLocales: [Locale('ar')],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightMode,
      darkTheme: AppTheme.darkMode,
      themeMode: themeProvider.themeMode,
      routerConfig: AppRoutes.routes,
    );
  }
}