import 'dart:developer';
import 'package:dio/dio.dart';
import 'package:qr_code/features/casual_mission/data/model/casual_mission_request.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/features/options/presentation/screen/missions_details_screen/missions_details_screen.dart'
    show MissionsRepo;
import '../../../../core/services/api_provider/api_constants.dart';
import '../../../../core/services/local/shared_pref.dart';
import '../model/casual_mission_reposne.dart';
import 'vehicle_plates_repo.dart';

class CasualMissionRepo {
  /// بيبعت المأمورية لـ Driver/SaveCasualMission.
  /// لو الـ FMS رفض (مثلًا العربية عليها مأمورية تانية) بيرجّع رد فيه
  /// message = "Fail" و error = "Vehicle^<رقم العربية>"، حتى لو السيرفر رجّعه كـ HTTP error.
  static Future<CasualMissionReposne?> saveCasualMission(CasualMissionRequest request) async {
    try {
      final full = await _withDayRows(request);
      final body = Map<String, dynamic>.from(full.toJson());
      log('SAVE REQUEST = $body');
      var requestt = await ApiProvider.post(
        endPoint: ApiConstants.casualMission,
        data: FormData.fromMap(body),
        header: {"Authorization": "Bearer ${SharedPref.getToken()}"},
      );
      log('SAVE STATUS = ${requestt.statusCode}');
      log('SAVE RESPONSE = ${requestt.data}');
      if (requestt.data is Map) {
        return CasualMissionReposne.fromJson(requestt.data);
      } else {
        return null;
      }
    } on DioException catch (e) {
      log('Casual mission STATUS: ${e.response?.statusCode}');
      log('Casual mission DATA: ${e.response?.data}');
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        return CasualMissionReposne.fromJson(data);
      }
      rethrow;
    }
  }

  /// مسح المأمورية من الـ FMS (Driver/DeleteCasualMission بالـ Id، زي الـ FMS).
  /// true = اتمسحت، false = السيرفر رفض، null = الطلب فشل.
  static Future<bool?> deleteCasualMission(int id) async {
    final header = {"Authorization": "Bearer ${SharedPref.getToken()}"};
    final ep = ApiConstants.deleteCasualMission;
    // الـ FMS بيبعته DELETE بالـ Id. مش متأكدين الـ Id بيتقري منين، فبنجرّب
    // الأشكال المعروفة بالترتيب، ونقف عند أول واحد السيرفر يقبله.
    final attempts = <(String, Future<Response<dynamic>> Function())>[
      ('DELETE ?Id=', () => ApiProvider.delete(endPoint: ep, queryParam: {'Id': id}, header: header)),
      ('DELETE /id', () => ApiProvider.delete(endPoint: '$ep/$id', header: header)),
      ('DELETE json', () => ApiProvider.delete(endPoint: ep, data: {'Id': id}, header: header)),
      ('DELETE form', () => ApiProvider.delete(endPoint: ep, data: FormData.fromMap({'Id': id}), header: header)),
      ('POST form', () => ApiProvider.post(endPoint: ep, data: FormData.fromMap({'Id': id}), header: header)),
    ];
    bool? result;
    for (final (name, send) in attempts) {
      try {
        final res = await send();
        log('DELETE MISSION $id [$name] STATUS=${res.statusCode} RESPONSE=${res.data}');
        if (res.data is Map) {
          if (!CasualMissionReposne.fromJson(res.data).isFail) return true;
          result = false;
        } else if ((res.statusCode ?? 0) >= 200 && (res.statusCode ?? 0) < 300) {
          return true;
        }
      } on DioException catch (e) {
        log('DELETE MISSION $id [$name] ERROR ${e.response?.statusCode}: ${e.response?.data}');
      }
    }
    return result;
  }

  /// المأمورية [id] لسه موجودة في الـ FMS؟ (بندوّر في مأموريات يوم [date] للقطاع).
  /// null لو الطلب فشل، عشان مانمسحش حاجة من الموبايل وإحنا مش متأكدين.
  static Future<bool?> missionExists(int id, DateTime date, int sectorId) async {
    // بندوّر في كل القطاعات عشان لو القطاع المحفوظ على الموبايل غلط مانمسحش بالغلط
    final rows = await MissionsRepo.allBetween(date, date);
    if (rows == null) {
      log('MISSION EXISTS $id day=$date -> request failed');
      return null;
    }
    final exists = rows.any((r) => _pick(r, ['id', 'Id', 'ID'])?.toInt() == id);
    log('MISSION EXISTS $id day=$date -> $exists');
    return exists;
  }

  /// مأموريات السواق في الـ FMS (آخر 60 يوم لحد النهاردة)، بكود السواق [employeeNo]
  /// أو بالـ [driverId]. null لو الطلب فشل.
  static Future<List<Map>?> driverMissions(String employeeNo, int? driverId) async {
    final today = DateTime.now();
    final rows = await MissionsRepo.allBetween(today.subtract(_lookBack), today);
    if (rows == null) return null;
    final code = employeeNo.trim();
    return rows.where((r) {
      final deleted = r['isDeleted'] ?? r['IsDeleted'];
      if (deleted == true || '$deleted'.toLowerCase() == 'true') return false;
      final byCode = code.isNotEmpty && '${r['employeeNo'] ?? ''}'.trim() == code;
      final byId = driverId != null &&
          _pick(r, ['driverId', 'driverID', 'DriverID'])?.toInt() == driverId;
      return byCode || byId;
    }).toList();
  }

  static int? rowId(Map r) => _pick(r, ['id', 'Id', 'ID'])?.toInt();
  static int? rowDriverId(Map r) => _pick(r, ['driverId', 'driverID', 'DriverID'])?.toInt();
  static int? rowVehicleId(Map r) => _pick(r, ['vehicleId', 'vehicleID', 'VehicleID'])?.toInt();
  static int? rowTypeId(Map r) =>
      _pick(r, ['casualMissionTypeId', 'casualMissionTypeID', 'CasualMissionTypeID'])?.toInt();
  static int? rowSectorId(Map r) =>
      _pick(r, ['businessSectorId', 'businessSectorID', 'BusinessSectorID', '_sector'])?.toInt();
  static int rowDays(Map r) => _pick(r, ['days', 'Days'])?.toInt() ?? 1;
  static num rowValue(Map r) => _pick(r, ['value', 'Value']) ?? 0;
  static DateTime? rowDate(Map r) {
    final m = DateTime.tryParse('${r['casualMissionDate'] ?? r['CasualMissionDate']}');
    return m == null ? null : DateTime(m.year, m.month, m.day);
  }

  /// للمأموريات القديمة اللي اتحفظت على الموبايل من غير Id:
  /// بندوّر في مأموريات يوم [date] على نفس السواق ونفس العربية.
  /// null = الطلب فشل، 0 = مش موجودة في الـ FMS، غير كده = الـ Id بتاعها.
  static Future<int?> matchMissionId(int driverId, int? vehicleId, DateTime date) async {
    final rows = await MissionsRepo.allBetween(date, date);
    if (rows == null) return null;
    final ids = rows
        .where((r) =>
            _pick(r, ['driverId', 'driverID', 'DriverID'])?.toInt() == driverId &&
            (vehicleId == null ||
                _pick(r, ['vehicleId', 'vehicleID', 'VehicleID'])?.toInt() == vehicleId))
        .map((r) => _pick(r, ['id', 'Id', 'ID'])?.toInt() ?? 0)
        .where((id) => id > 0)
        .toList()
      ..sort();
    log('MATCH MISSION driver=$driverId vehicle=$vehicleId day=$date -> $ids');
    return ids.isEmpty ? 0 : ids.last;
  }

  /// الـ FMS نفسه بيبعت لـ SaveCasualMission كل مأموريات اليوم والقطاع (كل واحدة
  /// بالـ Id بتاعها) + الجديدة بـ Id = 0. فبنعمل زيه: بنجيب مأموريات يوم
  /// المأمورية من السيرفر ونضيفها للطلب (ماعدا اللي بنعدّلها بنفس الـ Id).
  /// لو معرفناش نجيبها أو صف ناقص بيانات، بنبعت الطلب زي ما هو.
  static Future<CasualMissionRequest> _withDayRows(CasualMissionRequest request) async {
    if (request.casualMissionJson.isEmpty) return request;
    final ownIds = request.casualMissionJson.map((e) => e.id).where((id) => id > 0).toSet();
    try {
      final rows = await MissionsRepo.sectorDay(request.fromDate, request.businessSectorId);
      final others = <CasualMissionItem>[];
      for (final r in rows) {
        final item = _itemFromRow(r);
        if (item == null) {
          log('DAY ROWS: row ${r['id']} missing fields, keys=${r.keys.toList()} -> sending request alone');
          return request;
        }
        if (!ownIds.contains(item.id)) others.add(item);
      }
      log('DAY ROWS: adding ${others.map((e) => e.id).toList()} to save request');
      return CasualMissionRequest(
        fromDate: request.fromDate,
        toDate: request.toDate,
        businessSectorId: request.businessSectorId,
        casualMissionJson: [...others, ...request.casualMissionJson],
      );
    } catch (e) {
      log('DAY ROWS ERROR: $e -> sending request alone');
      return request;
    }
  }

  static num? _pick(Map r, List<String> keys) {
    for (final k in keys) {
      final v = r[k];
      if (v is num) return v;
      if (v is String && num.tryParse(v) != null) return num.parse(v);
    }
    return null;
  }

  /// صف من Driver/SearchCasualMission -> عنصر في CasualMissionJson (زي الـ FMS).
  static CasualMissionItem? _itemFromRow(Map r) {
    final id = _pick(r, ['id', 'Id', 'ID'])?.toInt();
    final driverId = _pick(r, ['driverId', 'driverID', 'DriverID'])?.toInt();
    final vehicleId = _pick(r, ['vehicleId', 'vehicleID', 'VehicleID'])?.toInt();
    final typeId = _pick(r, ['casualMissionTypeId', 'casualMissionTypeID', 'CasualMissionTypeID'])?.toInt();
    final date = DateTime.tryParse('${r['casualMissionDate'] ?? r['CasualMissionDate']}');
    if (id == null || id <= 0 || driverId == null || vehicleId == null || typeId == null || date == null) {
      return null;
    }
    final days = _pick(r, ['days', 'Days'])?.toInt() ?? 1;
    final value = _pick(r, ['value', 'Value']) ?? 0;
    return CasualMissionItem(
      id: id,
      driverId: driverId,
      businessSectorId: _pick(r, ['businessSectorId', 'businessSectorID', 'BusinessSectorID'])?.toInt(),
      vehicleId: vehicleId,
      casualMissionTypeId: typeId,
      notes: '${r['notes'] ?? r['Notes'] ?? ''}',
      days: days,
      value: value,
      totalValue: _pick(r, ['totalValue', 'TotalValue']) ?? value * days,
      casualMissionDate: date,
    );
  }

  /// المأمورية المفتوحة بتتسجل في الـ FMS بـ Days = 0 وقت البدء، ولما تتقفل
  /// بتتعدّل لعدد الأيام الحقيقي. فـ Days = 0 معناها "لسه متقفلتش".
  static const openDays = 0;

  /// أقصى مدة بنرجع فيها لورا ندوّر على مأمورية لسه مفتوحة.
  static const _lookBack = Duration(days: 60);

  /// بيشوف لو العربية [vehicleId] مشغولة بمأمورية (لأي سواق) يوم [date]:
  ///  - مأمورية بدأت في نفس اليوم، أو
  ///  - مأمورية بدأت قبل كده ولسه متقفلتش (Days = 0)، أو
  ///  - مأمورية اتقفلت بس أيامها لسه مغطية اليوم ده.
  /// مأمورية اتقفلت قبل اليوم ده مابتمنعش. بيرجّع null لو معرفناش نتأكد،
  /// وإلا busy + sameDriver (المأمورية اللي شاغلاها لنفس السواق [driverId]).
  static Future<({bool busy, bool sameDriver, int? missionId, DateTime? since})?> vehicleBusyOn(
      int vehicleId, DateTime date, {int? driverId}) async {
    final day = DateTime(date.year, date.month, date.day);
    final rows = await MissionsRepo.allBetween(day.subtract(_lookBack), day);
    if (rows == null) return null;
    final plate = await _plateOf(vehicleId);
    final busy = rows.where((r) {
      final rid = _pick(r, ['vehicleId', 'vehicleID', 'VehicleID']);
      final sameVehicle = rid != null
          ? rid.toInt() == vehicleId
          : plate != null &&
              _norm('${r['licensePlate'] ?? ''}') == _norm(plate);
      if (!sameVehicle) return false;
      final deleted = r['isDeleted'] ?? r['IsDeleted'];
      if (deleted == true || '$deleted'.toLowerCase() == 'true') return false;
      final m = DateTime.tryParse('${r['casualMissionDate']}');
      if (m == null) return false;
      final start = DateTime(m.year, m.month, m.day);
      final days = (r['days'] as num?)?.toInt() ?? 1;
      if (start == day) return true; // نفس اليوم
      if (days <= openDays) return true; // بدأت قبل كده ولسه متقفلتش
      final lastDay = start.add(Duration(days: days - 1));
      return !day.isAfter(lastDay); // أيامها لسه مغطية اليوم
    }).toList();
    log('VEHICLE BUSY CHECK vehicle=$vehicleId plate=$plate day=$day '
        'rows=${rows.length} conflicts=${busy.map((r) => '${r['id']}:${r['casualMissionDate']}:days=${r['days']}').toList()}');
    final sameDriver = driverId != null &&
        busy.any((r) => _pick(r, ['driverId', 'driverID', 'DriverID'])?.toInt() == driverId);
    final first = busy.firstOrNull;
    return (
      busy: busy.isNotEmpty,
      sameDriver: sameDriver,
      missionId: first == null ? null : _pick(first, ['id', 'Id', 'ID'])?.toInt(),
      since: first == null ? null : DateTime.tryParse('${first['casualMissionDate']}'),
    );
  }

  static String _norm(String s) => s.replaceAll(RegExp(r'\s+'), '');

  static Future<String?> _plateOf(int vehicleId) async {
    final lists = await VehiclePlatesRepo.getLists();
    return [...lists.tipper, ...lists.flatbed]
        .where((v) => v.id == vehicleId)
        .firstOrNull
        ?.plate;
  }

  /// الـ id بتاع المأمورية اللي السواق سجّلها في [date] (من Driver/SearchCasualMission)،
  /// عشان لما يقفلها نعدّل نفس المأمورية بدل ما نعمل واحدة جديدة.
  static Future<int?> findMissionId(DateTime date, {int? notId}) async {
    final employeeNo = SharedPref.getUser()?.userName ?? '';
    if (employeeNo.isEmpty) return null;
    final day = DateTime(date.year, date.month, date.day);
    final rows = await MissionsRepo.get(employeeNo, day, day);
    final ids = (rows ?? [])
        .where((r) => r.date != null && DateTime(r.date!.year, r.date!.month, r.date!.day) == day)
        .map((r) => r.id)
        .where((id) => id > 0 && id != notId)
        .toList()
      ..sort();
    log('FIND MISSION ID employee=$employeeNo day=$day ids=$ids');
    return ids.isEmpty ? null : ids.last; // الأحدث
  }
}
