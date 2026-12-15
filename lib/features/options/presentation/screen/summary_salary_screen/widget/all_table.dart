import 'package:flutter/material.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';
import 'package:qr_code/features/casual_mission/data/model/vehicle_list_reponse.dart';
import 'package:qr_code/features/licence/presentation/widget/skeletons.dart';
import 'package:qr_code/features/options/presentation/screen/summary_salary_screen/data/salary_repo.dart';
import 'package:qr_code/features/options/presentation/screen/summary_salary_screen/widget/build_filter.dart';

import 'build_table_row.dart';

class AllTable extends StatefulWidget {
  /// بداية فترة الراتب لو جاية من قايمة الشهور (ساعتها مفيش أسهم تنقّل).
  const AllTable({super.key, this.start});

  final DateTime? start;

  @override
  State<AllTable> createState() => _AllTableState();
}

class _AllTableState extends State<AllTable> {
  String selectedItem = 'الكل';
  String selectedAmount = 'الكل';

  bool loading = true;
  bool failed = false;
  List<Map<String, String>> data = [];
  String periodText = '';

  /// بداية فترة الراتب المعروضة (يوم 21)، والفترة بتنتهي يوم 20 في الشهر اللي بعده.
  late DateTime start = widget.start ?? SalaryRepo.periodStart();

  static const _months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  void _selectMonth(int month) {
    start = SalaryRepo.startForMonth(month);
    selectedItem = selectedAmount = 'الكل';
    _load();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _d(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _label(AttendanceStatus s) {
    // النوع بس (حضور، راحة...) من غير الحرف. الحرف بيظهر بس لو مفيش اسم نوع.
    final type = s.typeName.isNotEmpty ? s.typeName : s.attendanceStatusNameAr.trim();
    return type.isNotEmpty ? type : s.attendanceStatusNameEn.trim();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    // رقم الموظف = اسم المستخدم اللي دخل بيه (نفس اللي بيستخدمه تذكير الإجازة)
    final employeeNo = SharedPref.getUser()?.userName ?? '';
    final s = await SalaryRepo.getSummary(employeeNo, start: start);
    if (!mounted) return;
    if (s == null) {
      setState(() {
        loading = false;
        failed = true;
      });
      return;
    }

    // كل حالة حضور بعدد أيامها (P, P-W, D, M, ...)، والأجر للحالات الرئيسية بس
    final rows = <Map<String, String>>[
      // عدد الأيام بس، والصف اللي أيامه 0 مش بيظهر
      for (final c in s.statuses)
        if (c.days > 0)
          {
            'item': _label(c.status),
            'amount': '${c.days} يوم',
          },
      if (s.workDays + s.workOvertime > 0)
        {
          'item': 'إجمالي ايام العمل',
          'amount': '${s.workDays + s.workOvertime} يوم',
        },
      if (s.casualMissionDays > 0)
        {
          'item': 'المأموريات العارضة',
          'amount': '${s.casualMissionDays} يوم',
        },
    ];

    setState(() {
      data = rows;
      periodText = '${_d(s.from)}  ←  ${_d(s.to)}';
      loading = false;
    });
  }

  List<Map<String, String>> get filteredData {
    return data.where((row) {
      final matchItem = selectedItem == 'الكل' || row['item'] == selectedItem;
      final matchAmount = selectedAmount == 'الكل' || row['amount'] == selectedAmount;
      return matchItem && matchAmount;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).focusColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            _periodBar(context),
            const SizedBox(height: 12),
            if (loading)
              const _SalarySkeleton()
            else if (failed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  children: [
                    Text('تعذر تحميل ملخص المؤثرات',
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                  ],
                ),
              )
            else
              _content(context),
          ],
        ),
      ),
    );
  }

  /// الفترة المعروضة (21 → 20 الشهر اللي بعده) وأسهم للتنقل بين الشهور.
  Widget _periodBar(BuildContext context) {
    final from = start;
    final to = SalaryRepo.periodEnd(start);
    // الشهر المختار = الشهر اللي بتنتهي فيه الفترة (يوم 20)
    final selectedMonth = to.month;
    return Column(
      children: [
        Text(
          'من ${_d(from)} إلى ${_d(to)}',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        // باقي الشهور: دوسي على أي شهر والجدول يتحدّث
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _months.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final selected = (i + 1) == selectedMonth;
              return ChoiceChip(
                label: Text(_months[i], style: const TextStyle(fontSize: 11)),
                selected: selected,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                onSelected: loading || selected ? null : (_) => _selectMonth(i + 1),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _content(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            BuildFilter(
              label: 'فلتر البند',
              selected: selectedItem,
              options: ['الكل', ...data.map((e) => e['item']!).toSet()],
              onChanged: (value) => setState(() => selectedItem = value!),
            ),
            const SizedBox(width: 8),
            BuildFilter(
              label: 'فلتر الأيام',
              selected: selectedAmount,
              options: ['الكل', ...data.map((e) => e['amount']!).toSet()],
              onChanged: (value) => setState(() => selectedAmount = value!),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const BuildTableRow(
          item: 'البند',
          amount: 'الأيام',
          isHeader: true,
        ),
        if (filteredData.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text('لا توجد بيانات', style: Theme.of(context).textTheme.bodyMedium),
          )
        else
          ...filteredData.map(
            (row) => BuildTableRow(
              item: row['item']!,
              amount: row['amount']!,
            ),
          ),
      ],
    );
  }
}

/// شيمر لملخص الراتب: نفس شكل الفلاتر والجدول والإجمالي وهو بيتحمل.
class _SalarySkeleton extends StatelessWidget {
  const _SalarySkeleton();

  Widget _bone({double? width, required double height, double radius = 8}) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return SkeletonShimmer(
      child: Column(
        children: [
          // الفلترين
          Row(
            children: [
              for (var i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _bone(height: 38, radius: 8)),
              ],
            ],
          ),
          const SizedBox(height: 16),
          // صفوف الجدول
          for (var i = 0; i < 7; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _bone(height: 38, radius: 10),
            ),
          const SizedBox(height: 4),
          // الإجمالي النهائي
          _bone(height: 44, radius: 10),
        ],
      ),
    );
  }
}
