import 'package:flutter_test/flutter_test.dart';
import 'package:qr_code/features/casual_mission/data/model/vehicle_list_reponse.dart';
import 'package:qr_code/features/home/widget/work_vacation_dashboard.dart';
import 'package:qr_code/features/options/presentation/screen/summary_salary_screen/data/salary_repo.dart';

void main() {
  const work = 2, vacation = 6;
  bool isVacation(int s) => s == vacation;
  final today = DateTime(2026, 12, 16);
  DateTime d(int day) => DateTime(2026, 12, day);

  test('working: counts work days since the last vacation', () {
    final s = DutyRepo.compute([
      (date: d(1), status: vacation),
      (date: d(2), status: vacation),
      (date: d(3), status: work),
      (date: d(4), status: work),
      (date: d(6), status: work),
    ], isVacation, today);
    expect(s.onVacation, isFalse);
    expect(s.workDays, 3);
    expect(s.vacationDay, 0);
  });

  test('on vacation: day number from vacation start, work streak kept', () {
    final s = DutyRepo.compute([
      (date: d(10), status: work),
      (date: d(11), status: work),
      (date: d(14), status: vacation),
      (date: d(15), status: vacation),
    ], isVacation, today);
    expect(s.onVacation, isTrue);
    expect(s.vacationStart, d(14));
    expect(s.vacationDay, 3); // 14, 15, 16
    expect(s.workDays, 2);
  });

  test('full cycle: work count freezes on vacation, both reset on return', () {
    final worked = [for (var i = 1; i <= 5; i++) (date: d(i), status: work)];
    final vac = [for (var i = 6; i <= 8; i++) (date: d(i), status: vacation)];

    // في الإجازة: الشغل متثبّت على 5، والإجازة بتعد (6,7,8 = اليوم 3)
    final onVac = DutyRepo.compute([...worked, ...vac], isVacation, d(8));
    expect(onVac.onVacation, isTrue);
    expect(onVac.workDays, 5);
    expect(onVac.vacationDay, 3);

    // رجع الشغل يوم 9: الإجازة صفر، والشغل بيبدأ من الأول (1)
    final back = DutyRepo.compute(
        [...worked, ...vac, (date: d(9), status: work)], isVacation, d(9));
    expect(back.onVacation, isFalse);
    expect(back.vacationDay, 0);
    expect(back.workDays, 1);
  });

  test('rest status (type راحة) is not a work day, whatever its letter', () {
    AttendanceStatus st(String name, String type) => AttendanceStatus(
        attendanceStatusNameEn: name,
        code: 'ATS-0001',
        isDeleted: false,
        attendanceStatusNameAr: name,
        id: 1,
        wage: 0,
        descriptionNameAr: type);
    expect(SalarySummary.isNonWork(st('P', 'حضور')), isFalse);
    expect(SalarySummary.isNonWork(st('D', '')), isTrue);
    expect(SalarySummary.isNonWork(st('R', 'راحة')), isTrue);
  });

  test('working now only with a work attendance today', () {
    final past = [(date: d(14), status: work), (date: d(15), status: work)];
    expect(DutyRepo.compute(past, isVacation, today).workingToday, isFalse);
    final withToday = [...past, (date: today, status: work)];
    final s = DutyRepo.compute(withToday, isVacation, today);
    expect(s.workingToday, isTrue);
    expect(s.workDays, 3);
  });

  test('no records', () {
    final s = DutyRepo.compute([], isVacation, today);
    expect(s.onVacation, isFalse);
    expect(s.workDays, 0);
  });
}
