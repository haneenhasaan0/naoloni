import 'dart:convert';
import 'dart:developer';

import 'package:dio/dio.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/home/data/repo/driver_vehicle_repo.dart';
import 'package:qr_code/features/vehicles/data/repo/vehicle_mission_repo.dart';

/// رحلة العربية الشغالة دلوقتي في الـ FMS (من Trip/Search).
typedef CurrentTrip = ({
  int tripId,
  String tripName,
  String status, // مثلًا "Begin Of Trip"
  String statusAr, // مثلًا "بداية رحلة"
  DateTime? startDate,
});

class VehicleTripRepo {
  /// بندوّر على رحلات العربية في آخر [_lookBack] (الرحلة ممكن تكون بادئة من كام يوم).
  static const _lookBack = Duration(days: 7);

  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// الرحلة خلصت؟ (End Of Trip / Completed ... أو ليها endDate)
  static bool _finished(Map r) {
    final s = '${r['tripStatus'] ?? ''}'.toLowerCase();
    return r['endDate'] != null || s.contains('end of') || s.contains('complete');
  }

  /// "Begin Of Trip" (Trip/Search) أو "Begining Of Trip" (قايمة العربيات).
  static bool isBegin(String status) => status.toLowerCase().contains('begin');

  static String _logStatusId(Map l) =>
      '${l['TripStatusID'] ?? l['tripStatusID'] ?? l['tripStatusId']}';

  /// الرحلة عليها "بداية رحلة"؟ الـ FMS بيرجّع tripStatus = "Begin Of Trip".
  static bool _hasBegin(Map? trip) => isBegin('${trip?['tripStatus'] ?? ''}');

  /// الحالة (إنجليزي، عربي) للعرض: من Trip/SearchById، وإلا من [en]/[ar].
  static (String, String) _statusOf(Map? detail, String en, String ar) {
    final s = '${detail?['tripStatus'] ?? ''}'.trim();
    return (
      s.isNotEmpty ? s : en,
      '${detail?['tripStatusAr'] ?? ''}'.trim().isNotEmpty ? '${detail!['tripStatusAr']}' : ar,
    );
  }

  /// آخر رحلة الأبلكيشن عملها للعربية (عشان نلاقيها حتى لو Trip/Search لسه ما بيّنهاش).
  static String _openKey(int vehicleId) => 'trip_open_$vehicleId';

  /// الرحلة الشغالة للعربية [vehicleId] من قايمة الرحلات (Trip/Search)، ولو مش
  /// ظاهرة هناك، آخر رحلة الأبلكيشن عملها للعربية (Trip/SearchById).
  /// بترجّع (found: false) لو مفيش رحلة شغالة، و null لو الطلب فشل.
  static Future<({bool found, CurrentTrip? trip})?> currentTrip(int vehicleId) async {
    final search = await _fromTripSearch(vehicleId);
    if (search?.found == true) return search;
    final saved = int.tryParse(SharedPref.getString(_openKey(vehicleId)) ?? '');
    if (saved != null) {
      final d = await byId(saved);
      if (d != null && d['isDeleted'] != true && !_finished(d)) {
        log('VEHICLE TRIP vehicle=$vehicleId from saved trip $saved');
        return (found: true, trip: _toTrip(d, '', ''));
      }
    }
    return search;
  }

  /// أوقات الـ FMS متخزّنة UTC، وساعات بتيجي من غير Z (مثلًا 2026-12-07T09:57:02)،
  /// فبنعتبرها UTC ونحوّلها لتوقيت الموبايل. من غيرها الوقت بيبان بدري ساعتين.
  static DateTime? _fmsTime(dynamic v) {
    final s = v?.toString().trim() ?? '';
    if (s.isEmpty || s == 'null') return null;
    final hasZone = s.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(s);
    return DateTime.tryParse(hasZone ? s : '${s}Z')?.toLocal();
  }

  static CurrentTrip _toTrip(Map d, String en, String ar) {
    final (s, sAr) = _statusOf(d, en, ar);
    return (
      tripId: (d['tripId'] as num?)?.toInt() ?? 0,
      tripName: '${d['tripName'] ?? ''}',
      status: s,
      statusAr: sAr,
      startDate: _fmsTime(d['startDate'] ?? d['createdAt']),
    );
  }

