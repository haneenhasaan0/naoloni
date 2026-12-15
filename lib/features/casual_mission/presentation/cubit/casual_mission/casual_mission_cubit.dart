import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/features/casual_mission/data/model/casual_mission_request.dart';
import 'package:qr_code/features/casual_mission/data/repo/casual_mission_repo.dart';

import 'casual_mission_state.dart';

class CasualMissionCubit extends Cubit<CasualMissionState> {
  CasualMissionCubit() : super(CasualMissionInitial());

  /// بدء المأمورية: بنسجّلها في الـ FMS من أولها (يوم واحد)، عشان لو سواق تاني
  /// حاول يعمل مأمورية بنفس العربية في نفس اليوم الـ FMS يرفض
  /// ("Vehicle^<رقم العربية>")، زي ما بيحصل في الـ FMS نفسه.
  Future<void> startMission(CasualMissionRequest request) async {
    if (request.casualMissionJson.isEmpty) {
      emit(CasualMissionError(msg: 'من فضلك اختار بيانات المأمورية الأول'));
      return;
    }
    final item = request.casualMissionJson.first;
    if (item.vehicleId == null || item.casualMissionTypeId == null) {
      emit(CasualMissionError(msg: 'اختار العربية ونوع المأمورية'));
      return;
    }
    if (item.driverId == null) {
      emit(CasualMissionError(msg: 'استنى لحد ما بيانات السواق تتحمّل وجرّب تاني'));
      return;
    }
    emit(CasualMissionLoading());
    try {
      // الفحص بتاعنا: العربية عليها مأمورية في نفس اليوم بس؟
      final check = await CasualMissionRepo.vehicleBusyOn(
          item.vehicleId!, item.casualMissionDate, driverId: item.driverId);
      final busyToday = check?.busy;
      if (check != null && check.busy) {
        final s = check.since;
        final which = [
          if (check.missionId != null) 'رقم ${check.missionId}',
          if (s != null) 'من يوم ${s.day}/${s.month}/${s.year}',
        ].join(' ');
        emit(CasualMissionError(
            msg: check.sameDriver
                ? 'السواق ده عنده مأمورية على العربية دي لسه متقفلتش ($which)، اقفلها الأول'
                : 'العربية دي عليها مأمورية لسه متقفلتش ($which)، مينفعش تعمل مأمورية بيها لحد ما تتقفل'));
        return;
      }
      // بنسجّلها مفتوحة: Days = 0 (والقيمة 0) لحد ما السواق يدوس "إنهاء المأمورية"،
      // عشان أي سواق تاني يعرف إن العربية لسه عليها مأمورية في الأيام اللي بعدها.
      final response = await CasualMissionRepo.saveCasualMission(CasualMissionRequest(
        fromDate: request.fromDate,
        toDate: request.toDate,
        businessSectorId: request.businessSectorId,
        casualMissionJson: [
          CasualMissionItem(
            id: item.id,
            driverId: item.driverId,
            businessSectorId: item.businessSectorId,
            vehicleId: item.vehicleId,
            casualMissionTypeId: item.casualMissionTypeId,
            notes: item.notes,
            days: CasualMissionRepo.openDays,
            value: item.value,
            totalValue: 0,
            casualMissionDate: item.casualMissionDate,
          ),
        ],
      ));
      if (response == null) {
        emit(CasualMissionError(msg: 'السيرفر ماردّش، المأمورية ماتسجلتش جرّب تاني'));
        return;
      }
      if (response.isFail) {
        // الـ FMS رفض بحجة إن العربية عليها مأمورية، بس مفيش عليها حاجة النهاردة:
        // يعني الرفض من مأمورية في يوم تاني، مش من نفس اليوم.
        if (response.busyVehiclePlate != null && busyToday == false) {
          emit(CasualMissionError(
              msg: 'العربية ${response.busyVehiclePlate} مفيش عليها مأمورية مفتوحة، '
                  'بس النظام رفض لأنه بيشيّك على مأموريات اتقفلت كمان. '
                  'لازم التحقق يتظبط في السيرفر'));
          return;
        }
        emit(CasualMissionError(msg: response.failMessage));
        return;
      }
      final id = response.savedId ??
          await CasualMissionRepo.findMissionId(item.casualMissionDate);
      emit(CasualMissionSuccess(missionId: id));
    } catch (e) {
      emit(CasualMissionError(msg: 'المأمورية ماتسجلتش على النظام: $e'));
    }
  }

  /// إنهاء المأمورية: بنعدّل نفس المأمورية (بالـ Id) بعدد الأيام والقيمة النهائية.
  Future<void> endCasualMission(CasualMissionRequest request) async {
    emit(CasualMissionLoading());
    try {
      final response = await CasualMissionRepo.saveCasualMission(request);
      if (response == null) {
        emit(CasualMissionError(msg: 'السيرفر ماردّش، المأمورية لسه مفتوحة جرّب تاني'));
        return;
      }
      if (response.isFail) {
        emit(CasualMissionError(msg: '${response.failMessage} - المأمورية لسه مفتوحة'));
        return;
      }
      emit(CasualMissionEnded(message: response.message));
    } catch (e) {
      emit(CasualMissionError(msg: 'ماتسجلتش على النظام، المأمورية لسه مفتوحة: $e'));
    }
  }
}
