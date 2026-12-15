import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

/// يوم واحد من حضور السواق: التاريخ (من غير وقت) + رقم الحالة (AttendanceStatus id).
typedef AttendanceRecord = ({DateTime date, int status});

class AttendanceRepo {
  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// حضور السواق [employeeNo] في الفترة من [from] لـ [to].
  /// الـ endpoint بيرجّع كل السواقين، فبنفلتر على رقم الموظف هنا.
  /// بترجّع null لو الطلب فشل (عشان ما نمسحش تذكير قديم بسبب خطأ شبكة).
  static Future<List<AttendanceRecord>?> getRecords(
    String employeeNo, {
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final response = await ApiProvider.get(
        endPoint: ApiConstants.searchAttendanceSubsistence,
        queryParam: {'FromDate': _fmt(from), 'ToDate': _fmt(to)},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final data = response.data['data'] as List? ?? [];
      final mine = data.cast<Map>().where(
            (e) => e['employeeNo']?.toString().trim() == employeeNo.trim(),
          );
      debugPrint('VACATION attendance: status=${response.statusCode} '
          'rows=${data.length} allRecords=${response.data['allRecords']} '
          'driverFound=${mine.isNotEmpty} employeeNo="$employeeNo" '
          'sampleEmployeeNos=${data.take(3).map((e) => e['employeeNo']).toList()}');
      if (mine.isEmpty) return <AttendanceRecord>[];

      final raw = mine.first['attendanceJson'];
      debugPrint('VACATION attendanceJson=$raw');
      if (raw is! String || raw.isEmpty) return <AttendanceRecord>[];

      final records = <AttendanceRecord>[];
      for (final item in jsonDecode(raw) as List) {
        final d = DateTime.tryParse(item['AttendanceDate']?.toString() ?? '');
        final s = int.tryParse(item['AttendanceStatus']?.toString() ?? '');
        if (d == null || s == null) continue;
        records.add((date: DateTime(d.year, d.month, d.day), status: s));
      }
      return records;
    } catch (e) {
      debugPrint('ATTENDANCE ERROR employeeNo="$employeeNo": $e');
      return null;
    }
  }
}
