import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/casual_mission/data/model/vehicle_list_reponse.dart';
import 'package:qr_code/features/casual_mission/data/repo/get_vehicle_list_repo.dart';

/// صف حالة حضور واحدة (P, P-W, D, ...) بعدد أيامها.
class StatusCount {
  final AttendanceStatus status;
  final int days;
  const StatusCount(this.status, this.days);

  /// الحالات اللي ليها أب (P-W تحت P مثلاً) بتتعد جوا الأب، فمالهاش أجر لوحدها.
  bool get isChild => status.parentAttendanceStatusId != null;
}

/// ملخص راتب سواق واحد، بنفس حسابات تبويب Payroll في FMS.
class SalarySummary {
  final DateTime from;
  final DateTime to;
  final List<StatusCount> statuses;

  /// TOTAL: مجموع الحالات الرئيسية (اللي مالهاش أب).
  final int total;

  /// OVERTIME: اللي فوق 20 يوم.
  final int overtime;

  /// WAGE: مجموع (عدد أيام كل حالة رئيسية × أجرها).
  final double wage;
  final int casualMissionDays;
  final double casualMissionValue;
  final String? notes;

  const SalarySummary({
    required this.from,
    required this.to,
    required this.statuses,
    required this.total,
    required this.overtime,
    required this.wage,
    required this.casualMissionDays,
    required this.casualMissionValue,
    required this.notes,
    required this.workDays,
  });

  double get finalTotal => wage + casualMissionValue;

  /// الحالات اللي مش أيام شغل، فمابتتحسبش في "إجمالي أيام العمل".
  static const nonWorkCodes = {'D', 'X', 'S', 'SS'};

  /// الحرف (D, X...) بيبقى في اسم الحالة مش في `code`، فبنشيّك على الاتنين.
  /// وكمان أي حالة نوعها "راحة" (حتى لو حرفها مختلف) مابتتحسبش يوم شغل.
  static bool isNonWork(AttendanceStatus s) =>
      [s.attendanceStatusNameEn, s.attendanceStatusNameAr, s.code]
          .any((v) => nonWorkCodes.contains(v.trim().toUpperCase())) ||
      isRest(s);

  static bool isRest(AttendanceStatus s) => [
        s.descriptionNameAr,
        s.descriptionNameEn,
        s.attendanceStatusNameAr,
      ].any((v) => v.contains('راحة') || v.contains('راحه') || v.trim().toLowerCase() == 'rest');

  /// أيام العمل: كل يوم حالته (أو حالة أبوه) مش من [nonWorkCodes].
  final int workDays;

  /// الأوفرتايم محسوب من أيام العمل بس (اللي فوق 20 يوم).
  int get workOvertime => workDays > 20 ? workDays - 20 : 0;
}

class SalaryRepo {
  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// الفترة زي FMS: من يوم 21. لو النهارده 20 أو أقل نبدأ من 21 الشهر اللي فات.
  static DateTime periodStart([DateTime? now]) {
    final n = now ?? DateTime.now();
    return n.day <= 20 ? DateTime(n.year, n.month - 1, 21) : DateTime(n.year, n.month, 21);
  }

  /// راتب "شهر [month]" (1..12) = من 21 الشهر اللي قبله لحد 20 الشهر ده
  /// (نوفمبر = 21 أكتوبر → 20 نوفمبر). بترجّع بداية الفترة (يوم 21).
  /// لو الفترة لسه ما بدأتش (شهر جاي في السنة دي) بناخد نفس الشهر من السنة اللي فاتت.
  /// بداية فترة شهر [month] في سنة [year]: يوم 21 من الشهر اللي قبله.
  static DateTime startForMonthOfYear(int month, int year) => DateTime(year, month - 1, 21);

  static DateTime startForMonth(int month, [DateTime? now]) {
    final n = now ?? DateTime.now();
    final s = DateTime(n.year, month - 1, 21);
    return s.isAfter(n) ? DateTime(n.year - 1, month - 1, 21) : s;
  }