  static Future<({bool found, CurrentTrip? trip})?> _fromTripSearch(int vehicleId) async {
    try {
      final now = DateTime.now();
      final res = await ApiProvider.get(
        endPoint: ApiConstants.tripDetails,
        queryParam: {
          'StartDate_Search': _fmt(now.subtract(_lookBack)),
          // بكره: الفلتر بالتاريخ بس (منتصف الليل)، فلو بعتنا النهارده
          // الرحلات اللي اتعملت النهارده مش بتظهر.
          'EndDate_Search': _fmt(now.add(const Duration(days: 1))),
          'BusinessSectorId_Search': 0,
          'ProjectId_Search': 0,
          'MissionHeaderId_Search': 0,
          'VehicleId_Search': vehicleId,
          'lang': 'en',
        },
        header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
      );
      final rows = (res.data['data'] as List? ?? []).cast<Map>();
      final open = rows.where((r) {
        final vid = r['vehicleId'];
        final same = vid is num ? vid.toInt() == vehicleId : true;
        return same && r['isDeleted'] != true && !_finished(r);
      }).toList()
        ..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
      log('VEHICLE TRIP vehicle=$vehicleId rows=${rows.length} open=${open.map((r) => '${r['tripId']}:${r['tripStatus']}').toList()}');
      final candidate = open.firstOrNull;
      if (candidate == null) return (found: false, trip: null);
      // نتأكد من حالة الرحلة من Trip/SearchById (نفس شاشة الرحلة في الـ FMS)
      final id = (candidate['tripId'] as num?)?.toInt();
      final detail = id == null ? null : await byId(id);
      final r = detail ?? candidate;
      if (detail != null && (detail['isDeleted'] == true || _finished(detail))) {
        log('VEHICLE TRIP $id finished/deleted per SearchById');
        return (found: false, trip: null);
      }
      return (
        found: true,
        trip: _toTrip(
            r, '${candidate['tripStatus'] ?? ''}', '${candidate['tripStatusAr'] ?? ''}'),
      );
    } catch (e) {
      log('VEHICLE TRIP ERROR vehicle=$vehicleId: $e');
      return null;
    }
  }

  static int? _int(dynamic v) {
    final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    return (n == null || n <= 0) ? null : n;
  }

