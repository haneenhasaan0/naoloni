import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:qr_code/core/services/api_provider/api_constants.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/casual_mission/data/repo/get_vehicle_list_repo.dart';

/// أنواع المرفقات (من Driver/GetDropdownData -> attactmentType): رخصة / بطاقة.
typedef AttachmentTypeIds = ({int? licenseId, int? idCardId});

/// مرفق موجود للسواق (من driverAttachementJson).
typedef DriverAttachment = ({int id, int typeId, String url});

class DriverAttachmentRepo {
  /// بنجيب أنواع المرفقات من السيرفر وبنختار نوع الرخصة ونوع البطاقة من اسمهم.
  static Future<AttachmentTypeIds> getTypeIds() async {
    try {
      final res = await GetVehicleListRepo.getVehicleList();
      final types = res?.data.firstOrNull?.attactmentType ?? [];
      debugPrint('ATTACHMENT TYPES = ${types.map((t) => "${t.id}:${t.name}").toList()}');
      final licenseRe = RegExp(r'licen|رخص', caseSensitive: false);
      final idRe = RegExp(r'national|card|\bid\b|بطاق|هوي|قومي', caseSensitive: false);
      final license = types.where((t) => licenseRe.hasMatch(t.name)).firstOrNull?.id;
      final idCard = types
          .where((t) => t.id != license && idRe.hasMatch(t.name))
          .firstOrNull
          ?.id;
      return (licenseId: license, idCardId: idCard);
    } catch (e) {
      debugPrint('ATTACHMENT TYPES ERROR: $e');
      return (licenseId: null, idCardId: null);
    }
  }

