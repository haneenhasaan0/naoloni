import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:qr_code/features/casual_mission/data/model/vehicle_list_reponse.dart';
import 'package:qr_code/features/casual_mission/data/repo/get_vehicle_list_repo.dart';
import 'package:qr_code/features/notofication_service/notification.dart';
import 'package:qr_code/features/vacation/data/repo/attendance_repo.dart';
import 'package:qr_code/features/vacation/notification_inbox.dart';

/// تذكير نهاية الإجازة. الإجازة 10 أيام (حالة D)، والتذكير بيظهر من اليوم
/// التاسع والعاشر بس (آخر يومين)، وكل ما السواق يفتح التطبيق.
class VacationReminderService {
  static const vacationDays = 10;
  /// التذكير من اليوم 8: (8) قدامك يومين، (9) فاضلك يوم، (10) إجازتك خلصت.
  static const firstReminderDay = 8;

  /// حالة "راحة" = الحالة اللي اسمها D. أكواد الحالات في السيستم ATS-00xx
  /// والحرف (D) هو اسم الحالة نفسها، فبنطابق على الاسم.
  @visibleForTesting
  static bool isVacationStatus(AttendanceStatus s) =>
      s.attendanceStatusNameEn.trim().toUpperCase() == 'D' ||
      s.attendanceStatusNameAr.trim().toUpperCase() == 'D';

  /// يومين ورا بعض في التقويم (من غير يوم ناقص بينهم).
  static bool _nextDay(DateTime prev, DateTime cur) => dayNumber(prev, cur) == 2;

  /// بداية الإجازة الحالية: أول يوم في آخر سلسلة أيام D ورا بعض لسه شغالة.
  /// لو آخر يوم مسجّل مش D (أو مفيش D) بترجّع null.
  /// أي حالة غير D، أو يوم ناقص في النص (مالوش تسجيل)، بيقطع السلسلة،
  /// عشان D قديمة ماتتلزقش في إجازة جديدة.
  @visibleForTesting
  static DateTime? currentVacationStart(
    List<AttendanceRecord> records,
    Set<int> vacationStatusIds,
  ) {
    final starts = vacationStarts(records, vacationStatusIds);
    if (starts.isEmpty) return null;
    final sorted = [...records]..sort((a, b) => a.date.compareTo(b.date));
    // آخر يوم مسجّل لازم يكون D، وإلا مفيش إجازة شغالة
    if (!vacationStatusIds.contains(sorted.last.status)) return null;
    return starts.last;
  }

  /// بدايات كل الإجازات (سلاسل أيام D) في السجلات.
  @visibleForTesting
  static List<DateTime> vacationStarts(
    List<AttendanceRecord> records,
    Set<int> vacationStatusIds,
  ) {
    final sorted = [...records]..sort((a, b) => a.date.compareTo(b.date));
    final starts = <DateTime>[];
    DateTime? start;
    DateTime? prev;
    for (final r in sorted) {
      if (prev != null && r.date == prev) continue; // نفس اليوم متسجّل مرتين
      final continues = prev != null && _nextDay(prev, r.date);
      if (vacationStatusIds.contains(r.status)) {
        if (start == null || !continues) {
          start = r.date;
          starts.add(start);
        }
      } else {
        start = null;
      }
      prev = r.date;
    }
    return starts;
  }

  /// بترجّع إشعارات اليوم 9 و10 للإجازات اللي فاتت (بنفس الـ id بتاع الأصلي
  /// فمفيش تكرار على نفس الموبايل). بتتحط "مقروءة" عشان البادچ ما يولعش.
  /// اليوم الحالي بيتعامل معاه الكود الأساسي في [sync].
  static Future<void> _backfill(
    String employeeNo,
    List<AttendanceRecord> records,
    Set<int> vacationIds,
    DateTime today,
  ) async {
    for (final start in vacationStarts(records, vacationIds)) {
      for (var day = firstReminderDay; day <= vacationDays; day++) {
        final date = DateTime(start.year, start.month, start.day + day - 1, 9);
        if (!date.isBefore(today)) continue; // النهارده وبعده مش "فاتت"
        final msg = message(start, day);
        await NotificationInbox.addIfAbsent(
          employeeNo,
          InboxItem(
            id: '${start.year}-${start.month}-${start.day}-d$day',
            day: day,
            vacationStart: start,
            title: msg.title,
            body: msg.body,
            createdAt: date,
            read: true,
          ),
        );
      }
    }
    NotificationInbox.refresh(employeeNo);
  }

  /// رقم اليوم في الإجازة (أول يوم = 1).
  static int dayNumber(DateTime start, DateTime today) {
    // UTC عشان تغيير التوقيت الصيفي ما يبوّظش حساب الأيام
    final a = DateTime.utc(start.year, start.month, start.day);
    final b = DateTime.utc(today.year, today.month, today.day);
    return b.difference(a).inDays + 1;
  }

  static String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  /// لون اليوم: 8 أصفر، 9 برتقالي، 10 أحمر (كل ما الإجازة تقرب تخلص اللون يسخن).
  static Color dayColor(int day) {
    if (day >= vacationDays) return const Color(0xFFEF4444);
    if (day == vacationDays - 1) return const Color(0xFFF97316);
    return const Color(0xFFF59E0B);
  }

