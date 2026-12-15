import 'package:flutter/material.dart';
import 'package:qr_code/features/options/presentation/screen/summary_salary_screen/data/salary_repo.dart';

/// كارت "أيام شغلي" في الرئيسية: عدد أيام الشغل في الفترة الحالية
/// (من 21 الشهر اللي فات لحد 20 الشهر ده) من أصل 20 يوم،
/// ولو السواق عدّى الـ 20 بتظهرله رسالة تشجيع.
class WorkDaysCard extends StatefulWidget {
  const WorkDaysCard({super.key, required this.employeeNo});

  final String employeeNo;

  /// عدد الأيام المطلوبة في الفترة.
  static const target = 20;

  @override
  State<WorkDaysCard> createState() => _WorkDaysCardState();
}

class _WorkDaysCardState extends State<WorkDaysCard> {
  bool _loading = true;
  int? _days; // null = فشل التحميل
  late final DateTime _from = SalaryRepo.periodStart();
  late final DateTime _to = SalaryRepo.periodEnd(_from);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await SalaryRepo.getSummary(widget.employeeNo, start: _from);
    if (!mounted) return;
    setState(() {
      _days = s?.workDays;
      _loading = false;
    });
  }

  String _d(DateTime d) => '${d.day}/${d.month}';

  /// الرسالة على حسب عدد الأيام.
  (String, String) _message(int days) {
    const t = WorkDaysCard.target;
    if (days > t) {
      final extra = days - t;
      return ('🏆 عاش يا بطل!', 'اشتغلت $extra يوم زيادة عن المطلوب، مجهودك باين 💪');
    }
    if (days == t) return ('👏 كملت الـ $t يوم', 'برافو عليك، أي يوم زيادة هيتحسبلك');
    final left = t - days;
    final daysLeftInPeriod = _to
            .difference(DateTime(DateTime.now().year, DateTime.now().month,
                DateTime.now().day))
            .inDays +
        1;
    return (
      'فاضلك $left يوم',
      daysLeftInPeriod > 0
          ? 'لسه قدامك $daysLeftInPeriod يوم في الشهر، كمّل 🚚'
          : 'الشهر خلص',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const t = WorkDaysCard.target;
    final days = _days ?? 0;
    final done = days >= t;
    final colors = done
        ? const [Color(0xFF059669), Color(0xFF065F46)] // أخضر لما يكمّل
        : const [Color(0xFF2563EB), Color(0xFF1E3A8A)]; // أزرق وهو لسه

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 300),
          child: _loading
              ? const SizedBox(
                  height: 90,
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  ),
                )
              : _days == null
                  ? SizedBox(
                      height: 90,
                      child: Center(
                        child: TextButton.icon(
                          onPressed: () {
                            setState(() => _loading = true);
                            _load();
                          },
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          label: const Text('تعذر تحميل أيام الشغل، جرّب تاني',
                              style: TextStyle(color: Colors.white)),
                        ),
                      ),
                    )
                  : _content(theme, days, t),
        ),
      ),
    );
  }

  Widget _content(ThemeData theme, int days, int t) {
    final (title, subtitle) = _message(days);
    return Row(
      children: [
        // الدايرة: بتتملي من 0 لحد 20 (وبتفضل مليانة لو زاد)
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: (days / t).clamp(0, 1).toDouble()),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => SizedBox(
            width: 84,
            height: 84,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: v,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                  backgroundColor: Colors.white24,
                  color: Colors.white,
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$days',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              height: 1)),
                      Text('من $t',
                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('أيام شغلي · ${_d(_from)} - ${_d(_to)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 6),
              Text(title,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(subtitle,
                  style: const TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
      ],
    );
  }
}
