import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

/// بيانات مأمورية العربية: السواق والمشروع والتريلا المربوطين بيها.
typedef VehicleMission = ({
  int? driverId,
  int? projectId,
  int? trailerId,
  int? missionProjectId,
});

/// المشروع ولوحة التريلا المربوطين بالعربية (للعرض).
typedef VehicleMissionExtras = ({String? trailerPlate, String? project});

/// بيانات رخصة العربية (للعرض).
typedef VehicleLicenseInfo = ({String? issued, String? expiry, String? issuer});

class VehicleMissionRepo {
  static String? _s(dynamic v) {
    final t = v?.toString().trim();
    return (t == null || t.isEmpty || t == 'null') ? null : t;
  }

  /// لوحة المقطورة [trailerId] من RFR/GetTrailerById.
  static Future<String?> _trailerPlate(int trailerId, Map<String, String> headers) async {
    try {
      final res = await ApiProvider.get(
        endPoint: 'RFR/GetTrailerById',
        queryParam: {'TrailerId': trailerId},
        header: headers,
      );
      var d = res.data is Map ? (res.data as Map)['data'] : null;
      if (d is List) d = d.isEmpty ? null : d.first;
      final plate = d is Map
          ? _s(d['plateNumber']) ?? _s(d['trailerPlateNumber']) ?? _s(d['licensePlate'])
          : null;
      debugPrint('TRAILER by id $trailerId: plate=$plate raw=${res.data}');
      return plate;
    } catch (e) {
      debugPrint('TRAILER by id $trailerId ERROR: $e');
      return null;
    }
  }

  /// اسم المشروع ولوحة التريلا من مأمورية العربية. لو المأمورية مفيهاش اللوحة
  /// بس فيها TrailerId، بندوّر على لوحتها في قايمة العربيات.
  static Future<VehicleMissionExtras> getExtras(int vehicleId, {String? plate}) async {
    String? trailerPlate;
    String? project;
    try {
      final headers = {
        'Authorization': 'Bearer ${SharedPref.getToken()}',
        'Accept': 'application/json',
      };
      final response = await ApiProvider.get(
        endPoint: 'PMRequest/GetMissionByVehicleId',
        queryParam: {'VehicleId': vehicleId},
        header: headers,
      );
      final data = response.data['data'];
      if (data is List && data.isNotEmpty && data.first is Map) {
        final m = data.first as Map;
        project = _s(m['projectNameAr']) ?? _s(m['projectNameEn']) ?? _s(m['projectName']);
        trailerPlate = _s(m['trailerPlateNumber']) ??
            _s(m['trailerPlate']) ??
            _s(m['trailerLicensePlate']);
        final trailerId = int.tryParse(m['trailerId']?.toString() ?? '');
        // PMRequest بيرجّع trailerId من غير اللوحة. المقطورات جدول لوحدها
        // (trailerId مش vehicleId)، فبنجيب لوحتها من RFR/GetTrailerById.
        if (trailerPlate == null && trailerId != null && trailerId > 0) {
          trailerPlate = await _trailerPlate(trailerId, headers);
        }
      }
    } catch (e) {
      debugPrint('VEHICLE extras ERROR vehicle $vehicleId: $e');
    }

    // لو لسه ناقص: آخر رحلة للعربية (Trip/Search) فيها المشروع ولوحة التريلا
    if (trailerPlate == null || project == null) {
      try {
        final now = DateTime.now();
        String d(DateTime t) =>
            '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
        final res = await ApiProvider.get(
          endPoint: '/Trip/Search',
          queryParam: {
            'StartDate_Search': d(now.subtract(const Duration(days: 30))),
            // بكره: الفلتر بالتاريخ بس، فالنهارده لوحده بيستبعد رحلات النهارده.
            'EndDate_Search': d(now.add(const Duration(days: 1))),
            'BusinessSectorId_Search': 0,
            'ProjectId_Search': 0,
            'MissionHeaderId_Search': 0,
            'VehicleId_Search': vehicleId,
            'lang': 'en',
          },
          header: {
            'Authorization': 'Bearer ${SharedPref.getToken()}',
            'Accept': 'application/json',
          },
        );
        final list = (res.data is Map ? res.data['data'] : null) as List? ?? [];
        final key = plate?.trim().toLowerCase();
        final trips = list.whereType<Map>().where((t) {
          if (key == null) return true;
          return _s(t['vehiclePlateNumber'])?.toLowerCase() == key;
        }).toList()
          ..sort((a, b) => (_s(b['startDate']) ?? _s(b['createdAt']) ?? '')
              .compareTo(_s(a['startDate']) ?? _s(a['createdAt']) ?? ''));
        for (final t in trips) {
          trailerPlate ??= _s(t['trailerPlateNumber']);
          project ??= _s(t['projectNameAr']) ?? _s(t['projectNameEn']);
          if (trailerPlate != null && project != null) break;
        }
        debugPrint('VEHICLE extras from trips: trips=${trips.length} '
            'trailer=$trailerPlate project=$project');
      } catch (e) {
        debugPrint('VEHICLE extras trips ERROR vehicle $vehicleId: $e');
      }
    }
    return (trailerPlate: trailerPlate, project: project);
  }

