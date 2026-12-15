import 'package:qr_code/features/home/data/repo/hr_news_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/local/shared_pref.dart';
import '../casual_mission/presentation/screen/casual_mission.dart';
import '../home/screen/months_screen.dart';
import '../licence/presentation/screen/licence_screen.dart';
import '../login/presentation/cubit/user_name_cubit/user_name_cubit/user_name_cubit.dart';
import '../login/presentation/cubit/user_name_cubit/user_name_state/user_name_state.dart';
import 'app_bottom_bar.dart';
import '../scanning/screen/rfr_screen.dart';
import '../welcome/presentation/widget/welcome_gate.dart';
import '../vacation/notification_inbox.dart';
import '../vacation/vacation_reminder_service.dart';
import '../rfr_notification/rfr_no_problem_service.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, required this.userName});

  final String userName;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int currIndex = 0;

  @override
  void initState() {
    super.initState();
    // عدّاد الإشعارات static: بنحدّثه بصندوق السواق الحالي (مش اللي كان قبله)
    NotificationInbox.refresh(widget.userName);
    // تذكير نهاية الإجازة: بنحسبه ونجدوله كل ما التطبيق يفتح
    VacationReminderService.sync(widget.userName);
    // إشعار لما التحكم يقفل بلاغ عربيته بـ No Problem
    // وبعدها بيسأل كل كام ثانية طول ما التطبيق مفتوح
    RfrNoProblemService.start(widget.userName);
    // إشعار لما شؤون العاملين ينزّل إعلان جديد
    HrNewsService.start(widget.userName);
  }

  @override
  void dispose() {
    RfrNoProblemService.stop();
    HrNewsService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {

    return BlocProvider(
      create: (context) => UserNameCubit()..getDriverName(widget.userName),

      child: BlocConsumer<UserNameCubit, UserNameState>(
        listener: (context, state) {
          // لو بيانات السواق مش موجودة نرجع لشاشة تسجيل الدخول
          if (state is UserNameFail) {
            SharedPref.setLoggedIn(false);
            context.go('/login');
          }
        },
        builder: (context, state) {

          if (state is UserNameLoading || state is UserNameFail) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (state is UserNameSuccess) {
            final driverName = state.name;

            print('USERNAME = "${widget.userName}"');
            print('DRIVER NAME = "$driverName"');

            final screens = [
              HomeScreen(userName: widget.userName, driverName: driverName),
              RfrScreen(employeeNo: widget.userName),
              MissionsScreen(code: widget.userName,),
              LicenceScreen(id:widget.userName ),
            ];

            return WelcomeGate(
              employeeNo: widget.userName,
              driverName: driverName,
              child: Scaffold(
              body: screens[currIndex],

              bottomNavigationBar: AppBottomBar(
                currentIndex: currIndex,
                onTap: (index) => setState(() => currIndex = index),
              ),
            ),
            );
          }

          return const SizedBox();
        },
      ),
    );
  }
}
