/// YApi QuickType插件生成，具体参考文档:https://plugins.jetbrains.com/plugin/18847-yapi-quicktype/documentation

import 'dart:convert';

CasualMissionReposne casualMissionReposneFromJson(String str) => CasualMissionReposne.fromJson(json.decode(str));

String casualMissionReposneToJson(CasualMissionReposne data) => json.encode(data.toJson());

class CasualMissionReposne {
    CasualMissionReposne({
        required this.allRecords,
        required this.data,
        required this.message,
        this.error,
    });

    int? allRecords;
    List<dynamic> data;
    String message;
    /// سبب الرفض من الـ FMS، مثلًا "Vehicle^3672 ل س" = العربية عليها مأمورية تانية.
    String? error;

    bool get isFail => message.toLowerCase() == 'fail' || (error?.isNotEmpty ?? false);

    /// رقم العربية لو الـ FMS رفض عشان العربية عليها مأمورية لسواق تاني.
    String? get busyVehiclePlate {
        final e = error ?? '';
        if (!e.startsWith('Vehicle^')) return null;
        return e.substring('Vehicle^'.length).trim();
    }

    /// رسالة الرفض بالعربي للسواق.
    String get failMessage {
        final plate = busyVehiclePlate;
        if (plate != null) {
            return 'العربية $plate عليها مأمورية تانية لسه متقفلتش، مينفعش تعمل مأمورية بيها في نفس اليوم';
        }
        return 'السيرفر رفض المأمورية: ${error?.isNotEmpty == true ? error : message}';
    }

    /// الـ id اللي الـ FMS رجّعه للمأمورية (لو موجود في data).
    int? get savedId {
        for (final x in data) {
            if (x is num) return x.toInt();
            if (x is Map) {
                final id = x['id'] ?? x['Id'] ?? x['ID'];
                if (id is num && id > 0) return id.toInt();
                if (id is String) return int.tryParse(id);
            }
        }
        return null;
    }

    factory CasualMissionReposne.fromJson(Map<dynamic, dynamic> json) => CasualMissionReposne(
        allRecords: (json["allRecords"] as num?)?.toInt(),
        data: json["data"] is List ? List<dynamic>.from(json["data"]) : <dynamic>[],
        message: json["message"]?.toString() ?? '',
        error: json["error"]?.toString(),
    );

    Map<dynamic, dynamic> toJson() => {
        "allRecords": allRecords,
        "data": List<dynamic>.from(data.map((x) => x)),
        "message": message,
        "error": error,
    };
}
