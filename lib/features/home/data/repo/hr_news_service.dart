import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/home/data/repo/news_repo.dart';
import 'package:qr_code/features/notofication_service/notification.dart';
import 'package:qr_code/features/vacation/notification_inbox.dart';

/// إشعار للسواق لما شؤون العاملين ينزّل إعلان جديد (من Trip/GetNews).
/// بنسأل أول ما التطبيق يفتح وبعدين كل [pollInterval] طول ما هو مفتوح،
/// وبنقارن بالإعلانات اللي السواق شافها قبل كده (محفوظة على الموبايل).
class HrNewsService {
  static const pollInterval = Duration(minutes: 2);
  static const title = '📢 إعلان من شؤون العاملين';

  static Timer? _timer;
  static bool _busy = false;

  static String _key(String employeeNo) => 'kHrSeen_${employeeNo.trim()}';

  /// بصمة الإعلان: نصه + صورته (السيرفر مابيرجّعش id).
  static String _id(NewsItem n) => 'hr-${'${n.text}|${n.imageUrl ?? ''}'.hashCode}';

  static void start(String employeeNo) {
    stop();
    check(employeeNo);
    _timer = Timer.periodic(pollInterval, (_) => check(employeeNo));
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> check(String employeeNo) async {
    if (_busy || employeeNo.trim().isEmpty) return;
    _busy = true;
    try {
      final news = await NewsRepo.getNews();
      if (news == null) return; // الطلب فشل: مانعتبرش حاجة اتشالت
      final raw = SharedPref.getString(_key(employeeNo));
      final firstTime = raw == null;
      final seen = firstTime
          ? <String>{}
          : (jsonDecode(raw) as List).map((e) => '$e').toSet();

      for (final n in news) {
        final id = _id(n);
        if (seen.contains(id)) continue;
        // أول مرة خالص: الإعلانات القديمة بتتحط في الإشعارات من غير ما نرن
        if (!firstTime) {
          await NotificationService().showHrNews(title: title, body: n.text);
        }
        await NotificationInbox.addIfAbsent(
          employeeNo,
          InboxItem(
            id: id,
            kind: InboxItem.kindHr,
            day: 0,
            vacationStart: DateTime.now(),
            title: title,
            body: n.text,
            createdAt: DateTime.now(),
            read: firstTime,
          ),
        );
        seen.add(id);
      }
      await SharedPref.setString(_key(employeeNo), jsonEncode(seen.toList()));
      NotificationInbox.refresh(employeeNo);
    } catch (e) {
      debugPrint('HR NEWS ERROR: $e');
    } finally {
      _busy = false;
    }
  }
}
