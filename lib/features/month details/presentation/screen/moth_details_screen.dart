import 'package:flutter/material.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/widget/egp_icon.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/options/presentation/screen/summary_salary_screen/data/salary_repo.dart';
import 'package:qr_code/features/month%20details/presentation/widget/no_of_trips_widget.dart';
import 'package:qr_code/features/options/presentation/widget/option_widget.dart';
import '../widget/custom_container.dart';
import '../widget/month_widget.dart';

class MonthDetailsScreen extends StatefulWidget {
  const MonthDetailsScreen({
    super.key,
    required this.month,
    required this.driverName,
  });

  final String month;
  final String driverName;

  @override
  State<MonthDetailsScreen> createState() => _MonthDetailsScreenState();
}

class _MonthDetailsScreenState extends State<MonthDetailsScreen> {
  String get month => widget.month;
  String get driverName => widget.driverName;

  /// بداية فترة راتب الشهر ده (21) وملخصها من السيرفر.
  late final DateTime salaryStart = SalaryRepo.startForMonth(getMonthNumber(month));
  late final Future<SalarySummary?> salaryFuture = SalaryRepo.getSummary(
    SharedPref.getUser()?.userName ?? '',
    start: salaryStart,
  );

  int getMonthNumber(String monthName) {
    const months = {
      'يناير': 1,
      'فبراير': 2,
      'مارس': 3,
      'أبريل': 4,
      'مايو': 5,
      'يونيو': 6,
      'يوليو': 7,
      'أغسطس': 8,
      'سبتمبر': 9,
      'أكتوبر': 10,
      'نوفمبر': 11,
      'ديسمبر': 12,
    };

    return months[monthName]!;
  }

  @override
  Widget build(BuildContext context) {
    print('MONTH DETAILS DRIVER NAME = "$driverName"');
    print('MONTH DETAILS MONTH = "$month"');

    // ظهور تدريجي: كل عنصر يطلع من تحت بعد اللي قبله
    Widget pop(int i, Widget child) => TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 400 + i * 120),
          curve: Curves.easeOutCubic,
          builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 30 * (1 - v)), child: c)),
          child: child,
        );
    return Scaffold(
      appBar: AppBar(title: Text('تفاصيل $month')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            spacing: 20,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pop(0, MonthWidget(month: month)),
              pop(1, FutureBuilder<SalarySummary?>(
                future: salaryFuture,
                builder: (context, snap) {
                  final s = snap.data;
                  final loading = snap.connectionState != ConnectionState.done;
                  String v(String? x) => loading ? '...' : (x ?? '-');
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Expanded(
                        child: CustomContainer(
                          color: AppColors.greenColor,
                          iconWidget: const EgpIcon(size: 16, color: Colors.white),
                          iconColor: Colors.white,
                          text1: "اجمالي الراتب",
                          text2: v(s == null ? null : '${s.finalTotal.toStringAsFixed(2)} ج.م'),
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: CustomContainer(
                          color: AppColors.darkBlueColor,
                          icon: Icons.calendar_month,
                          iconColor: Colors.white,
                          text1: "ايام العمل",
                          text2: v(s == null ? null : '${s.workDays} يوم'),
                        ),
                      ),
                    ],
                  );
                },
              )),
              pop(2, Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Expanded(
                    child: FutureBuilder<SalarySummary?>(
                      future: salaryFuture,
                      builder: (context, snap) {
                        final loading = snap.connectionState != ConnectionState.done;
                        final s = snap.data;
                        return CustomContainer(
                          color: AppColors.yellowColor,
                          iconColor: Colors.white,
                          icon: Icons.timelapse_outlined,
                          text1: "عدد ايام المأموريات",
                          text2: loading ? '...' : (s == null ? '-' : '${s.casualMissionDays} يوم'),
                        );
                      },
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: NoOfTripsWidget(
                      driverName: driverName,
                      start: salaryStart,
                      end: SalaryRepo.periodEnd(salaryStart),
                    ),
                  ),
                ],
              )),
              pop(3, OptionWidget(text: "ملخص المؤثرات", screen: "/summary_salary", icon: Icons.receipt_long_outlined, color: const Color(0xFF10B981), extra: {
                "start": salaryStart,
              })),
              pop(4, OptionWidget(text: "تفاصيل النقلات", screen: "/trips_details", icon: Icons.local_shipping_outlined, color: const Color(0xFF0EA5E9), extra: {
                "start": salaryStart,
                "end": SalaryRepo.periodEnd(salaryStart),
                "driverName": driverName,
              })),
              pop(5, OptionWidget(text: "تفاصيل المأموريات", screen: "/missions_details", icon: Icons.assignment_turned_in_outlined, color: const Color(0xFFF59E0B), extra: {
                "start": salaryStart,
                "end": SalaryRepo.periodEnd(salaryStart),
                "month": month,
              })),
              SizedBox(height: 12,)
            ],
          ),
        ),
      ),
    );
  }
}