  /// بيبدأ رحلة في الـ FMS على العربية المربوطة بالسواق: Trip/Add بمشروع العربية
  /// (MissionProjectId) والعربية والسواق والتريلا.
  /// وبعدها بنسجّل حالة "بداية رحلة" (Trip/Edit).
  /// بترجّع null لو نجح، أو رسالة الخطأ بالعربي.
  static Future<String?> startTrip(int vehicleId, {String? plate}) async {
    final originalVehicleId = vehicleId;
    final headers = {
      'Authorization': 'Bearer ${SharedPref.getToken()}',
      'Accept': 'application/json',
    };
    try {
      // 0) العربية المربوطة بالسواق اللي عامل لوجين (Driver/SearchByEmployeeNo):
      // الرحلة بتتعمل على عربيته هو، ومعاها الـ driverId بتاعه.
      final code = SharedPref.getUser()?.userName.trim() ?? '';
      int? driverId;
      if (code.isNotEmpty) {
        final linked = await DriverVehicleRepo.getLinkedVehicle(code);
        if (linked == null) return 'إنت مش مربوط بعربية على النظام';
        if (linked.id != null) vehicleId = linked.id!;
        plate = linked.plate ?? plate;
        driverId = await DriverVehicleRepo.getDriverId(code);
      }
      log('START TRIP driver code=$code driverId=$driverId vehicle=$vehicleId plate=$plate');

      // لو العربية عليها رحلة مفتوحة ما نعملش واحدة تانية.
      final open = await currentTrip(vehicleId);
      if (open?.found == true) {
        log('START TRIP blocked: open trip ${open!.trip?.tripId} ${open.trip?.tripName}');
        final name = open.trip?.tripName ?? '';
        return 'العربية عليها رحلة مفتوحة بالفعل${name.isEmpty ? '' : ' ($name)'}';
      }

      // 1) المشروع اللي العربية معمولها assign عليه، ومعاه السواق والتريلا
      // (PMRequest/GetMissionByVehicleId، نفس اللي RFR بيستخدمه).
      final mission = await VehicleMissionRepo.getByVehicleId(vehicleId);
      final projectId = mission?.projectId;
      driverId = mission?.driverId ?? driverId;
      final trailerId = mission?.trailerId;
      final mpId = mission?.missionProjectId;
      log('START TRIP vehicle project: projectId=$projectId missionProjectId=$mpId '
          'driverId=$driverId trailerId=$trailerId');
      if (projectId == null) return 'العربية مش متسجّلة على مشروع على النظام';
      if (driverId == null) return 'مش لاقيين السواق على النظام';

      // 2) الـ MissionProjects بتاعة المشروع (MissionProject/Search). PMRequest بيرجّع
      // missionProjectId = null، والسيرفر بيتجاهل ProjectIdSearch وبيرجّع كل الصفوف،
      // فبنفلتر هنا: نفس المشروع، مش ممسوح، وشغّال النهارده. الأحدث الأول.
      final candidates = <int>[?mpId];
      if (mpId == null) {
        final pRes = await ApiProvider.get(
          endPoint: ApiConstants.missionProjectSearch,
          queryParam: {'ProjectIdSearch': projectId},
          header: headers,
        );
        final pRaw = pRes.data is Map ? pRes.data['data'] : pRes.data;
        final now = DateTime.now();
        bool active(Map p) {
          final s = DateTime.tryParse('${p['startDateTime']}');
          final e = DateTime.tryParse('${p['endDateTime']}');
          return (s == null || !now.isBefore(s)) && (e == null || !now.isAfter(e));
        }

        final mps = (pRaw is List ? pRaw : const [])
            .whereType<Map>()
            .where((p) => _int(p['projectId']) == projectId && p['isDeleted'] != true && active(p))
            .map((p) => _int(p['id']))
            .whereType<int>()
            .toList()
          ..sort((a, b) => b.compareTo(a));
        candidates.addAll(mps.take(10));
        log('START TRIP missionProjects project=$projectId '
            'all=${pRaw is List ? pRaw.length : pRaw} candidates=$candidates');
      }
      if (candidates.isEmpty) return 'مفيش مأمورية شغّالة على مشروع العربية على النظام';

      // 3) صف العربية: Trip/GetMissionProjectAssignments?MissionProjectIdSearch=
      // زي صفحة Trip في الـ FMS: الفلتر ده لوحده. بنجرّب كل MissionProject لحد ما
      // نلاقي العربية. الـ id بتاع الصف هو MissionProjectAssignmentId اللي Trip/Add محتاجه.
      // (من غير MissionProjectIdSearch السيرفر بيقع بـ "Nullable object must have a value".)
      final key = plate?.trim().toLowerCase();
      bool sameVehicle(Map r) {
        if (r['isDeleted'] == true) return false;
        final vid = _int(r['vehicleId'] ?? r['vehicleID'] ?? r['VehicleId']);
        if (vid != null) return vid == vehicleId;
        return key != null && '${r['vehiclePlateNumber'] ?? ''}'.trim().toLowerCase() == key;
      }

      Map? row;
      for (final id in candidates) {
        final aRes = await ApiProvider.get(
          endPoint: ApiConstants.missionProjectAssignments,
          queryParam: {'MissionProjectIdSearch': id},
          header: headers,
        );
        final raw = aRes.data is Map ? aRes.data['data'] : aRes.data;
        final rows = (raw is List ? raw : const []).whereType<Map>().toList();
        final mine = rows.where(sameVehicle).toList()
          ..sort((a, b) => (_int(b['id']) ?? 0).compareTo(_int(a['id']) ?? 0)); // الأحدث الأول
        log('START TRIP assignments missionProject=$id rows=${rows.length} vehicleRows=${mine.length}');
        if (mine.isNotEmpty) {
          row = mine.first;
          break;
        }
      }
      final assignmentId = row == null ? null : _int(row['id'] ?? row['Id']);
      final missionProjectId =
          row == null ? null : _int(row['missionProjectId'] ?? row['MissionProjectId']);
      log('START TRIP assignment=$assignmentId missionProjectId=$missionProjectId row=$row');
      if (assignmentId == null) return 'العربية مش متسجّلة في مشروعها على النظام';

      // 3) Trip/Add: الـ 6 خانات زي Swagger، والأساس MissionProjectAssignmentId
      final res = await ApiProvider.post(
        endPoint: ApiConstants.tripAdd,
        data: FormData.fromMap({
          'MissionProjectAssignmentId': assignmentId,
          'MissionProjectId': missionProjectId ?? 0,
          'VehicleId': vehicleId,
          'EquipmentId': 0,
          'DriverId': driverId,
          'TrailerId': trailerId ?? 0,
        }),
        header: headers,
      );
      log('START TRIP add assignment=$assignmentId missionProject=$missionProjectId '
          'vehicle=$vehicleId driver=$driverId trailer=$trailerId -> ${res.data}');
      final body = res.data;
      final added = body is Map && body['data'] is List ? body['data'] as List : const [];
      if (added.isEmpty) {
        final err = body is Map ? '${body['error'] ?? body['message'] ?? ''}' : '';
        return _errorText(err);
      }

      // 4) حالة الرحلة "بداية رحلة" (Begin Of Trip) زي ما الـ FMS بيعملها.
      final tripId = _int(added.first is Map ? (added.first as Map)['tripId'] : null);
      if (tripId == null) return 'الرحلة اتعملت بس مقدرناش نسجّل "بداية رحلة"';
      // نفتكر الرحلة عشان الكارت يلاقيها على طول، والوصول اتستهلك
      for (final v in {vehicleId, originalVehicleId}) {
        await SharedPref.setString(_openKey(v), '$tripId');
        await _clearArrival(v);
      }
      final begin = await _markBegin(tripId, code, headers);
      if (begin != null) return begin;
      // عمل الرحلة بيمسح ARRIVE من صف العربية في الـ Tipper، فبنعلّمها تاني
      // (السواق كان داس "وصلت مكان التحميل" قبلها).
      final arrive = await markArrived(vehicleId, remember: false);
      if (arrive != null) log('START TRIP re-arrive failed vehicle=$vehicleId: $arrive');
      return null;
    } on DioException catch (e) {
      final body = e.response?.data;
      var err = '';
      if (body is Map) {
        final inner = body['error'];
        err = inner is Map ? '${inner['error'] ?? ''}' : '${inner ?? body['message'] ?? ''}';
      }
      final req = e.requestOptions;
      log('START TRIP ERROR vehicle=$vehicleId ${req.method} ${req.path} '
          'query=${req.queryParameters}: ${e.response?.statusCode} $body');
      return _errorText(err);
    } catch (e) {
      log('START TRIP ERROR vehicle=$vehicleId: $e');
      return 'مقدرناش نبدأ الرحلة، جرّب تاني';
    }
  }

