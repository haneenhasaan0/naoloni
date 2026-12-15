import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/services/api_provider/api_constants.dart';
import '../../../../core/services/api_provider/api_provider.dart';
import '../../../../core/services/local/shared_pref.dart';

/// سواقين العربية والمقطورة من مأمورية العربية (endpoint الـ backend الجديد).
typedef VehicleMissionInfo = ({
  String? driver1,
  String? driver2,
  String? trailerPlate,
  String? salesOrder,
});

class VehicleMissionInfoRepo {
  static String? _s(Object? v) {
    final t = v?.toString().trim();
    return (t == null || t.isEmpty || t == 'null') ? null : t;
  }

  static Future<VehicleMissionInfo?> getByVehicleId(int vehicleId) async {
    try {
      final res = await ApiProvider.get(
        endPoint: ApiConstants.missionByVehicle,
        queryParam: {'VehicleId': vehicleId},
        header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
      );
      log('MISSION INFO STATUS=${res.statusCode} DATA=${res.data}');
      if (res.statusCode != 200 || res.data is! Map) return null;
      final list = res.data['data'];
      if (list is! List || list.isEmpty || list.first is! Map) return null;
      final m = list.first as Map;
      return (
        driver1: _s(m['driverName1']),
        driver2: _s(m['driverName2']),
        trailerPlate: _s(m['trailerPlateNumber']),
        salesOrder: _s(m['salesOrderId']),
      );
    } on DioException catch (e) {
      log('MISSION INFO ERROR: ${e.response?.statusCode} ${e.response?.data}');
    } catch (e) {
      log('MISSION INFO PARSE ERROR: $e');
    }
    return null;
  }
}
