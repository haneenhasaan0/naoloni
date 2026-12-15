import 'dart:developer';

import 'package:dio/dio.dart';

import '../../../../core/services/api_provider/api_constants.dart';
import '../../../../core/services/api_provider/api_provider.dart';
import '../../../../core/services/local/shared_pref.dart';
import '../model/rfr_vehicle_details.dart';

/// حالة أمر الشغل في الورشة (Workshop RFR).
/// الحالة بتيجي من workOrderStatus: 1 = Active، 2 = Closed، 3 = Opened.
class WorkshopOrder {
  WorkshopOrder({required this.record, required this.status});

  /// السجل نفسه بنفس شكل بلاغ الـ RFR، فنعرضه بنفس الكروت.
  final Datum record;

  /// workOrderStatus من السيرفر.
  final int? status;

  bool get isActive => status == 1;
  bool get isClosed => status == 2;
  bool get isOpened => status == 3;
}

class RfrVehicleRepo {
  /// أوامر Opened (3) بس لو مفيش أمر أقدم منها اتقفل (2).
  /// لو 3 جه بعد 2، العربية شغالة وجاهزة للعمل مش Opened.
  /// [sortedDesc] مرتبة من الأحدث للأقدم.
  static List<Datum> openedOrders(List<WorkshopOrder> sortedDesc) {
    final out = <Datum>[];
    for (var i = 0; i < sortedDesc.length; i++) {
      final o = sortedDesc[i];
      if (!o.isOpened) continue;
      // أي أمر Closed للعربية (أقدم أو أحدث) يعني إن الـ Opened ده قديم/عدّى عليه الدور،
      // والعربية شغالة. الـ Opened بيتحسب بس لو مفيش ولا أمر Closed خالص.
      if (sortedDesc.any((e) => e.isClosed)) continue;
      out.add(o.record);
    }
    return out;
  }

  /// أوامر الشغل في الورشة (Workshop RFR). لو فشل الطلب بنرجّع قايمة فاضية
  /// عشان الحالة تفضل Opened بدل ما الشاشة تقع.
  static Future<List<WorkshopOrder>> getWorkshopOrders() async {
    try {
      final response = await ApiProvider.get(
        endPoint: ApiConstants.workshopWorkOrder,
        // من غير PageSize السيرفر بيرجّع أول صفحة بس، وأوامر العربية الأحدث (Closed) ممكن ما توصلش.
        queryParam: {"IsDeleted": "false", "PageNo": 1, "PageSize": 1000},
        header: {"Authorization": "Bearer ${SharedPref.getToken()}"},
      );
      final body = response.data;
      final list = body is Map ? body['data'] : null;
      if (response.statusCode != 200 || list is! List) return [];
      final out = <WorkshopOrder>[];
      for (final raw in list) {
        try {
          final map = Map<dynamic, dynamic>.from(raw as Map);
          final status = int.tryParse('${map['workOrderStatus']}');
          out.add(WorkshopOrder(record: Datum.fromJson(map), status: status));
        } catch (e) {
          log('WORKSHOP item parse error: $e');
        }
      }
      log('WORKSHOP orders count=${out.length}');
      return out;
    } catch (e) {
      log('WORKSHOP ERROR: $e');
      return [];
    }
  }

  static Future<RfrVehicleDetailsResponse?> getVehicleDetails() async {
    try {
      final token = SharedPref.getToken();

      print('TOKEN EXISTS: ${token.toString().isNotEmpty}');

      final response = await ApiProvider.get(
        endPoint: ApiConstants.rfrVehicleDetails,
        queryParam: {"IsDeleted": "false"},
        header: {"Authorization": "Bearer $token"},
      );

      if (response.statusCode == 200) {     try {
        print('RAW API DATA = ${response.data}');
        print('DRIVER DETAILS URL = ${response.requestOptions.uri}');

        final jsonData = Map<String, dynamic>.from(response.data);

        print('RESPONSE KEYS = ${jsonData.keys.toList()}');

        final result = RfrVehicleDetailsResponse.fromJson(jsonData);

        print('PARSED VEHICLES COUNT = ${result.data.length}');

        if (result.data.isNotEmpty) {
          print('FIRST PLATE = ${result.data.first.vehiclePlateNumber}');
        }

        return result;
      } catch (e, stackTrace) {
        log('PARSING ERROR: $e');
        log('PARSING STACK TRACE: $stackTrace');
        rethrow;
      }}
    } on DioException catch (e, stackTrace) {
      log('RFR STATUS: ${e.response?.statusCode}');
      log('RFR DATA: ${e.response?.data}');
      log('RFR URL: ${e.requestOptions.uri}');
      log(
        'AUTH HEADER SENT: ${e.requestOptions.headers.containsKey('Authorization')}',
      );
      log('ERROR: $e');
      log('STACK TRACE: $stackTrace');
      rethrow;
    }
    return null;
  }
}