  static String _errorText(String err) {
    // قاعدة في الـ backend، ومعناها بالظبط مش واضح (بتطلع حتى لو مفيش رحلة مفتوحة).
    if (err.contains('MoreThanTwo')) {
      return 'النظام رافض رحلة جديدة للعربية دي دلوقتي';
    }
    if (err.trim().isEmpty || err == 'null') return 'مقدرناش نبدأ الرحلة، جرّب تاني';
    return 'النظام رفض بدء الرحلة: $err';
  }

  /// تفاصيل رحلة برقمها من Trip/SearchById. null لو الطلب فشل أو مالقاهاش.
  // ───────────── الوصول لمكان التحميل (شاشة الـ Tipper في الـ FMS) ─────────────

  /// شكل صف العربية اللي شاشة الـ Tipper بتبعته لـ Tippers/SaveTipper، بالقيم الفاضية.
  /// الصف فيه مشروعين (1 و 2)، ولكل مشروع Arrive/Begin/TripID بتوعه.
  static const Map<String, Object?> _tipperTemplate = {
    'VehicleID': 0,
    'ProjectName': '', 'SalesOrderId': '', 'ProjectIDStr': '',
    'ProjectName2': '', 'ProjectIDStr2': '',
    'VehiclePlateNumber': '', 'TrailerPlateNumber': '',
    'DriverName': '', 'Driver2Name': '', 'CustodyNo': '',
    'RepTripStatusId1': null, 'RepTripStatusId2': null,
    'TripStatus1': '', 'TripStatus2': '',
    'RepLocation1': '', 'RepLocation2': '',
    'TripID1': 0, 'TripID2': 0,
    'Begin1': false, 'Begin2': false,
    'Arrive1': false, 'Arrive2': false,
    'StartOffTime1': null, 'EndOffTime1': null,
    'StartOffTime2': null, 'EndOffTime2': null,
    'OffId1': null, 'OffId2': null, 'OffReasonTypeId': null,
    'EndTripTime1': '', 'EndTripTime2': '',
    'Qty1': '', 'Qty2': '',
    'StartTripTime1': false, 'StartTripTime2': false,
    'Octan1': '', 'Octan2': '',
  };

