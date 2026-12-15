import 'dart:developer';

import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/features/casual_mission/data/model/vehicle_list_reponse.dart';

import '../../../../core/services/local/shared_pref.dart';

class GetVehicleListRepo {
  static Future<VehicleListReponse?> getVehicleList() async {
    try {
      final response = await ApiProvider.get(
          endPoint: ApiConstants.vehicleList,
          header: {"Authorization": "Bearer ${SharedPref.getToken()}"},
          queryParam: {"lang":"en"}
      );

      log('STATUS: ${response.statusCode}');
      log('API DATA: ${response.data}');

      if (response.statusCode == 200) {
        return VehicleListReponse.fromJson(response.data);
      }

      throw Exception('Failed to load vehicle list');
    } catch (e, s) {
      log('GET VEHICLE ERROR: $e');
      log('STACK TRACE: $s');
      return null;
    }
  }
}