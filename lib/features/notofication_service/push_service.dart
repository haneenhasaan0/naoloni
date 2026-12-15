import 'dart:developer';
import 'dart:ui' show Color;

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/home/data/repo/hr_news_service.dart';
import 'package:qr_code/features/vacation/notification_inbox.dart';
import 'package:qr_code/features/vacation/vacation_reminder_service.dart';

import 'notification.dart';

/// شكل كل حالة من حالات الـ RFR التلاتة في الإشعار.
class RfrState {
  const RfrState(this.key, this.label, this.title, this.hint, this.color, this.hex);
  final String key; // opened / active / closed
  final String label; // Opened / Active / Closed
  final String title; // عنوان الإشعار
  final String hint; // جملة توضّح للسواق يعمل إيه
  final Color color;
  final String hex; // نفس اللون للـ HTML في نص الإشعار

  static const opened = RfrState('opened', 'Opened', '🟠 بلاغك اتفتح',
      'البلاغ اتسجّل ومستني المراجعة، ومينفعش تبدأ رحلة لحد ما يتقفل.',
      Color(0xFFF59E0B), '#F59E0B');
  static const active = RfrState('active', 'Active', '🔧 بلاغك دخل الورشة',
      'العربية في الصيانة دلوقتي، ومينفعش تبدأ رحلة لحد ما البلاغ يتقفل.',
      Color(0xFFDC2626), '#DC2626');
  static const closed = RfrState('closed', 'Closed', '✅ بلاغك اتقفل',
      'العربية جاهزة، تقدر تبدأ رحلتك.', Color(0xFF16A34A), '#16A34A');

  static const all = [opened, active, closed];

  /// الحالة من أي نص فيه Opened / Active / Closed.
  static RfrState? find(String text) {
    final s = text.toLowerCase();
    for (final st in all) {
      if (s.contains(st.key)) return st;
    }
    return null;
  }
}

/// إشعارات تغيّر حالة الـ RFR من السيرفر (FCM).
/// السيرفر بيحتاج رقم الموظف + الـ FCM token بتاع الموبايل
/// (PushNotification/SendRFRStatusChangeNotification)، وبعدها لما حالة RFR
/// تتغيّر بيبعت push للموبايل ده. كل إشعار بيتعرض على الموبايل وبيتحفظ كمان
/// في شاشة الإشعارات (الجرس).
class PushService {
  static bool _listening = false;

  /// بتتنده مرة واحدة بعد SharedPref.sharedInit: بتسجّل الموبايل لو السواق
  /// عامل login، وبتعرض الإشعار لو جه والتطبيق مفتوح.
  static Future<void> init() async {
    if (!_listening) {
      _listening = true;
      // والتطبيق مفتوح، الـ FCM مابيعرضش الإشعار لوحده: بنعرضه إحنا
      FirebaseMessaging.onMessage.listen(showFromMessage);
      // دوس على إشعار والتطبيق في الخلفية / مقفول: نتأكد إنه في شاشة الإشعارات
      FirebaseMessaging.onMessageOpenedApp.listen(saveToInbox);
      FirebaseMessaging.instance.getInitialMessage().then((m) {
        if (m != null) saveToInbox(m);
      });
      // لو الـ token اتغيّر، نبلّغ السيرفر بالجديد
      FirebaseMessaging.instance.onTokenRefresh.listen((t) => register(token: t));
      // كل السواقين مشتركين في topic واحد: شؤون العاملين يبعت لهم كلهم مرة واحدة
      FirebaseMessaging.instance
          .subscribeToTopic(hrTopic)
          .catchError((e) => log('HR TOPIC SUBSCRIBE ERROR: $e'));
    }
    await register();
  }

  /// بيبعت رقم الموظف والـ FCM token للسيرفر. مابيعملش حاجة لو مفيش login.
  static Future<void> register({String? token}) async {
    final employeeNo = SharedPref.getUser()?.userName.trim() ?? '';
    if (employeeNo.isEmpty || !SharedPref.getLoggedIn()) return;
    try {
      final fcmToken = token ?? await FirebaseMessaging.instance.getToken();
      if (fcmToken == null || fcmToken.isEmpty) return;
      final res = await ApiProvider.post(
        endPoint: ApiConstants.registerRfrPush,
        data: {'employeeNo': employeeNo, 'fcmToken': fcmToken},
        header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
      );
      log('RFR PUSH REGISTER employee=$employeeNo STATUS=${res.statusCode} RESPONSE=${res.data}');
    } on DioException catch (e) {
      log('RFR PUSH REGISTER ERROR ${e.response?.statusCode}: ${e.response?.data}');
    } catch (e) {
      log('RFR PUSH REGISTER ERROR: $e');
    }
  }