  /// قيمة [key] من صف السيرفر من غير ما يفرق الـ case (vehicleID / VehicleID).
  static Object? _field(Map row, String key) {
    final k = key.toLowerCase();
    for (final e in row.entries) {
      if ('${e.key}'.toLowerCase() == k) return e.value;
    }
    return null;
  }

  /// صف العربية في شاشة الـ Tipper النهارده (Tippers/SearchTripTipper).
  static Future<Map?> _tipperRow(int vehicleId) async {
    final res = await ApiProvider.get(
      endPoint: ApiConstants.searchTripTipper,
      queryParam: {'TripDate': _fmt(DateTime.now())},
      header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
    );
    final rows = (res.data is Map ? res.data['data'] : null) as List? ?? [];
    final row = rows
        .whereType<Map>()
        .where((r) => _int(_field(r, 'VehicleID')) == vehicleId)
        .firstOrNull;
    log('TIPPER row vehicle=$vehicleId found=${row != null} row=$row');
    return row;
  }

  /// اسم مشروع العربية بالكود (مثلًا "Proj-0132: LAFARGE_CLINKER_TRANS") من
  /// MissionProject/Search. بنحفظه عشان الطلب ده تقيل.
  static final _projectNames = <int, String>{};
  static Future<String?> _projectName(int projectId) async {
    final cached = _projectNames[projectId];
    if (cached != null) return cached;
    final res = await ApiProvider.get(
      endPoint: ApiConstants.missionProjectSearch,
      queryParam: {'ProjectIdSearch': projectId},
      header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
    );
    final list = (res.data is Map ? res.data['data'] : null) as List? ?? [];
    final name = list
        .whereType<Map>()
        .where((p) => _int(p['projectId']) == projectId)
        .map((p) => '${p['projectNameEn'] ?? ''}'.trim())
        .firstWhere((n) => n.isNotEmpty, orElse: () => '');
    if (name.isEmpty) return null;
    return _projectNames[projectId] = name;
  }

  /// الخانة (1 ولا 2) اللي هنسجّل فيها الوصول: اللي فيها مشروع العربية، وإلا
  /// الافتراضي 2 (ProjectName2 = المشروع اللي العربية متسجّلة عليه، زي الـ FMS).
  static int _tipperSlot(Map row, String? projectName) {
    String text(String k) => '${_field(row, k) ?? ''}'.trim().toLowerCase();
    final code = (projectName ?? '').split(':').first.trim().toLowerCase();
    if (code.isNotEmpty) {
      for (final s in [1, 2]) {
        final suffix = s == 1 ? '' : '2';
        if (text('ProjectIDStr$suffix') == code ||
            text('ProjectName$suffix').startsWith(code)) {
          return s;
        }
      }
    }
    return 2;
  }

  /// تعيين العربية في صف الـ Tipper (vehicleAssignJson): المشروع والتريلا والسواقين.
  /// بنختار اللي على مشروع العربية [projectId]، وإلا أول واحد.
  static Map? _assignment(Map row, int? projectId) {
    final raw = _field(row, 'vehicleAssignJson');
    List list = const [];
    if (raw is String && raw.trim().isNotEmpty) {
      final d = jsonDecode(raw);
      if (d is List) list = d;
    } else if (raw is List) {
      list = raw;
    }
    final maps = list.whereType<Map>().toList();
    return maps.where((a) => _int(a['ProjectId']) == projectId).firstOrNull ??
        maps.firstOrNull;
  }

  /// "وصلت مكان التحميل" للرحلة الجاية: بيتحفظ على الموبايل بعد ما SaveTipper ينجح،
  /// وبيتمسح أول ما الرحلة تبدأ. كده لما الرحلة تخلص أو تتمسح من الـ FMS الكارت
  /// يرجع لـ "وصلت مكان التحميل".
  static String _arriveKey(int vehicleId) => 'trip_arrive_$vehicleId';

  static Future<void> clearArrival(int vehicleId) => _clearArrival(vehicleId);

  static Future<void> _clearArrival(int vehicleId) =>
      SharedPref.setString(_arriveKey(vehicleId), '');

