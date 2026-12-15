import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/data/model/rfr_vehicle_details.dart'
    as rfr;
import 'package:qr_code/features/vehicle_with_rfr_details/data/model/vehicle_details_response.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/presentation/cubit/vehicle_details_cubit/vehicle_details_state.dart';
import '../../../data/repo/rfr_vehicle_repo.dart' ;
import '../../../data/repo/vehicle_details_repo.dart';
import '../../../data/repo/vehicle_mission_info_repo.dart';
import 'package:qr_code/features/vehicles/data/repo/vehicle_mission_repo.dart';

/// قيمة AssetRFR للبلاغ اللي على المقطورة (1 = عربية، 2 = مقطورة).
const int kAssetRfrVehicle = 1;
const int kAssetRfrTrailer = 2;

class VehicleDetailsCubit extends Cubit<VehicleDetailState> {
  VehicleDetailsCubit() : super(VehicleDetailInitState());
  final TextEditingController id = TextEditingController();
  final TextEditingController password = TextEditingController();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  List<Datum> allVehicles = [];

  Future<void> loadVehicles() async {
    emit(VehicleDetailLoadingState());
    try {
      final response = await VehicleDetailsRepo.getVehicleDetails();

      if (response == null) {
        emit(VehicleDetailFailState(
          errorMsg: 'حصل خطأ أثناء تحميل البيانات',
        ));
        return;
      }

      allVehicles = response.data;

      print('Vehicles loaded: ${allVehicles.length}');
      print(
        'First plate: ${allVehicles.isNotEmpty ? allVehicles.first.licensePlate : "No vehicles"}',
      );

      emit(VehicleDetailInitState());
    } catch (e) {
      emit(VehicleDetailFailState(errorMsg: e.toString()));
    }
  }

    List<Datum> searchVehicles(String query) {
      final text = query.trim().toLowerCase();

      if (text.isEmpty) return [];

      return allVehicles.where((vehicle) {
        final plate = vehicle.licensePlate.trim().toLowerCase();
        return plate.contains(text);
      }).toList();
  }

  /// الطلب ممكن يخلص بعد ما الشاشة تتقفل: ما نبعتش state لكيوب مقفول (كان بيرمي "Cannot emit new states after calling close").
  @override
  void emit(VehicleDetailState state) {
    if (!isClosed) super.emit(state);
  }

  Timer? _refreshTimer;

  /// مفتاح الحالة الحالية (عربية + مقطورة): بنحدّث الشاشة بس لو اتغيّر.
  String? _phaseKey;

  /// العربية ولوحة مقطورتها: بنجيبهم مرة واحدة، والتحديث الدوري بيسأل عن البلاغات بس.
  List<Datum>? _vehicles;
  String? _trailerPlate;

  /// بنسأل الـ FMS كل 20 ثانية عشان حالة البلاغ تتحدّث لوحدها
  /// (Opened ← Active ← شغالة) من غير ما السواق يفتح الشاشة تاني.
  void _startAutoRefresh(String plateNumber) {
    _refreshTimer ??= Timer.periodic(const Duration(seconds: 20), (_) {
      if (!isClosed) getVehicleDetails(plateNumber, silent: true);
    });
  }

  /// أمر الشغل المقفول اللي اتعرض في الشاشة دي: بنسجّله لما الشاشة تتقفل
  /// عشان ما يظهرش Closed تاني.
  int? _announcedClosedId;
  String? _ackKey;

  @override
  Future<void> close() {
    _refreshTimer?.cancel();
    final id = _announcedClosedId;
    final key = _ackKey;
    if (id != null && key != null) SharedPref.setString(key, '$id');
    return super.close();
  }