  // ---------- قراءة الرسالة ----------

  static String _field(RemoteMessage m, List<String> keys) {
    for (final k in keys) {
      final v = '${m.data[k] ?? ''}'.trim();
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static RfrState? _stateOf(RemoteMessage m) {
    final direct = _field(m, ['status', 'Status', 'rfrStatus', 'newStatus', 'phase']);
    return RfrState.find(direct) ??
        RfrState.find([
          m.notification?.title, m.notification?.body,
          m.data['title'], m.data['body'], m.data['message'],
        ].whereType<Object>().join(' '));
  }

  static String _serial(RemoteMessage m) =>
      _field(m, ['rfrSerial', 'serialNo', 'serial', 'rfrNo', 'rfrId']);

  static String _plate(RemoteMessage m) =>
      _field(m, ['plate', 'licensePlate', 'plateNumber', 'vehiclePlate']);

  static String? _serverText(RemoteMessage m) =>
      m.notification?.body ?? m.data['body']?.toString() ?? m.data['message']?.toString();

  /// العنوان والنص القصير (اللي بيظهر في الجرس وفي سطر الإشعار).
  static (String, String) _texts(RemoteMessage m) {
    final state = _stateOf(m);
    final serial = _serial(m);
    final plate = _plate(m);
    if (state == null) {
      return (
        m.notification?.title ?? m.data['title']?.toString() ?? '🔔 تحديث حالة البلاغ',
        _serverText(m) ?? 'حالة البلاغ اتغيّرت',
      );
    }
    final parts = [
      if (serial.isNotEmpty) 'البلاغ $serial',
      if (plate.isNotEmpty) 'العربية $plate',
    ];
    final who = parts.isEmpty ? 'البلاغ' : parts.join(' - ');
    return (state.title, '$who: الحالة بقت ${state.label}');
  }

  // ---------- الإجازة ----------

  static String _allText(RemoteMessage m) => [
        m.notification?.title, m.notification?.body,
        m.data['title'], m.data['body'], m.data['message'],
      ].whereType<Object>().join(' ');

  /// رسالة إجازة؟ (نوعها vacation/leave، أو النص فيه "إجازة").
  static bool _isVacation(RemoteMessage m) {
    final type = _field(m, ['type', 'Type', 'kind', 'category', 'notificationType']).toLowerCase();
    if (type.contains('vacation') || type.contains('leave') || type.contains('إجاز') || type.contains('اجاز')) {
      return true;
    }
    if (type.contains('rfr')) return false;
    final t = _allText(m).toLowerCase();
    return t.contains('إجاز') || t.contains('اجاز') || t.contains('vacation');
  }

  /// رقم اليوم في الإجازة (8 / 9 / 10) من الـ data أو من النص.
  static int? _vacationDay(RemoteMessage m) {
    final day = int.tryParse(_field(m, ['day', 'Day', 'vacationDay', 'dayNumber', 'currentDay']));
    if (day != null) return day;
    final left = int.tryParse(_field(m, ['remainingDays', 'daysLeft', 'remaining']));
    if (left != null) return VacationReminderService.vacationDays - left;
    // من النص: "خلصت" = 10، "يوم واحد"/"1" = 9، "يومين"/"2" = 8
    final t = _toWestern(_allText(m));
    if (t.contains('خلصت') || t.contains('انتهت') || t.contains('ended')) return 10;
    if (t.contains('يومين') || RegExp(r'\b2\b').hasMatch(t)) return 8;
    if (t.contains('يوم واحد') || t.contains('فاضلك يوم') || RegExp(r'\b1\b').hasMatch(t)) return 9;
    return null;
  }

  static String _toWestern(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    return s.split('').map((c) {
      final i = ar.indexOf(c);
      return i < 0 ? c : '$i';
    }).join();
  }

  /// رسالة إجازة: بنعرضها بشكل تذكير الإجازة ونحفظها في الجرس.
  /// لو ماعرفناش اليوم، بنعرض نص السيرفر زي ما هو.
  static Future<bool> _handleVacation(RemoteMessage m, {required bool show}) async {
    if (!_isVacation(m)) return false;
    final employeeNo = SharedPref.getUser()?.userName.trim() ?? '';
    final day = _vacationDay(m);
    log('VACATION PUSH RECEIVED day=$day data=${m.data}');
    if (day != null && employeeNo.isNotEmpty) {
      await VacationReminderService.fromPush(employeeNo, day, show: show);
      return true;
    }
    final title = m.notification?.title ?? m.data['title']?.toString() ?? '🏖️ إجازتك';
    final body = _serverText(m) ?? '';
    if (show && body.isNotEmpty) {
      await NotificationService().showRfrStatus(
          title: title, body: body, htmlBody: _escape(body), summary: 'الإجازة');
    }
    if (employeeNo.isNotEmpty && body.isNotEmpty) {
      final at = m.sentTime ?? DateTime.now();
      await NotificationInbox.addIfAbsent(
        employeeNo,
        InboxItem(
          id: 'push-${m.messageId ?? at.millisecondsSinceEpoch}',
          day: 0,
          vacationStart: at,
          title: title,
          body: body,
          createdAt: at,
        ),
      );
      NotificationInbox.refresh(employeeNo);
    }
    return true;
  }

  // ---------- العرض والحفظ ----------

  /// اسم الـ topic اللي شؤون العاملين بيبعت عليه لكل السواقين.
  static const hrTopic = 'hr_news';

  /// رسالة من شؤون العاملين؟ (جاية على الـ topic، أو نوعها hr/news).
  static bool _isHr(RemoteMessage m) {
    if (m.from == '/topics/$hrTopic') return true;
    final type = _field(m, ['type', 'Type', 'kind', 'category', 'notificationType']).toLowerCase();
    return type.contains('hr') || type.contains('news') || type.contains('شؤون');
  }

  static Future<bool> _handleHr(RemoteMessage m, {required bool show}) async {
    if (!_isHr(m)) return false;
    final title = m.notification?.title ?? m.data['title']?.toString() ?? HrNewsService.title;
    final body = m.notification?.body ?? m.data['body']?.toString() ?? '';
    if (show) await NotificationService().showHrNews(title: title, body: body);
    final employeeNo = SharedPref.getUser()?.userName.trim() ?? '';
    if (employeeNo.isNotEmpty) {
      final at = m.sentTime ?? DateTime.now();
      await NotificationInbox.addIfAbsent(
        employeeNo,
        InboxItem(
          id: 'push-${m.messageId ?? at.millisecondsSinceEpoch}',
          kind: InboxItem.kindHr,
          day: 0,
          vacationStart: at,
          title: title,
          body: body,
          createdAt: at,
        ),
      );
      NotificationInbox.refresh(employeeNo);
    }
    return true;
  }

  /// بيعرض الإشعار على الموبايل وبيحفظه في شاشة الإشعارات.
  static Future<void> showFromMessage(RemoteMessage message) async {
    if (await _handleHr(message, show: true)) return;
    if (await _handleVacation(message, show: true)) return;
    final state = _stateOf(message);
    final (title, body) = _texts(message);
    log('RFR PUSH RECEIVED state=${state?.key} title=$title body=$body data=${message.data}');
    await NotificationService().showRfrStatus(
      title: title,
      body: body,
      htmlBody: _html(message, state, body),
      summary: state == null ? 'البلاغات' : 'الحالة: ${state.label}',
      color: state?.color,
    );
    await saveToInbox(message);
  }

  /// النص الكبير المنسّق (بيظهر لما السواق يسحب الإشعار لتحت).
  static String _html(RemoteMessage m, RfrState? state, String body) {
    if (state == null) return _escape(body);
    final serial = _serial(m);
    final plate = _plate(m);
    return [
      '<b>الحالة:</b> <font color="${state.hex}"><b>${state.label}</b></font>',
      if (serial.isNotEmpty) '<b>رقم البلاغ:</b> ${_escape(serial)}',
      if (plate.isNotEmpty) '<b>العربية:</b> ${_escape(plate)}',
      '<i>${state.hint}</i>',
    ].join('<br>');
  }

  static String _escape(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

  /// بيحفظ الإشعار في شاشة الإشعارات (مرة واحدة لكل رسالة).
  static Future<void> saveToInbox(RemoteMessage message) async {
    try {
      if (await _handleHr(message, show: false)) return;
      if (await _handleVacation(message, show: false)) return;
      final employeeNo = SharedPref.getUser()?.userName.trim() ?? '';
      if (employeeNo.isEmpty) return;
      final state = _stateOf(message);
      final (title, body) = _texts(message);
      final at = message.sentTime ?? DateTime.now();
      final id = 'push-${message.messageId ?? '${_serial(message)}-${state?.key}-${at.millisecondsSinceEpoch}'}';
      final hint = state == null ? '' : '\n${state.hint}';
      await NotificationInbox.addIfAbsent(
        employeeNo,
        InboxItem(
          id: id,
          kind: InboxItem.kindRfr,
          day: 0,
          vacationStart: at,
          title: title,
          body: '$body$hint',
          createdAt: at,
        ),
      );
      NotificationInbox.refresh(employeeNo); // البادچ على الجرس
    } catch (e) {
      log('RFR PUSH INBOX ERROR: $e');
    }
  }
}