  /// العربية متعلّم عليها ARRIVE في شاشة الـ Tipper؟ الـ FMS هو المرجع: لو حد علّمها
  /// أو شالها من الـ FMS بإيده، الأبلكيشن بيمشي وراه. صف SearchTripTipper مفيهوش
  /// Arrive1/2، فبندوّر في تعيين العربية على مشروعها (vehicleAssignJson)
  /// وفي vehicleTripJson. لو مفيش ولا واحدة، بنرجع للي متسجّل على الموبايل.
  static Future<({bool arrived, String? error})?> arrivalState(int vehicleId) async {
    try {
      final local = SharedPref.getString(_arriveKey(vehicleId)) == '1';
      final row = await _tipperRow(vehicleId);
      if (row == null) return (arrived: local, error: null);
      final projectId = (await VehicleMissionRepo.getByVehicleId(vehicleId))?.projectId;
      final a = _assignment(row, projectId);
      final name = '${a?['ProjectNameEn'] ?? ''}';
      final slot = _tipperSlot(row, name.isEmpty ? null : name);

      bool? flag(Map? m, List<String> keys) {
        if (m == null) return null;
        for (final k in keys) {
          final v = _field(m, k);
          if (v != null) return v == true || '$v'.toLowerCase() == 'true' || '$v' == '1';
        }
        return null;
      }

      // vehicleTripJson: صفوف الرحلات/المشاريع للعربية النهارده
      Map? tripRow;
      final rawTrips = _field(row, 'vehicleTripJson');
      if (rawTrips is String && rawTrips.trim().isNotEmpty) {
        final d = jsonDecode(rawTrips);
        if (d is List) {
          final maps = d.whereType<Map>().toList();
          tripRow = maps.where((t) => _int(_field(t, 'ProjectId')) == projectId).firstOrNull ??
              maps.lastOrNull;
        }
      }

      // IsCome مش هو ARRIVE (بيبقى true على طول، فكان بيخفي زرار "وصلت مكان التحميل")
      final fromFms = flag(row, ['Arrive$slot']) ??
          flag(a, ['Arrive$slot', 'Arrive', 'IsArrive']) ??
          flag(tripRow, ['Arrive$slot', 'Arrive', 'IsArrive']);
      log('TIPPER arrival vehicle=$vehicleId slot=$slot fms=$fromFms local=$local '
          'assign=$a trip=$tripRow');
      if (fromFms == null) return (arrived: local, error: null);
      // نخلّي الموبايل ماشي مع الـ FMS
      await SharedPref.setString(_arriveKey(vehicleId), fromFms ? '1' : '');
      return (arrived: fromFms, error: null);
    } catch (e) {
      log('TRIP arrival state ERROR vehicle=$vehicleId: $e');
      return null;
    }
  }