  /// مسار الملف من عنصر المرفق. الصور اسمها uploadImagepath، والـ PDF ممكن
  /// السيرفر يحفظه تحت اسم حقل تاني، فلو مفيش بندوّر على أي قيمة شكلها مسار ملف.
  static String? _pathOf(Map a) {
    for (final k in const [
      'uploadimagepath',
      'uploadfilepath',
      'uploadpdfpath',
      'filepath',
      'path',
    ]) {
      final v = a[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    final re = RegExp(r'\.(pdf|jpe?g|png|webp)$', caseSensitive: false);
    for (final v in a.values) {
      if (v is String && re.hasMatch(v.trim())) return v.trim();
    }
    return null;
  }

  /// المرفقات الحالية للسواق من driverAttachementJson:
  /// [{id, uploadTypeId, uploadImagepath}] وبنبني رابط الصورة من عنوان السيرفر.
  static List<DriverAttachment> parse(String? json) {
    debugPrint('ATTACHMENT JSON = '
        '${json != null && json.length > 900 ? json.substring(0, 900) : json}');
    if (json == null || json.trim().isEmpty) return [];
    try {
      final host = Uri.parse(ApiConstants.baseUrl).origin;
      final list = jsonDecode(json) as List;
      final out = <DriverAttachment>[];
      for (final raw in list.whereType<Map>()) {
        // السيرفر بيرجّع المفاتيح بحرف كبير (Id, UploadImagePath, UploadTypeId):
        // بنحوّلها كلها lowercase عشان المقارنة متبقاش حساسة لحالة الحروف.
        final a = {
          for (final e in raw.entries) '${e.key}'.toLowerCase(): e.value,
        };
        final path = _pathOf(a);
        if (path == null) {
          debugPrint('ATTACHMENT without path: $a');
          continue;
        }
        var clean = path.replaceFirst(RegExp(r'^/+'), '').replaceAll(r'\', '/');
        // أسماء الملفات ممكن فيها مسافات/حروف عربي: بنعمل لها encode (مرة واحدة بس)
        if (!clean.contains('%')) clean = Uri.encodeFull(clean);
        out.add((
          id: int.tryParse('${a['id']}') ?? 0,
          typeId: int.tryParse(
                  '${a['uploadtypeid'] ?? a['attachmenttypeid'] ?? a['typeid']}') ??
              0,
          url: path.startsWith('http') ? path : '$host/$clean',
        ));
      }
      return out;
    } catch (e) {
      debugPrint('ATTACHMENT PARSE ERROR: $e');
      return [];
    }
  }

  /// رفع صورة (رخصة أو بطاقة) بنفس طريقة الـ FMS: PUT على Driver/Edit
  /// ببيانات السواق كلها + Attachments[0].AttachmentTypeId + Attachments[0].Files
  static Future<bool> upload({
    required String employeeNo,
    required int typeId,
    required String filePath,
    required String fileName,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final size = await File(filePath).length();
      debugPrint('UPLOAD ATTACHMENT start: employeeNo=$employeeNo typeId=$typeId '
          'file=$fileName size=${(size / 1024).toStringAsFixed(0)}KB');
      // Driver/UploadDriverAttachment بيرد Success من غير ما يحفظ الملف، فبنرفع
      // زي الـ FMS: Driver/Edit ببيانات السواق الحالية كلها زي ما هي + المرفق.
      final before = _count(await fetch(employeeNo), typeId);
      final driver = await _currentDriver(employeeNo);
      if (driver == null) {
        debugPrint('UPLOAD ATTACHMENT stop: driver $employeeNo not found');
        return false;
      }
      final form = FormData.fromMap({
        ..._editFields(driver),
        'Attachments[0].AttachmentTypeId': typeId,
        'Attachments[0].Files':
            await MultipartFile.fromFile(filePath, filename: fileName),
      });
      final res = await ApiProvider.put(
        endPoint: 'Driver/Edit',
        data: form,
        header: {'Authorization': 'Bearer ${SharedPref.getToken()}'},
        // لو الأرقام وصلت 100% والسيرفر ماردّش = المشكلة في السيرفر مش في الموبايل
        onSendProgress: (sent, total) {
          if (total > 0 && (sent == total || sent % (64 * 1024) < 4096)) {
            debugPrint('UPLOAD PROGRESS $sent/$total');
          }
        },
      ).timeout(const Duration(seconds: 180));
      debugPrint('UPLOAD ATTACHMENT done in ${sw.elapsedMilliseconds}ms');
      log('UPLOAD ATTACHMENT STATUS = ${res.statusCode}');
      log('UPLOAD ATTACHMENT RESPONSE = ${res.data}');
      final body = res.data;
      final msg = body is Map ? '${body['message']}'.toLowerCase() : '';
      if (res.statusCode != 200 || (body is Map && !msg.contains('success'))) {
        return false;
      }
      // السيرفر ممكن يرد Success من غير ما يحفظ الملف: نتأكد إن عدد المرفقات زاد.
      // السيرفر ساعات بياخد ثانية-اتنين لحد ما الملف يظهر، فبنحاول كام مرة.
      for (var i = 0; i < 3; i++) {
        if (i > 0) await Future.delayed(const Duration(seconds: 2));
        final atts = await fetch(employeeNo);
        final after = _count(atts, typeId);
        debugPrint('UPLOAD ATTACHMENT check ${i + 1}: type $typeId count $before -> $after');
        if (after > before) {
          lastFetched = atts;
          return true;
        }
      }
      return false;
    } on DioException catch (e) {
      log('UPLOAD ATTACHMENT STATUS: ${e.response?.statusCode}');
      log('UPLOAD ATTACHMENT DATA: ${e.response?.data}');
      return false;
    } catch (e) {
      debugPrint('UPLOAD ATTACHMENT ERROR: $e');
      return false;
    }
  }

  /// بيانات السواق زي ما هي على السيرفر دلوقتي (قبل الرفع على طول)،
  /// عشان Driver/Edit مايكتبش فوقها بقيم قديمة.
  static Future<Map?> _currentDriver(String employeeNo) async {
    final res = await ApiProvider.get(
      endPoint: ApiConstants.driverSearchByEmployeeNo,
      queryParam: {'EmployeeNo': employeeNo},
      header: {
        'Authorization': 'Bearer ${SharedPref.getToken()}',
        'Accept': 'application/json',
      },
    );
    final list = res.data is Map ? res.data['data'] as List? ?? [] : [];
    final no = employeeNo.trim();
    final rows = list
        .whereType<Map>()
        .where((d) => '${d['employeeNo'] ?? ''}'.trim() == no)
        .toList();
    if (rows.length <= 1) return rows.firstOrNull;
    // السيرفر ساعات بيرجّع نفس السواق مرتين بيوزرين مختلفين (واحد منهم يوزر
    // شخص تاني). بناخد السطر اللي اليوزر بتاعه هو رقم السواق نفسه، ولو مفيش
    // مانرفعش أحسن ما نكتب على السواق بيانات يوزر مش بتاعه.
    final own = rows
        .where((d) => '${d['userName'] ?? ''}'.trim() == no)
        .firstOrNull;
    if (own == null) {
      debugPrint('UPLOAD ATTACHMENT stop: ${rows.length} rows for $no, '
          'none with userName == employeeNo');
    }
    return own;
  }

  /// مرفقات السواق زي ما هي على الـ FMS دلوقتي.
  /// Driver/SearchByEmployeeNo بيرجّع driverAttachementJson دايمًا null،
  /// فبنجيبها من Driver/Search (نفس اللي الـ FMS بيستخدمه) وندوّر على السواق.
  static Future<List<DriverAttachment>> fetch(String employeeNo) async {
    try {
      final res = await ApiProvider.get(
        endPoint: ApiConstants.driverDetails,
        queryParam: {'IsDeleted': 'false'},
        header: {
          'Authorization': 'Bearer ${SharedPref.getToken()}',
          'Accept': 'application/json',
        },
      );
      final list = res.data is Map ? res.data['data'] as List? ?? [] : [];
      final json = list
          .whereType<Map>()
          .where((d) => '${d['employeeNo'] ?? ''}'.trim() == employeeNo.trim())
          .map((d) => d['driverAttachementJson']?.toString())
          .where((j) => j != null && j.trim().isNotEmpty)
          .firstOrNull;
      return parse(json);
    } catch (e) {
      debugPrint('FETCH ATTACHMENTS ERROR: $e');
      return [];
    }
  }

  /// المرفقات اللي اتجابت بعد آخر رفع ناجح، عشان الشاشة تعرض الجديد على طول.
  static List<DriverAttachment>? lastFetched;

  static int _count(List<DriverAttachment> atts, int typeId) =>
      atts.where((a) => a.typeId == typeId).length;

  /// نفس الحقول اللي الـ FMS بيبعتها لـ Driver/Edit. القيم الفاضية بتتبعت ''
  /// والتواريخ من غير ساعة (2026-11-13)، زي الـ FMS بالظبط.
  static Map<String, dynamic> _editFields(Map d) {
    String s(String key) {
      final v = d[key];
      return v == null ? '' : '$v'.trim();
    }

    String date(String key) => s(key).split('T').first;
    final userName = s('userName');

    return {
      'DriverId': s('driverId'),
      'FleetStaffId': s('fleetStaffId'),
      'UserCode': s('userCode'),
      'IsDeleted': s('isDeleted').isEmpty ? 'false' : s('isDeleted'),
      'IsTerminated': s('isTerminated').isEmpty ? 'false' : s('isTerminated'),
      'DateAppointment': date('dateAppointment'),
      'CardIDExpiryDate': date('cardIDExpiryDate'),
      'DateReceived': date('dateReceived'),
      'AppointmentTypeId': s('appointmentTypeId'),
      // السواق ليه يوزر أصلًا: الـ FMS بيبعت true والباسورد فاضي (مابيتغيرش)
      'CreateUser': userName.isNotEmpty ? 'true' : 'false',
      'UserName': userName,
      'Password': '',
      'Email': d['userEmail'] != null ? s('userEmail') : s('email'),
      'RoleCodeJson': s('roleCodeJson'),
      'NationalId': s('nationalId'),
      'InsurancePolicyNo': s('insurancePolicyNo'),
      'EmployeeNo': s('employeeNo'),
      'GarageId': s('garageId'),
      'BusinessSectorId': s('businessSectorId'),
      'LicenseNo': s('licenseNo'),
      'LicenseIssueDate': date('licenseIssueDate'),
      'LicenseExpiryDate': date('licenseExpiryDate'),
      'HasInternationalLicense':
          s('hasInternationalLicense').isEmpty ? 'false' : s('hasInternationalLicense'),
      'LicenseDegreeId': s('licenseDegreeId'),
      'IssuerId': s('issuerId'),
      'FullName': s('fullName'),
      'MobileNo': s('mobileNo'),
      'MobileNo2': s('mobileNo2'),
      'Address': s('address'),
      'BirthDate': date('birthDate'),
      'DepartmentId': s('departmentId'),
    };
  }
}