  /// اللوحات فيها مسافات زيادة أحيانًا ("8452  ط ج")، فبنوحّدها قبل المقارنة.
  static String _norm(String? s) =>
      (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

  /// البلاغ المفتوح على أصل واحد (عربية أو مقطورة) بالأولوية دي:
  /// أمر شغل Active الأول، وبعدين بلاغ Opened (من البحث أو من أوامر الورشة).
  /// البلاغ المقفول (Closed) مابيمنعش حاجة.
  AssetRfr? _assetRfr({
    required bool Function(rfr.Datum) match,
    required List<rfr.Datum> searchData,
    required List<WorkshopOrder> allOrders,
  }) {
    int byIdDesc(rfr.Datum a, rfr.Datum b) => (b.id ?? 0).compareTo(a.id ?? 0);

    final orders = allOrders.where((o) => match(o.record)).toList()
      ..sort((a, b) => byIdDesc(a.record, b.record));

    // workOrderStatus: 1 = Active، 2 = Closed، 3 = Opened
    final running = orders.where((o) => o.isActive).toList();
    if (running.isNotEmpty) {
      return (record: running.first.record, phase: RfrPhase.active);
    }

    final opened = [
      ...searchData.where(
          (r) => match(r) && !r.isDeleted && _norm(r.status) == 'open'),
      if (running.isEmpty) ...RfrVehicleRepo.openedOrders(orders),
    ]..sort(byIdDesc);
    if (opened.isNotEmpty) {
      return (record: opened.first, phase: RfrPhase.opened);
    }
    return null;
  }

  String _assetKey(AssetRfr? a) =>
      a == null ? 'none' : '${a.phase.name}#${a.record.id}';

  Future<void> getVehicleDetails(String plateNumber, {bool silent = false}) async {
    if (!silent) {
      _vehicles = null;
      _trailerPlate = null;
      emit(VehicleDetailLoadingState());
    }

    try {
      final searchedPlate = _norm(plateNumber);
      final rfrResponse = await RfrVehicleRepo.getVehicleDetails();

      if (rfrResponse == null) {
        if (!silent) {
          emit(VehicleDetailFailState(errorMsg: 'فشل تحميل بيانات البلاغ'));
        }
        return;
      }

      // العربية ولوحة مقطورتها (مرة واحدة)
      if (_vehicles == null) {
        final response = await VehicleDetailsRepo.getVehicleDetails();
        if (response == null) {
          if (!silent) {
            emit(VehicleDetailFailState(errorMsg: 'فشل تحميل بيانات العربية'));
          }
          return;
        }
        final found = response.data
            .where((v) => _norm(v.licensePlate) == searchedPlate)
            .toList();
        if (found.isEmpty) {
          if (!silent) {
            emit(VehicleDetailFailState(
              errorMsg: 'لم يتم العثور على العربية',
            ));
          }
          return;
        }
        _vehicles = found;
        // نفس مصادر كارت "المقطورة" في التفاصيل: مأمورية العربية الأول،
        // ولو مفيهاش اللوحة بندوّر في المأمورية التانية وآخر الرحلات.
        final vid = found.first.vehicleId;
        _trailerPlate =
            (await VehicleMissionInfoRepo.getByVehicleId(vid))?.trailerPlate ??
                (await VehicleMissionRepo.getExtras(vid,
                        plate: found.first.licensePlate))
                    .trailerPlate;
      }
      final vehicles = _vehicles!;
      final trailerPlate = _trailerPlate;
      final trailerKey = _norm(trailerPlate);

      // أوامر الشغل في الورشة (Workshop RFR)
      final allOrders = await RfrVehicleRepo.getWorkshopOrders();

      // البلاغ على العربية (AssetRFR != 2) وعلى المقطورة (AssetRFR == 2) كل واحد لوحده.
      final vehicleRfr = _assetRfr(
        match: (r) =>
            _norm(r.vehiclePlateNumber) == searchedPlate &&
            r.assetRfr != kAssetRfrTrailer,
        searchData: rfrResponse.data,
        allOrders: allOrders,
      );
      final trailerRfr = trailerKey.isEmpty
          ? null
          : _assetRfr(
              match: (r) =>
                  r.assetRfr == kAssetRfrTrailer &&
                  _norm(r.trailerPlateNumber) == trailerKey,
              searchData: rfrResponse.data,
              allOrders: allOrders,
            );

      debugPrint('VSTATE plate=$searchedPlate trailer=$trailerPlate '
          'vehicleRfr=${_assetKey(vehicleRfr)} trailerRfr=${_assetKey(trailerRfr)}');

      // آخر أمر شغل اتقفل للعربية (ومفيش عليها بلاغ): بنقول رقمه مرة واحدة،
      // وفي المرة الجاية اللي الشاشة تتفتح فيها العربية تبقى شغالة.
      String? closedSerial;
      if (vehicleRfr == null) {
        final vehicleOrders = allOrders
            .where((o) =>
                _norm(o.record.vehiclePlateNumber) == searchedPlate &&
                o.record.assetRfr != kAssetRfrTrailer)
            .toList()
          ..sort((a, b) => (b.record.id ?? 0).compareTo(a.record.id ?? 0));
        final latest = vehicleOrders.isEmpty ? null : vehicleOrders.first;
        if (latest != null && latest.isClosed) {
          final id = latest.record.id;
          final ackKey = 'closed_ack_$searchedPlate';
          if (id == _announcedClosedId ||
              SharedPref.getString(ackKey) != '$id') {
            _announcedClosedId = id;
            _ackKey = ackKey;
            closedSerial = latest.record.serialNo ?? '';
          }
        }
      }

      final key = 'v:${_assetKey(vehicleRfr)}|t:${_assetKey(trailerRfr)}'
          '|c:${closedSerial != null}';
      if (silent && key == _phaseKey) return; // مفيش تغيير
      _phaseKey = key;
      _startAutoRefresh(plateNumber);

      emit(VehicleDetailSuccessState(
        data: vehicles,
        closedSerial: closedSerial,
        trailerPlate: trailerPlate,
        vehicleRfr: vehicleRfr,
        trailerRfr: trailerRfr,
      ));
    } catch (e) {
      _phaseKey = null;
      if (!silent) {
        emit(VehicleDetailFailState(
          errorMsg: 'حصل خطأ أثناء البحث، حاول مرة تانية',
        ));
      }
    }
  }
}
