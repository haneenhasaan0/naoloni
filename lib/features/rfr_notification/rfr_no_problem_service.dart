import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/home/data/repo/driver_vehicle_repo.dart';
import 'package:qr_code/features/vacation/notification_inbox.dart';

/// إشعار السواق لما التحكم يقفل بلاغ (RFR) لعربيته (No Problem) من السيستم.
///
/// قايمة البلاغات المفتوحة (RFR/Search) فيها بس البلاغات الشغالة، فلما التحكم
/// يدوس Save بـ NoProblem البلاغ بيختفي منها (أو حالته بتتغيّر). والتطبيق
/// مفتوح بنسأل كل [pollInterval] ونقارن بلاغات عربية السواق بآخر نسخة
/// محفوظة، وأي بلاغ اختفى أو اتغيّرت حالته = إشعار في الجرس.
/// أول مرة بنحفظ الموجود بس من غير إشعارات (عشان القديم ما يتعرضش كله).
class RfrNoProblemService {
  static const pollInterval = Duration(seconds: 15);

  static Timer? _timer;
  static bool _busy = false;
  static LinkedVehicle? _linked;

  static String _key(String employeeNo, int vehicleId) =>
      'kWoStatus_${employeeNo.trim()}_$vehicleId';

  /// بتبدأ المتابعة (مرة فورًا وبعدين كل [pollInterval]) طول ما التطبيق مفتوح.
  static void start(String employeeNo) {
    stop();
    _linked = null;
    debugPrint('RFR NOPROBLEM start employeeNo="$employeeNo" '
        'every ${pollInterval.inSeconds}s');
    sync(employeeNo);
    _timer = Timer.periodic(pollInterval, (_) => sync(employeeNo));
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static String? _backfilledFor;

  static DateTime? _date(dynamic v) =>
      v == null ? null : DateTime.tryParse(v.toString());

  /// بترجّع إشعار "البلاغ اتقفل" للبلاغات المقفولة (RFR/Search?IsDeleted=true)
  /// لعربية السواق خلال [NotificationInbox.retention]. بنفس الـ id بتاع
  /// الإشعار الأصلي (`rfr-ID-closed`) فمفيش تكرار لو الإشعار موجود، وبتتحط
  /// "مقروءة" عشان البادچ ما يولعش.
  static Future<void> _backfillClosed(
    String employeeNo,
    int vehicleId,
    String? plate,
  ) async {
    try {
      final response = await ApiProvider.get(
        endPoint: ApiConstants.rfrVehicleDetails,
        queryParam: {'IsDeleted': 'true'},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final body = response.data;
      final list = (body is Map ? body['data'] : null) as List? ?? [];
      final cutoff = DateTime.now().subtract(NotificationInbox.retention);
      var added = 0;
      for (final e in list) {
        if (e is! Map) continue;
        if (e['vehicleId']?.toString() != vehicleId.toString()) continue;
        final id = e['id']?.toString();
        if (id == null) continue;
        // وقت القفل لو السيرفر بيرجّعه، وإلا آخر تعديل، وإلا تاريخ البلاغ
        final closedAt = _date(e['modifiedAt']) ??
            _date(e['closedAt']) ??
            _date(e['issuedDate']);
        if (closedAt == null || !closedAt.isAfter(cutoff)) continue;
        final serial = e['serialNo']?.toString() ?? '';
        await NotificationInbox.addIfAbsent(
          employeeNo,
          InboxItem(
            id: 'rfr-$id-closed',
            kind: InboxItem.kindRfr,
            day: 0,
            vacationStart: closedAt,
            title: '✅ بلاغ عربيتك اتقفل',
            body: 'التحكم قفل البلاغ${serial.isEmpty ? '' : ' $serial'}'
                '${plate == null ? '' : ' للعربية $plate'} - مفيش عطل',
            createdAt: closedAt,
            read: true,
          ),
        );
        added++;
      }
      debugPrint('RFR NOPROBLEM backfill closed=${list.length} restored=$added');
      NotificationInbox.refresh(employeeNo);
    } catch (e) {
      debugPrint('RFR NOPROBLEM backfill ERROR: $e');
    }
  }

  /// موبايل جديد: بترجّع إشعارات أوامر الورشة (اتفتح / صيانة / اتقفل) خلال آخر
  /// شهر من بيانات السيرفر، بنفس الـ id بتاع الإشعار الأصلي (`wo-ID-sحالة`)
  /// فمفيش تكرار على نفس الموبايل. بتتحط "مقروءة" عشان البادچ ما يولعش.
  /// السيرفر بيرجّع الحالة الحالية بس، فبنرجّع "اتفتح" لكل أمر، و"صيانة" أو
  /// "اتقفل" حسب حالته دلوقتي.
  static Future<void> _backfillWorkOrders(
    String employeeNo,
    List list,
    int vehicleId,
    String? plate,
  ) async {
    try {
      final cutoff = DateTime.now().subtract(NotificationInbox.retention);
      final forPlate = plate == null ? '' : ' للعربية $plate';
      var added = 0;

      Future<void> add(
          String id, String s, String title, String text, DateTime at) async {
        if (!at.isAfter(cutoff)) return;
        await NotificationInbox.addIfAbsent(
          employeeNo,
          InboxItem(
            id: 'wo-$id-s$s',
            kind: InboxItem.kindRfr,
            day: 0,
            vacationStart: at,
            title: title,
            body: text,
            createdAt: at,
            read: true,
          ),
        );
        added++;
      }

      for (final e in list) {
        if (e is! Map) continue;
        if (e['vehicleId']?.toString() != vehicleId.toString()) continue;
        final id = e['id']?.toString();
        if (id == null) continue;
        final serial = e['serialNo']?.toString() ?? '';
        final report = serial.isEmpty ? '' : ' $serial';
        final status = e['workOrderStatus']?.toString();
        final openedAt = _date(e['issuedDate']);
        final changedAt = _date(e['modifiedAt']) ?? openedAt;

        if (openedAt != null) {
          await add(id, '3', '🔔 اتفتح بلاغ على عربيتك',
              'اتفتح البلاغ$report$forPlate', openedAt);
        }
        if (status == '1' && changedAt != null) {
          await add(id, '1', '🔧 عربيتك في الصيانة',
              'بيتم صيانة المركبة$forPlate - البلاغ$report', changedAt);
        } else if (status == '2' && changedAt != null) {
          await add(id, '2', '✅ البلاغ اتقفل',
              'البلاغ$report اتقفل، تقدر تبدأ رحلتك', changedAt);
        }
      }
      debugPrint('RFR NOPROBLEM backfill work orders restored=$added');
      NotificationInbox.refresh(employeeNo);
    } catch (e) {
      debugPrint('RFR NOPROBLEM backfill work orders ERROR: $e');
    }
  }

  static Future<void> sync(String employeeNo) async {
    if (_busy) return; // الطلب اللي فات لسه شغال
    _busy = true;
    try {
      // العربية المربوطة بالسواق (بنجيبها مرة وبنفتكرها)
      _linked ??= await DriverVehicleRepo.getLinkedVehicle(employeeNo);
      final linked = _linked;
      final vehicleId = linked?.id;
      if (vehicleId == null) {
        debugPrint('RFR NOPROBLEM stop: driver "$employeeNo" has no vehicle');
        return;
      }

      // أوامر الشغل في الورشة لعربية السواق. workOrderStatus: 1 = Active (صيانة)،
      // 2 = Closed، 3 = Opened.
      final response = await ApiProvider.get(
        endPoint: ApiConstants.workshopWorkOrder,
        queryParam: {'VehicleIdSearch': vehicleId, 'IsDeleted': 'false'},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final body = response.data;
      final list = (body is Map ? body['data'] : null) as List? ?? [];

      // id -> {s: الحالة, n: رقم البلاغ}
      final current = <String, Map<String, String>>{};
      for (final e in list) {
        if (e is! Map) continue;
        if (e['vehicleId']?.toString() != vehicleId.toString()) continue;
        final id = e['id']?.toString();
        if (id == null) continue;
        current[id] = {
          's': e['workOrderStatus']?.toString() ?? '',
          'n': e['serialNo']?.toString() ?? '',
        };
      }
      debugPrint('RFR NOPROBLEM poll vehicleId=$vehicleId total=${list.length} '
          'mine=${current.length}');

      // موبايل جديد: نرجّع إشعارات البلاغات اللي اتقفلت خلال آخر شهر من السيرفر
      if (_backfilledFor != employeeNo) {
        _backfilledFor = employeeNo;
        await _backfillClosed(employeeNo, vehicleId, linked?.plate);
        await _backfillWorkOrders(employeeNo, list, vehicleId, linked?.plate);
      }

      final key = _key(employeeNo, vehicleId);
      final saved = SharedPref.getString(key);
      final encoded = jsonEncode(current);
      if (saved == null) {
        // أول مرة: خط أساس بس من غير إشعارات
        debugPrint('RFR NOPROBLEM baseline mine=${current.length}');
        await SharedPref.setString(key, encoded);
        return;
      }
      if (saved == encoded) return; // مفيش تغيير

      final previous = (jsonDecode(saved) as Map).map(
        (k, v) => MapEntry(k.toString(), Map<String, String>.from(v as Map)),
      );

      // أمر جديد، أو أمر حالته اتغيّرت = إشعار حسب الحالة الجديدة
      final now = DateTime.now();
      final plate = linked?.plate;
      final forPlate = plate == null ? '' : ' للعربية $plate';
      for (final entry in current.entries) {
        final id = entry.key;
        final cur = entry.value;
        final old = previous[id];
        if (old != null && old['s'] == cur['s']) continue;
        final serial = cur['n'] ?? '';
        final report = serial.isEmpty ? '' : ' $serial';
        final String title;
        final String text;
        switch (cur['s']) {
          case '3':
            title = '🔔 اتفتح بلاغ على عربيتك';
            text = 'اتفتح البلاغ$report$forPlate';
          case '1':
            title = '🔧 عربيتك في الصيانة';
            text = 'بيتم صيانة المركبة$forPlate - البلاغ$report';
          case '2':
            title = '✅ البلاغ اتقفل';
            text = 'البلاغ$report اتقفل، تقدر تبدأ رحلتك';
          default:
            continue;
        }
        final itemId = 'wo-$id-s${cur['s']}';
        debugPrint('RFR NOPROBLEM notify $itemId');
        await NotificationInbox.addIfAbsent(
          employeeNo,
          InboxItem(
            id: itemId,
            kind: InboxItem.kindRfr,
            day: 0,
            vacationStart: now,
            title: title,
            body: text,
            createdAt: now,
          ),
        );
      }
      // أمر كان موجود واختفى من القايمة (السيرفر بيشيل المقفول من
      // IsDeleted=false) = اتقفل. بنبعت إشعار "اتقفل" لو ماتبعتش قبل كده.
      for (final entry in previous.entries) {
        if (current.containsKey(entry.key)) continue;
        if (entry.value['s'] == '2') continue; // اتقفل وإشعاره اتبعت
        final serial = entry.value['n'] ?? '';
        final report = serial.isEmpty ? '' : ' $serial';
        debugPrint('RFR NOPROBLEM notify closed (removed) wo-${entry.key}-s2');
        await NotificationInbox.addIfAbsent(
          employeeNo,
          InboxItem(
            id: 'wo-${entry.key}-s2',
            kind: InboxItem.kindRfr,
            day: 0,
            vacationStart: now,
            title: '✅ البلاغ اتقفل',
            body: 'البلاغ$report اتقفل، تقدر تبدأ رحلتك',
            createdAt: now,
          ),
        );
      }
      await SharedPref.setString(key, encoded);
      NotificationInbox.refresh(employeeNo);
    } catch (e) {
      debugPrint('RFR NOPROBLEM ERROR: $e');
    } finally {
      _busy = false;
    }
  }
}