  /// "وصلت مكان التحميل": بيعلّم Arrive1 أو Arrive2 (حسب مشروع العربية) في صف
  /// الـ Tipper بـ Tippers/SaveTipper، زي شاشة الـ Tipper في الـ FMS. بنبعت باقي
  /// الصف زي ما السيرفر رجّعه عشان ما نمسحش حاجة. null لو نجح، أو رسالة.
  /// [remember] = false: بنعيد التعليم بعد "بداية رحلة" من غير ما نحفظ الوصول
  /// على الموبايل (الرحلة بدأت خلاص).
  static Future<String?> markArrived(int vehicleId, {bool remember = true}) async {
    try {
      final row = await _tipperRow(vehicleId);
      if (row == null) return 'العربية مش موجودة في شاشة القلّاب النهارده';
      final projectId = (await VehicleMissionRepo.getByVehicleId(vehicleId))?.projectId;
      final a = _assignment(row, projectId);
      // المشروع من تعيين العربية في الـ Tipper، ولو مش موجود من MissionProject/Search
      final pid = projectId ?? _int(a?['ProjectId']);
      if (pid == null) return 'العربية مش متسجّلة على مشروع على النظام';
      String? s(Object? v) {
        final t = '${v ?? ''}'.trim();
        return t.isEmpty || t == 'null' ? null : t;
      }

      // الـ FMS بيبعت الاسم بالكود: "Proj-0132: LAFARGE_CLINKER_TRANS"
      final idStr = s(a?['ProjectIDStr']);
      final nameEn = s(a?['ProjectNameEn']);
      final name = nameEn == null
          ? await _projectName(pid)
          : (idStr == null || nameEn.startsWith(idStr))
              ? nameEn
              : '$idStr: $nameEn';
      final slot = _tipperSlot(row, name);
      log('TIPPER arrive vehicle=$vehicleId project=$pid name=$name slot=$slot');
      // نفس اللي شاشة الـ Tipper بتبعته بالظبط: القالب الفاضي + بيانات العربية
      // + Arrive للمشروع بتاعها (Begin/TripID بيتبعتوا false/0 زي الـ FMS).
      final json = Map<String, Object?>.of(_tipperTemplate)
        ..['VehicleID'] = vehicleId
        ..['Arrive$slot'] = true;
      // بيانات العربية زي ما شاشة الـ Tipper بتبعتها (من الصف وتعيينه)
      void fill(String key, String? value) {
        if (value != null && '${json[key] ?? ''}'.trim().isEmpty) json[key] = value;
      }

      final suffix = slot == 1 ? '' : '2';
      fill('ProjectName$suffix', name);
      fill('ProjectIDStr$suffix', idStr ?? name?.split(':').first.trim());
      fill('VehiclePlateNumber', s(_field(row, 'licensePlate')));
      fill('TrailerPlateNumber', s(a?['TrailerPlateNumber']));
      fill('DriverName', s(a?['DriverName']));
      fill('Driver2Name', s(a?['DriverName2']));
      final body = jsonEncode([json]);
      final res = await ApiProvider.post(
        endPoint: ApiConstants.saveTipper,
        data: FormData.fromMap({'TipperJson': body}),
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      log('TIPPER arrive save $body -> ${res.statusCode} ${res.data}');

      final ok = res.statusCode == 200 &&
          res.data is Map &&
          '${(res.data as Map)['message']}'.toLowerCase() == 'success';
      if (!ok) return 'مقدرناش نسجّل الوصول على النظام، جرّب تاني';
      // SearchTripTipper مش بيرجّع Arrive، فبنحفظ الوصول على الموبايل
      if (remember) await SharedPref.setString(_arriveKey(vehicleId), '1');
      return null;
    } on DioException catch (e) {
      log('TIPPER arrive ERROR vehicle=$vehicleId: ${e.response?.statusCode} ${e.response?.data}');
      return 'مقدرناش نسجّل الوصول على النظام، جرّب تاني';
    } catch (e) {
      log('TIPPER arrive ERROR vehicle=$vehicleId: $e');
      return 'مقدرناش نسجّل الوصول على النظام، جرّب تاني';
    }
  }

  /// يسجّل "بداية رحلة" على رحلة موجودة (لو اتعملت والحالة ما اتسجّلتش).
  static Future<String?> markBegin(int tripId) => _markBegin(
        tripId,
        SharedPref.getUser()?.userName.trim() ?? '',
        {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );

  /// سعر العهدة اللي بيتسجّل مع "بداية رحلة".
  static const _custodyPrice = 5000;

  /// وقت بصيغة الـ FMS: UTC وآخره Z (زي 2026-12-07T10:56:20.342Z).
  static String _utcZ(DateTime t) => '${t.toUtc().toIso8601String().substring(0, 23)}Z';

  /// بيسجّل "بداية رحلة" على الرحلة [tripId] بـ Trip/Edit، بنفس اللي شاشة الرحلة
  /// في الـ FMS بتبعته بالظبط:
  /// TripStatusLogJson = [{Id:0, TripStatusId:0, TripStatusName:"BeginTrip", LogTime:"...Z", ...}]
  /// والسيرفر بيعرف البداية من TripStatusName = "BeginTrip" (الـ id بتاعها 0).
  /// بترجّع null لو نجح، أو رسالة.
  static Future<String?> _markBegin(
    int tripId,
    String user,
    Map<String, String> headers,
  ) async {
    const partial = 'الرحلة اتعملت بس مقدرناش نسجّل "بداية رحلة"، جرّب من النظام';
    try {
      final trip = await byId(tripId);
      if (trip == null) return partial;
      if (_hasBegin(trip)) {
        log('START TRIP begin already logged trip=$tripId');
        return null;
      }

      List<Map> decode(dynamic v) {
        if (v is! String || v.trim().isEmpty) return [];
        final d = jsonDecode(v);
        return d is List ? d.whereType<Map>().toList() : [];
      }

      final now = DateTime.now();
      // سطور الحالة اللي موجودة (لو فيه) بصيغة الـ FMS، ومن غير سطور 0 قديمة
      // اتبعتت غلط من الأبلكيشن قبل كده (هنبعت BeginTrip من جديد).
      final logs = <Map<String, dynamic>>[
        for (final l in decode(trip['tripStatusLogJson']))
          if (_logStatusId(l) != '0' && l['IsDeleted'] != true)
            {
              'Id': l['TripStatusLogID'] ?? l['Id'] ?? 0,
              'TripStatusId': _int(_logStatusId(l)) ?? 0,
              'TripStatusName': '',
              // الـ FMS بيخزّنها بتوقيت مصر من غير Z
              'LogTime': _utcZ(DateTime.tryParse('${l['LogTime']}') ?? now),
              'Odometer': l['Odometer'] ?? 0,
              'Weight': l['Weight'] ?? 0,
              'WayBill': l['WayBill'] ?? '',
              'IsWeight': false,
              'IsWayBill': false,
              'FromWeight': 0,
              'ToWeight': 0,
            },
      ];
      logs.insert(0, {
        'Id': 0,
        'TripStatusId': 0,
        'TripStatusName': 'BeginTrip',
        // دقيقة لورا عشان الـ FMS بيرفض وقت في المستقبل
        'LogTime': _utcZ(now.subtract(const Duration(minutes: 1))),
        'Odometer': 0,
        'Weight': 0,
        'WayBill': '',
        'IsWeight': false,
        'IsWayBill': false,
        'FromWeight': 0,
        'ToWeight': 0,
      });

      // التكاليف: لو الرحلة لسه مفيهاش، نبعت بنود المشروع بصفر زي الـ FMS
      // (السيرفر بيقع بـ "Value cannot be null (Parameter 'json')" لو ناقصة).
      final costLog = trip['tripCostLogJson'];
      final String costJson;
      if (costLog is String && costLog.trim().isNotEmpty && costLog.trim() != '[]') {
        costJson = costLog;
      } else {
        costJson = jsonEncode([
          for (final c in decode(trip['projectGroupSettingTripCostJson']))
            if (c['IsDeleted'] != true)
              {
                'Id': c['Id'],
                'TripCostId': c['TripCostId'],
                'Cost': 0,
                'EntryTime': _utcZ(now),
                'ReceiptNumber': '',
                'Description': '',
              },
        ]);
      }

      final res = await ApiProvider.put(
        endPoint: ApiConstants.tripEdit,
        data: FormData.fromMap({
          'TripId': tripId,
          'IsDeleted': false,
          'CustodyPrice': _custodyPrice, // دايمًا 5000
          'CustodyPaymentMethodId': trip['custodyPaymentMethodId'] ?? 1, // 1 = Cash
          if (trip['custodyPaymentMethodReceiptNo'] != null)
            'CustodyPaymentMethodReceiptNo': trip['custodyPaymentMethodReceiptNo'],
          'IsCome': trip['isCome'] ?? true,
          'TripStatusLogJson': jsonEncode(logs),
          'TripCostLogJson': costJson,
        }),
        header: headers,
      );
      log('START TRIP begin trip=$tripId -> ${res.statusCode} ${res.data}');
      // نتأكد إن الحالة بقت "Begin Of Trip"
      final after = await byId(tripId);
      if (_hasBegin(after)) return null;
      log('START TRIP begin NOT applied trip=$tripId status=${after?['tripStatus']} '
          'logs=${after?['tripStatusLogJson']}');
      return partial;
    } on DioException catch (e) {
      log('START TRIP begin ERROR trip=$tripId: ${e.response?.statusCode} ${e.response?.data}');
      return partial;
    } catch (e) {
      log('START TRIP begin ERROR trip=$tripId: $e');
      return partial;
    }
  }


  static Future<Map?> byId(int tripId) async {
    try {
      final res = await ApiProvider.get(
        endPoint: ApiConstants.tripById,
        queryParam: {'IsDeleted': false, 'Id_Search': tripId},
        header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
      );
      final row = (res.data['data'] as List? ?? []).cast<Map>().firstOrNull;
      log('TRIP BY ID $tripId status=${row?['tripStatus']} start=${row?['startDate']} end=${row?['endDate']}');
      return row;
    } catch (e) {
      log('TRIP BY ID $tripId ERROR: $e');
      return null;
    }
  }
}
