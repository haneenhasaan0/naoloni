import 'package:flutter_test/flutter_test.dart';
import 'package:qr_code/features/vacation/vacation_reminder_service.dart';

void main() {
  const d = {10}; // رقم حالة "D" في الاختبار
  DateTime day(int n) => DateTime(2026, 11, n);

  group('currentVacationStart', () {
    test('بداية الإجازة = أول يوم D في آخر سلسلة', () {
      final start = VacationReminderService.currentVacationStart([
        (date: day(5), status: 2),
        (date: day(6), status: 10),
        (date: day(7), status: 10),
        (date: day(8), status: 10),
      ], d);
      expect(start, day(6));
    });

    test('يوم ناقص في النص بيقطع الإجازة (D قديمة ماتتلزقش في الجديدة)', () {
      final start = VacationReminderService.currentVacationStart([
        (date: day(10), status: 10),
        (date: day(1), status: 10), // 2..8 مالهاش تسجيل
        (date: day(9), status: 10),
      ], d);
      expect(start, day(9));
    });

    test('الترتيب مش مهم، والأيام ورا بعض بتكمّل نفس الإجازة', () {
      final start = VacationReminderService.currentVacationStart([
        (date: day(3), status: 10),
        (date: day(1), status: 10),
        (date: day(2), status: 10),
      ], d);
      expect(start, day(1));
    });

    test('لو آخر يوم مش D يبقى مفيش إجازة حالية', () {
      final start = VacationReminderService.currentVacationStart([
        (date: day(1), status: 10),
        (date: day(2), status: 10),
        (date: day(3), status: 2),
      ], d);
      expect(start, isNull);
    });

    test('حالة غير D بتقطع السلسلة وتبدأ إجازة جديدة', () {
      final start = VacationReminderService.currentVacationStart([
        (date: day(1), status: 10),
        (date: day(2), status: 2),
        (date: day(3), status: 10),
      ], d);
      expect(start, day(3));
    });

    test('قايمة فاضية', () {
      expect(VacationReminderService.currentVacationStart([], d), isNull);
    });
  });

  group('dayNumber', () {
    test('أول يوم = 1 واليوم الثامن = بداية + 7', () {
      expect(VacationReminderService.dayNumber(day(1), day(1)), 1);
      expect(VacationReminderService.dayNumber(day(1), day(8)), 8);
      expect(VacationReminderService.dayNumber(day(1), day(10)), 10);
      expect(VacationReminderService.dayNumber(day(1), day(11)), 11);
    });

    test('بيعدّي حدود الشهور', () {
      expect(
        VacationReminderService.dayNumber(DateTime(2026, 10, 28), DateTime(2026, 11, 4)),
        8,
      );
    });
  });

  group('message', () {
    test('اليوم 8 و9 و10', () {
      final m8 = VacationReminderService.message(day(1), 8);
      expect(m8.body, contains('اليوم 8 من 10'));
      expect(m8.body, contains('يومين'));
      expect(m8.body, contains('11/11'));

      expect(m8.body, contains('قدامك يومين'));

      final m9 = VacationReminderService.message(day(1), 9);
      expect(m9.body, contains('فاضلك يوم واحد'));

      final m10 = VacationReminderService.message(day(1), 10);
      expect(m10.body, contains('إجازتك خلصت'));
      expect(m10.title, contains('خلصت'));
    });
  });
}
