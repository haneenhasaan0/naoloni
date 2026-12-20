import 'package:flutter/material.dart';
import 'package:qr_code/features/casual_mission/data/repo/get_vehicle_list_repo.dart';
import 'package:qr_code/features/options/presentation/screen/summary_salary_screen/data/salary_repo.dart';
import 'package:qr_code/features/vacation/data/repo/attendance_repo.dart';
import 'package:qr_code/features/vacation/vacation_reminder_service.dart';

/// حالة السواق دلوقتي من الحضور:
/// [workDays] أيام الشغل في آخر فترة شغل (من بعد آخر إجازة)،
/// [vacationDay] رقم اليوم في الإجازة الحالية (0 لو مش في إجازة).
/// [workingToday] شغال دلوقتي = ليه attendance شغل متسجّل النهارده.
typedef DutyState = ({
  bool onVacation,
  bool workingToday,
  int workDays,
  int vacationDay,
  DateTime? vacationStart,
});

class DutyRepo {
  /// بنبص على الحضور ورا بكام يوم (فترة شغل + إجازة وزيادة).
  static const lookbackDays = 60;

  /// بترجّع null لو الطلب فشل.
  static Future<DutyState?> load(String employeeNo) async {
    final lists = await GetVehicleListRepo.getVehicleList();
    if (lists == null || lists.data.isEmpty) return null;
    final statuses = {for (final s in lists.data.first.attendanceStatus) s.id: s};

    // إجازة = أي حالة من حالات الراحة/الغياب (D, X, S, SS)، أو حالة فرعية تحت واحدة منهم
    bool isVacation(int id) {
      final s = statuses[id];
      if (s == null) return false;
      if (SalarySummary.isNonWork(s)) return true;
      final parent = statuses[s.parentAttendanceStatusId];
      return parent != null && SalarySummary.isNonWork(parent);
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final records = await AttendanceRepo.getRecords(
      employeeNo,
      from: DateTime(today.year, today.month, today.day - lookbackDays),
      to: today,
    );
    if (records == null) return null;
    return compute(records, isVacation, today);
  }

  /// من آخر يوم مسجّل لورا: لو آخر حالة إجازة نعد أيام الإجازة من أول يوم فيها،
  /// وأيام الشغل = الأيام المتسجلة شغل من بعد آخر إجازة.
  static DutyState compute(
    List<AttendanceRecord> records,
    bool Function(int status) isVacation,
    DateTime today,
  ) {
    final byDay = <DateTime, int>{
      for (final r in records) DateTime(r.date.year, r.date.month, r.date.day): r.status,
    };
    final days = byDay.keys.toList()..sort();
    final todayKey = DateTime(today.year, today.month, today.day);
    final todayStatus = byDay[todayKey];
    final workingToday = todayStatus != null && !isVacation(todayStatus);
    var i = days.length - 1;
    DateTime? vacationStart;
    if (i >= 0 && isVacation(byDay[days[i]]!)) {
      while (i > 0 && isVacation(byDay[days[i - 1]]!)) {
        i--;
      }
      vacationStart = days[i];
      i--;
    }
    var work = 0;
    while (i >= 0 && !isVacation(byDay[days[i]]!)) {
      work++;
      i--;
    }
    return (
      onVacation: vacationStart != null,
      workingToday: workingToday,
      workDays: work,
      vacationDay: vacationStart == null
          ? 0
          : VacationReminderService.dayNumber(vacationStart, today),
      vacationStart: vacationStart,
    );
  }
}

/// داشبورد الرئيسية: كارت أيام الشغل (عدد بس) وكارت أيام الإجازة (من 10).
/// العد بيمشي على أيام الشغل لحد ما الحالة تبقى إجازة، وساعتها يبدأ يعد الإجازة.
class WorkVacationDashboard extends StatefulWidget {
  const WorkVacationDashboard({super.key, required this.employeeNo});

  final String employeeNo;

  @override
  State<WorkVacationDashboard> createState() => _WorkVacationDashboardState();
}

class _WorkVacationDashboardState extends State<WorkVacationDashboard> {
  bool _loading = true;
  DutyState? _state; // null = فشل التحميل

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await DutyRepo.load(widget.employeeNo);
    if (!mounted) return;
    setState(() {
      _state = s;
      _loading = false;
    });
  }

  String _d(DateTime d) => '${d.day}/${d.month}';

  @override
  Widget build(BuildContext context) {
    final s = _state;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        child: _loading
            ? const SizedBox(
                height: 140,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : s == null
                ? SizedBox(
                    height: 140,
                    child: Center(
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() => _loading = true);
                          _load();
                        },
                        icon: const Icon(Icons.refresh),
                        label: const Text('تعذر تحميل أيام الشغل والإجازة، جرّب تاني'),
                      ),
                    ),
                  )
                : IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _workTile(s)),
                        const SizedBox(width: 12),
                        Expanded(child: _vacationTile(s)),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _workTile(DutyState s) => _Tile(
        colors: const [Color(0xFF2563EB), Color(0xFF1E3A8A)],
        active: s.workingToday,
        icon: Icons.local_shipping_rounded,
        label: 'أيام الشغل',
        center: _CountUp(value: s.workDays, style: _big),
        unit: 'يوم',
        note: s.onVacation
            ? 'آخر فترة شغل'
            : s.workingToday
                ? 'شغال دلوقتي 🚚'
                : 'لسه مفيش حضور النهارده',
      );

  Widget _vacationTile(DutyState s) {
    const total = VacationReminderService.vacationDays;
    final day = s.vacationDay;
    final over = s.onVacation && day > total;
    final String note;
    if (!s.onVacation) {
      note = 'مش في إجازة';
    } else if (day >= total) {
      note = over ? 'الإجازة عدّت الـ $total أيام' : 'آخر يوم في إجازتك';
    } else {
      final back = s.vacationStart!.add(const Duration(days: total));
      note = 'ترجع يوم ${_d(back)}';
    }
    return _Tile(
      colors: s.onVacation
          ? (day >= total - 2
              ? const [Color(0xFFF97316), Color(0xFFB91C1C)] // قربت تخلص
              : const [Color(0xFF10B981), Color(0xFF047857)])
          : const [Color(0xFF64748B), Color(0xFF334155)],
      active: s.onVacation,
      icon: Icons.beach_access_rounded,
      label: 'أيام الإجازة',
      center: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: (day / total).clamp(0, 1).toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => SizedBox(
          width: 64,
          height: 64,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: v,
                strokeWidth: 6,
                strokeCap: StrokeCap.round,
                backgroundColor: Colors.white24,
                color: Colors.white,
              ),
              Center(child: Text('$day', style: _big.copyWith(fontSize: 24))),
            ],
          ),
        ),
      ),
      unit: 'من $total',
      note: note,
    );
  }

  static const _big = TextStyle(
      color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900, height: 1);
}

/// رقم بيعد من 0 لحد [value].
class _CountUp extends StatelessWidget {
  const _CountUp({required this.value, required this.style});
  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text('${v.round()}', style: style),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.colors,
    required this.active,
    required this.icon,
    required this.label,
    required this.center,
    required this.unit,
    required this.note,
  });

  final List<Color> colors;
  final bool active; // الكارت اللي بيعد دلوقتي
  final IconData icon;
  final String label;
  final Widget center;
  final String unit;
  final String note;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: active ? 1 : 0.75,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(20),
          border: active ? Border.all(color: Colors.white, width: 2) : null,
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: active ? 0.4 : 0.15),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(label,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                center,
                const SizedBox(width: 6),
                Text(unit, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 8),
            Text(note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
