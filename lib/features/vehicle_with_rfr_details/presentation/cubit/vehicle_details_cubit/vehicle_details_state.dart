import 'package:qr_code/features/vehicle_with_rfr_details/data/model/vehicle_details_response.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/data/model/rfr_vehicle_details.dart'
as rfr;
class VehicleDetailState {}

class VehicleDetailInitState extends VehicleDetailState {}

class VehicleDetailLoadingState extends VehicleDetailState {}

class VehicleDetailEmptyState extends VehicleDetailState {}

class VehicleDetailFailState extends VehicleDetailState {
  String errorMsg;

  VehicleDetailFailState({required this.errorMsg});
}

/// مرحلة البلاغ في الورشة: Opened (بلاغ مفتوح) / Active (أمر شغل شغّال) / Closed (اتقفل).
enum RfrPhase { opened, active, closed }

/// البلاغ المفتوح على أصل واحد (عربية أو مقطورة): السجل ومرحلته.
/// null = الأصل ده مفيش عليه بلاغ.
typedef AssetRfr = ({rfr.Datum record, RfrPhase phase});

class VehicleDetailSuccessState extends VehicleDetailState {
  List<Datum> data;

  /// رقم البلاغ اللي اتقفل (مرة واحدة بس، وبعدها العربية تبقى شغالة).
  /// null = مفيش حاجة تتعرض. الإنشاء متاح في الحالتين.
  final String? closedSerial;

  /// لوحة المقطورة المربوطة بالعربية (null = مفيش مقطورة).
  final String? trailerPlate;

  /// البلاغ المفتوح على العربية / على المقطورة (null = مفيش).
  final AssetRfr? vehicleRfr;
  final AssetRfr? trailerRfr;

  bool get recentlyClosed => closedSerial != null;

  bool get hasTrailer => trailerPlate != null;

  /// عمل بلاغ على العربية: بس لو العربية نفسها مفيش عليها بلاغ.
  bool get canCreateOnVehicle => vehicleRfr == null;

  /// عمل بلاغ على المقطورة: لازم تكون موجودة ومفيش عليها بلاغ.
  bool get canCreateOnTrailer => hasTrailer && trailerRfr == null;

  /// الرحلة: بس لو الاتنين مفيش عليهم بلاغ. لو واحد بس عليه بلاغ مينفعش.
  bool get canStartTrip => vehicleRfr == null && trailerRfr == null;

  VehicleDetailSuccessState({
    required this.data,
    this.closedSerial,
    this.trailerPlate,
    this.vehicleRfr,
    this.trailerRfr,
  });
}

class VehicleRfrSuccessState extends VehicleDetailState {
  final List<rfr.Datum> data;
  final RfrPhase phase;

  VehicleRfrSuccessState({required this.data, this.phase = RfrPhase.opened});
}