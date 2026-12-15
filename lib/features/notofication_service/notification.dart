import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  // نسخة واحدة بس من الكلاس في كل التطبيق
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const int vacationReminderId = 1001;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  Future<void> init() async {
    // أيقونة الإشعار (الافتراضية بتاعة التطبيق)
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const settings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(settings);

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    // قناة البلاغات بأهمية عالية من أول ما التطبيق يفتح: الـ FCM بيستخدمها
    // (AndroidManifest) والتطبيق في الخلفية، فالإشعار ينزل من فوق.
    await android?.createNotificationChannel(AndroidNotificationChannel(
      rfrChannelId,
      'حالة البلاغات',
      description: 'إشعار لما حالة البلاغ تتغيّر',
      importance: Importance.max,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 200, 100, 200]),
      enableLights: true,
      ledColor: const Color(0xFF2563EB),
    ));

    // طلب إذن الإشعارات (Android 13+)
    await android?.requestNotificationsPermission();
  }

  static const rfrChannelId = 'rfr_status_channel_v2';

  Future<void> showNotification({
    required String title,
    required String body,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'qr_scan_channel', // معرّف القناة
      'مسح الكود', // اسم القناة (بيظهر في إعدادات الموبايل)
      channelDescription: 'إشعارات بعد مسح الكود',
      importance: Importance.max,
      priority: Priority.high,
    );

    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000, // رقم فريد لكل إشعار
      title,
      body,
      details,
    );
  }

  /// إشعار تغيّر حالة الـ RFR (جاي من السيرفر عن طريق FCM).
  /// شكل غني: لون الحالة، أيقونة كبيرة، نص كبير منسّق بيتفتح لما السواق يسحب
  /// الإشعار، واهتزاز وضوء بلون الحالة. كل الإشعارات دي متجمّعة تحت "البلاغات".
  Future<void> showRfrStatus({
    required String title,
    required String body,
    required String htmlBody,
    required String summary,
    Color? color,
  }) =>
      _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            // قناة v2: إعدادات القناة بتتثبّت أول مرة وما بتتغيّرش بعدها
            rfrChannelId,
            'حالة البلاغات',
            channelDescription: 'إشعار لما حالة البلاغ تتغيّر',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.status,
            visibility: NotificationVisibility.public,
            groupKey: 'rfr_status',
            largeIcon: const DrawableResourceAndroidBitmap('ic_notif_large'),
            color: color,
            ticker: title,
            subText: 'البلاغات',
            showWhen: true,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 200, 100, 200]),
            enableLights: color != null,
            ledColor: color,
            ledOnMs: color == null ? null : 1000,
            ledOffMs: color == null ? null : 500,
            styleInformation: BigTextStyleInformation(
              htmlBody,
              htmlFormatBigText: true,
              contentTitle: '<b>$title</b>',
              htmlFormatContentTitle: true,
              summaryText: summary,
            ),
          ),
        ),
      );

  /// إشعار إعلان من شؤون العاملين (برتقالي، والنص كامل بيتفتح لما يتسحب).
  Future<void> showHrNews({required String title, required String body}) =>
      _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'hr_news_channel',
            'إعلانات شؤون العاملين',
            channelDescription: 'إعلانات وأخبار من شؤون العاملين للسواقين',
            importance: Importance.max,
            priority: Priority.high,
            color: const Color(0xFFF97316),
            subText: 'شؤون العاملين',
            styleInformation: BigTextStyleInformation(body, contentTitle: title),
          ),
        ),
      );

  /// بتعرض تذكير الإجازة بشكل غني: أيقونة وألوان حسب اليوم، نص كبير منسّق
  /// (بيتفتح لما السواق يسحب الإشعار)، وشريط تقدّم [day] من [totalDays].
  /// بنفس الـ id كل مرة، فلو اتعرض قبل كده بيتحدّث مكانه بدل ما الإشعارات تتراكم.
  Future<void> showVacationReminder({
    required String title,
    required String body,
    required String htmlBody,
    required String summary,
    required int day,
    required int totalDays,
    required Color color,
  }) =>
      _plugin.show(
        vacationReminderId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            // قناة جديدة (v2): إعدادات القناة بتتثبّت أول مرة وما بتتغيّرش بعدها
            'vacation_channel_v2',
            'تذكير الإجازة',
            channelDescription: 'تذكير بقرب نهاية الإجازة',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            visibility: NotificationVisibility.public,
            icon: 'ic_stat_vacation',
            largeIcon: const DrawableResourceAndroidBitmap('ic_notif_large'),
            color: color,
            ticker: title,
            subText: 'الإجازة',
            showProgress: true,
            maxProgress: totalDays,
            progress: day,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 250, 150, 250]),
            enableLights: true,
            ledColor: color,
            ledOnMs: 1000,
            ledOffMs: 500,
            styleInformation: BigTextStyleInformation(
              htmlBody,
              htmlFormatBigText: true,
              contentTitle: title,
              htmlFormatContentTitle: true,
              summaryText: summary,
            ),
          ),
        ),
      );
}