  /// رخصة العربية: تاريخ الإصدار والانتهاء وجهة الإصدار (من Vehicle/Search).
  /// اسم الجهة بيتجاب من الداتا لو موجود، وإلا بنحوّل licenseIssuerId لاسم
  /// من قايمة الـ dropdowns.
  static Future<VehicleLicenseInfo> getLicenseInfo(int vehicleId) async {
    String? issued, expiry, issuer;
    try {
      final headers = {
        'Authorization': 'Bearer ${SharedPref.getToken()}',
        'Accept': 'application/json',
      };
      final res = await ApiProvider.get(
        endPoint: ApiConstants.vehicleDetails,
        queryParam: {'IsDeleted': 'false'},
        header: headers,
      );
      final list = (res.data is Map ? res.data['data'] : null) as List? ?? [];
      for (final v in list) {
        if (v is Map && v['vehicleId']?.toString() == vehicleId.toString()) {
          issued = _s(v['licenseIssueDate']);
          expiry = _s(v['licenseExpiryDate']);
          issuer = _s(v['licenseIssuerNameEn']) ??
              _s(v['licenseIssuerName']) ??
              _s(v['licenseIssuerNameAr']);
          final issuerId = _s(v['licenseIssuerId']);
          if (issuer == null && issuerId != null) {
            final dd = await ApiProvider.get(
              endPoint: ApiConstants.vehicleList,
              queryParam: {'lang': 'en'},
              header: headers,
            );
            // data هنا List فيها عنصر واحد (زي Datum في vehicle_list_reponse)
            var inner = dd.data is Map ? dd.data['data'] : null;
            if (inner is List) inner = inner.isNotEmpty ? inner.first : null;
            final issuers = inner is Map ? inner['licenseIssuer'] : null;
            if (issuers is List) {
              for (final i in issuers) {
                if (i is Map && i['id']?.toString() == issuerId) {
                  issuer = _s(i['name']);
                  break;
                }
              }
            }
          }
          break;
        }
      }
    } catch (e) {
      debugPrint('VEHICLE license ERROR vehicle $vehicleId: $e');
    }
    return (issued: _fmt(issued), expiry: _fmt(expiry), issuer: issuer);
  }

  static String? _fmt(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return null;
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    // DateTime.weekday: 1 = الاثنين ... 7 = الأحد
    return '${days[d.weekday - 1]} '
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  /// نفس اللي صفحة إنشاء الـ RFR في الـ FMS بتعمله: بتجيب مأمورية العربية
  /// (PMRequest/GetMissionByVehicleId) وبتاخد منها DriverId وProjectId وTrailerId.
  static Future<VehicleMission?> getByVehicleId(int vehicleId) async {
    try {
      final response = await ApiProvider.get(
        endPoint: 'PMRequest/GetMissionByVehicleId',
        queryParam: {'VehicleId': vehicleId},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final data = response.data['data'];
      debugPrint('RFR mission for vehicle $vehicleId: message=${response.data['message']} '
          'records=${data is List ? data.length : data}');
      if (data is! List || data.isEmpty) return null;
      final m = data.first;
      debugPrint('RFR mission row for vehicle $vehicleId: $m');
      int? n(dynamic v) => int.tryParse(v?.toString() ?? '');
      return (
        driverId: n(m['driverId']),
        projectId: n(m['projectId']),
        trailerId: n(m['trailerId']),
        missionProjectId: n(m['missionProjectId'] ?? m['MissionProjectId']),
      );
    } catch (e) {
      debugPrint('RFR mission ERROR vehicle $vehicleId: $e');
      return null;
    }
  }
}
