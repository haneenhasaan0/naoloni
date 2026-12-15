import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

/// العربية المربوطة بالسواق (من Driver/SearchByEmployeeNo).
typedef LinkedVehicle = ({int? id, String? plate});

/// الـ endpoint بيرجّع السواق ومعاه العربية المربوطة بيه
/// (vehicleId / vehiclePlateNumber). لو السواق مش مربوط بعربية بنرجّع null.
class DriverVehicleRepo {
  /// سجل السواق ده بالظبط من الرد: لو الـ endpoint رجّع أكتر من سواق (أو تجاهل
  /// رقم الموظف) ماننفعش ناخد أول واحد، وإلا كل السواقين ياخدوا نفس العربية
  /// ونفس الإشعارات. بنطابق على employeeNo؛ ولو الرد مفيهوش الحقل ده خالص
  /// بنفترض إنه رجّع السواق المطلوب بس.
  static Map? _mine(List list, String employeeNo) {
    final rows = list.whereType<Map>().toList();
    if (rows.isEmpty) return null;
    final no = employeeNo.trim();
    final match =
        rows.where((e) => e['employeeNo']?.toString().trim() == no).firstOrNull;
    if (match != null) return match;
    final hasField = rows.any((e) => e['employeeNo'] != null);
    return hasField ? null : rows.first;
  }

  static Future<LinkedVehicle?> getLinkedVehicle(String employeeNo) async {
    try {
      final response = await ApiProvider.get(
        endPoint: ApiConstants.driverSearchByEmployeeNo,
        queryParam: {'EmployeeNo': employeeNo},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final list = response.data['data'] as List? ?? [];
      debugPrint('LINKED employeeNo="$employeeNo" status=${response.statusCode} records=${list.length} '
          'vehicleId=${list.isEmpty ? null : list.first['vehicleId']} '
          'plate=${list.isEmpty ? null : list.first['vehiclePlateNumber']}');
      final me = _mine(list, employeeNo);
      if (me == null) return null;
      final id = int.tryParse(me['vehicleId']?.toString() ?? '');
      final plate = me['vehiclePlateNumber']?.toString().trim();
      final hasPlate = plate != null && plate.isNotEmpty;
      if (id == null && !hasPlate) return null;
      return (id: id, plate: hasPlate ? plate : null);
    } catch (e) {
      debugPrint('LINKED ERROR employeeNo="$employeeNo": $e');
      return null;
    }
  }

  /// الـ driverId بتاع السواق (من نفس الـ endpoint) - بنبعته مع البلاغ (RFR)
  /// عشان اسم السواق يظهر في السيستم. بيرجّع null لو السواق مش لاقيينه.
  static Future<int?> getDriverId(String employeeNo) async {
    try {
      final response = await ApiProvider.get(
        endPoint: ApiConstants.driverSearchByEmployeeNo,
        queryParam: {'EmployeeNo': employeeNo},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final list = response.data['data'] as List? ?? [];
      return int.tryParse(_mine(list, employeeNo)?['driverId']?.toString() ?? '');
    } catch (e) {
      debugPrint('DRIVER ID ERROR employeeNo="$employeeNo": $e');
      return null;
    }
  }

  static Future<String?> getPlate(String employeeNo) async =>
      (await getLinkedVehicle(employeeNo))?.plate;
}
