import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_code/core/app_theme/app_theme.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/vacation/notification_inbox.dart';
import 'package:qr_code/features/vacation/notifications_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const employee = '11106';

  Future<void> seed(List<int> days) async {
    SharedPreferences.setMockInitialValues({});
    await SharedPref.sharedInit();
    final start = DateTime.now().subtract(const Duration(days: 7));
    for (final d in days) {
      await NotificationInbox.addIfAbsent(
        employee,
        InboxItem(
          id: 'x-d$d',
          day: d,
          vacationStart: start,
          title: 'تذكير: إجازتك قربت تخلص',
          body: 'النهارده اليوم $d من 10 في إجازتك، باقي يومين وترجع الشغل',
          createdAt: DateTime.now().add(Duration(minutes: d)),
        ),
      );
    }
  }

  Future<void> pump(WidgetTester tester, ThemeData theme) async {
    tester.view.physicalSize = const Size(360 * 3, 740 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: const NotificationsScreen(employeeNo: employee),
    ));
    await tester.pumpAndSettle();
  }

  for (final (name, theme) in [
    ('فاتح', AppTheme.lightMode),
    ('داكن', AppTheme.darkMode),
  ]) {
    testWidgets('الشاشة بتترسم من غير overflow ($name)', (tester) async {
      await seed([8, 9, 10]);
      await pump(tester, theme);
      // القايمة lazy: نسحب لحد آخر كارت عشان كل الكروت تتبني وتتفحص
      await tester.scrollUntilVisible(
        find.text('اليوم 8 من 10'), // آخر كارت في القايمة (الأقدم)
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('اليوم 8 من 10'), findsWidgets);
    });
  }

  testWidgets('الحالة الفاضية', (tester) async {
    await seed([]);
    await pump(tester, AppTheme.lightMode);
    expect(tester.takeException(), isNull);
    expect(find.text('مفيش إشعارات'), findsOneWidget);
  });

  testWidgets('فتح الشاشة بيصفّر عدّاد غير المقروء', (tester) async {
    await seed([8]);
    NotificationInbox.refresh(employee);
    expect(NotificationInbox.unread.value, 1);
    await pump(tester, AppTheme.lightMode);
    expect(NotificationInbox.unread.value, 0);
  });
}