  /// نص الإشعار ليوم [day] (9 أو 10): [body] نص عادي للصندوق، و[htmlBody]
  /// منسّق للإشعار الكبير، و[summary] السطر الصغير (المتبقي).
  @visibleForTesting
  static ({String title, String body, String htmlBody, String summary}) message(
    DateTime start,
    int day,
  ) {
    final returnDate = DateTime(start.year, start.month, start.day + vacationDays);
    final remaining = vacationDays - day;
    final back = _fmt(returnDate);
    final String body;
    final String htmlBody;
    final String summary;
    final String title;
    if (remaining <= 0) {
      title = '💼 إجازتك خلصت';
      body = 'إجازتك خلصت، وترجع الشغل بكرة $back';
      htmlBody = '✅ <b>إجازتك خلصت</b><br>'
          '💼 ترجع الشغل <b>بكرة $back</b>';
      summary = 'إجازتك خلصت';
    } else {
      final lead = remaining == 1
          ? 'فاضلك يوم واحد وإجازتك تخلص'
          : 'قدامك يومين وإجازتك تخلص';
      title = '🏖️ إجازتك قربت تخلص';
      body = '$lead (النهارده اليوم $day من $vacationDays)، '
          'وترجع الشغل يوم $back';
      htmlBody = '⏳ <b>$lead</b><br>'
          '🗓️ النهارده <b>اليوم $day من $vacationDays</b><br>'
          '💼 ترجع الشغل يوم <b>$back</b>';
      summary = remaining == 1 ? 'فاضلك يوم' : 'قدامك يومين';
    }
    return (
      title: title,
      body: body,
      htmlBody: htmlBody,
      summary: summary,
    );
  }

  /// تذكير جاي من السيرفر (push) إن السواق في اليوم [day] من إجازته:
  /// بنحسب بداية الإجازة من النهارده، ونحفظه في الجرس بنفس الـ id بتاع
  /// التذكير المحلي (فمفيش تكرار)، ونعرضه على الموبايل لو [show].
  static Future<void> fromPush(String employeeNo, int day, {bool show = true}) async {
    if (day < 1 || day > vacationDays) return;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - (day - 1));
    final msg = message(start, day);
    await NotificationInbox.addIfAbsent(
      employeeNo,
      InboxItem(
        id: '${start.year}-${start.month}-${start.day}-d$day',
        day: day,
        vacationStart: start,
        title: msg.title,
        body: msg.body,
        createdAt: now,
      ),
    );
    NotificationInbox.refresh(employeeNo);
    if (!show) return;
    await NotificationService().showVacationReminder(
      title: msg.title,
      body: msg.body,
      htmlBody: msg.htmlBody,
      summary: msg.summary,
      day: day,
      totalDays: vacationDays,
      color: dayColor(day),
    );
  }

  /// بتتنادى كل ما التطبيق يفتح بعد اللوجين.
  static Future<void> sync(String employeeNo) async {
    try {
      // 1) رقم حالة "D" من الـ dropdown (من غير ما نثبّت رقم)
      debugPrint('VACATION sync start employeeNo="$employeeNo"');
      final lists = await GetVehicleListRepo.getVehicleList();
      if (lists == null || lists.data.isEmpty) {
        debugPrint('VACATION stop: dropdown request failed or empty');
        return;
      }
      final statuses = lists.data.first.attendanceStatus;
      final vacationIds =
          statuses.where(isVacationStatus).map((s) => s.id).toSet();
      debugPrint('VACATION statuses=${statuses.map((s) => '${s.id}|${s.code}|${s.attendanceStatusNameAr}|${s.attendanceStatusNameEn}').toList()} '
          'vacation ids=$vacationIds');
      if (vacationIds.isEmpty) {
        debugPrint('VACATION stop: no vacation (راحة) status found');
        return;
      }

      // 2) حضور آخر 30 يوم (دورة 20 شغل + 10 إجازة)
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final records = await AttendanceRepo.getRecords(
        employeeNo,
        from: DateTime(today.year, today.month, today.day - 30),
        to: today,
      );
      if (records == null) {
        debugPrint('VACATION stop: attendance request failed');
        return;
      }

      // 2.5) موبايل جديد (أو بيانات اتمسحت): نرجّع إشعارات الإجازات اللي فاتت
      // من الحضور على السيرفر، عشان الصندوق يطلع زي ما كان على الموبايل القديم
      await _backfill(employeeNo, records, vacationIds, today);

      // 3) لازم يكون في إجازة حالية واليوم 8 أو 9 أو 10 بس
      final start = currentVacationStart(records, vacationIds);
      debugPrint('VACATION records=${records.length} vacationStart=$start');
      if (start == null) return;
      final day = dayNumber(start, today);
      debugPrint('VACATION day=$day (reminders only on $firstReminderDay..$vacationDays)');
      if (day < firstReminderDay || day > vacationDays) return;

      final msg = message(start, day);

      // 4) نحفظه في صندوق الإشعارات (مرة واحدة لكل يوم) ونعرضه كإشعار
      await NotificationInbox.addIfAbsent(
        employeeNo,
        InboxItem(
          id: '${start.year}-${start.month}-${start.day}-d$day',
          day: day,
          vacationStart: start,
          title: msg.title,
          body: msg.body,
          createdAt: now,
        ),
      );
      NotificationInbox.refresh(employeeNo);
      await NotificationService().showVacationReminder(
        title: msg.title,
        body: msg.body,
        htmlBody: msg.htmlBody,
        summary: msg.summary,
        day: day,
        totalDays: vacationDays,
        color: dayColor(day),
      );
    } catch (e) {
      debugPrint('VACATION REMINDER ERROR: $e');
    }
  }
}