  /// قيمة اليوم الواحد لكل نوع من `AttendanceStatus/Search` (حقل wage).
  /// لو الطلب فشل بنفضل على القيم اللي جاية من الـ dropdown.
  static Future<List<AttendanceStatus>> _withDayValues(List<AttendanceStatus> options) async {
    try {
      final response = await ApiProvider.get(
        endPoint: ApiConstants.attendanceStatusSearch,
        queryParam: {'PageNo': 1, 'PageSize': 200, 'IsDeleted': false},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final rows = response.data['data'] as List? ?? [];
      final wages = <int, double>{
        for (final r in rows.cast<Map>())
          if (r['id'] != null) (r['id'] as num).toInt(): double.tryParse('${r['wage']}') ?? 0,
      };
      debugPrint('SALARY day values: $wages');
      for (final s in options) {
        final w = wages[s.id];
        if (w != null) s.wage = w;
      }
    } catch (e) {
      debugPrint('SALARY day values ERROR: $e');
    }
    return options;
  }

  /// نهاية الفترة: يوم 20 في الشهر اللي بعد [start] (21 نوفمبر → 20 ديسمبر).
  static DateTime periodEnd(DateTime start) => DateTime(start.year, start.month + 1, 20);

  /// بداية الفترة اللي قبل/بعد [start] بعدد [months] شهور.
  static DateTime shiftPeriod(DateTime start, int months) =>
      DateTime(start.year, start.month + months, 21);

  /// بترجّع null لو الطلب فشل، وملخص فاضي (كله أصفار) لو السواق مالوش سجل.
  static Future<SalarySummary?> getSummary(String employeeNo, {DateTime? start}) async {
    try {
      final from = start ?? periodStart();
      final to = periodEnd(from);

      final lists = await GetVehicleListRepo.getVehicleList();
      if (lists == null || lists.data.isEmpty) return null;
      final options = await _withDayValues(
        lists.data.first.attendanceStatus.where((s) => !s.isDeleted).toList(),
      );

      final response = await ApiProvider.get(
        endPoint: ApiConstants.searchSalary,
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

      final counts = <int, int>{for (final s in options) s.id: 0};
      var casualDays = 0;
      var casualValue = 0.0;
      var workDays = 0;
      String? notes;

      if (mine.isNotEmpty) {
        final row = mine.first;
        notes = row['terminateNotes']?.toString();

        final rawAtt = row['attendanceJson'];
        if (rawAtt is String && rawAtt.isNotEmpty) {
          for (final item in jsonDecode(rawAtt) as List) {
            final id = int.tryParse(item['AttendanceStatus']?.toString() ?? '');
            if (id == null) continue;
            final status = options.where((s) => s.id == id).firstOrNull;
            if (status == null) continue;
            counts[status.id] = (counts[status.id] ?? 0) + 1;
            // زي FMS: الحالة الفرعية بتتعد كمان على أبوها
            final parent = status.parentAttendanceStatusId;
            if (parent != null && counts.containsKey(parent)) {
              counts[parent] = counts[parent]! + 1;
            }
            // يوم شغل لو لا حالته ولا حالة أبوه راحة/غياب (D, X, S, SS)
            final parentStatus = parent == null
                ? null
                : options.where((s) => s.id == parent).firstOrNull;
            if (!SalarySummary.isNonWork(status) &&
                (parentStatus == null || !SalarySummary.isNonWork(parentStatus))) {
              workDays++;
            }
          }
        }

        final rawCasual = row['casualMissionJson'];
        if (rawCasual is String && rawCasual.isNotEmpty) {
          final list = jsonDecode(rawCasual) as List;
          if (list.isNotEmpty) {
            casualDays = int.tryParse(list.first['CasualMissionDays']?.toString() ?? '') ?? 0;
            casualValue = double.tryParse(list.first['CasualMissionValue']?.toString() ?? '') ?? 0;
          }
        }
      }

      final parents = options.where((s) => s.parentAttendanceStatusId == null);
      final total = parents.fold<int>(0, (a, s) => a + (counts[s.id] ?? 0));
      final wage = parents.fold<double>(0, (a, s) => a + (counts[s.id] ?? 0) * s.wage);

      debugPrint('SALARY employeeNo="$employeeNo" found=${mine.isNotEmpty} '
          'total=$total workDays=$workDays wage=$wage casual=$casualDays/$casualValue');

      return SalarySummary(
        from: from,
        to: to,
        statuses: [for (final s in options) StatusCount(s, counts[s.id] ?? 0)],
        total: total,
        overtime: total > 20 ? total - 20 : 0,
        wage: wage,
        casualMissionDays: casualDays,
        casualMissionValue: casualValue,
        workDays: workDays,
        notes: notes,
      );
    } catch (e) {
      debugPrint('SALARY ERROR employeeNo="$employeeNo": $e');
      return null;
    }
  }
}
