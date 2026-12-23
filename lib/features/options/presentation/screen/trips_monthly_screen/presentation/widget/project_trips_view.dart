import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:qr_code/features/vehicles/data/repo/vehicle_trip_repo.dart';

import 'tipper_trips_view.dart';

/// نقلات مشروع واحد للسواق.
class ProjectTrips {
  ProjectTrips(this.name, this.code, this.trips);
  final String name, code;
  final List<TipperTrip> trips;

  /// "كلنكر لافارج -0221"
  String get title => code.isEmpty ? name : '$name -$code';

  /// تجميع النقلات بالمشروع، والأكتر نقلات الأول.
  static List<ProjectTrips> group(List<TipperTrip> trips) {
    final map = <String, List<TipperTrip>>{};
    for (final t in trips) {
      map.putIfAbsent('${t.projectCode}|${t.project}', () => []).add(t);
    }
    final out = [
      for (final e in map.values)
        ProjectTrips(e.first.project, e.first.projectCode,
            e..sort((a, b) => (a.start ?? DateTime(0)).compareTo(b.start ?? DateTime(0)))),
    ];
    out.sort((a, b) => b.trips.length.compareTo(a.trips.length));
    return out;
  }
}

/// الكمية والـ Waybill من سجل حالات الرحلة (Trip/SearchById → tripStatusLogJson).
typedef TripExtras = ({double? quantity, String waybill});

class TripExtrasRepo {
  static final Map<int, Future<TripExtras?>> _cache = {};

  static Future<TripExtras?> get(int tripId) {
    final f = _cache.putIfAbsent(tripId, () => _load(tripId));
    f.then((v) {
      if (v == null) _cache.remove(tripId);
    });
    return f;
  }

  static Future<TripExtras?> _load(int tripId) async {
    final row = await VehicleTripRepo.byId(tripId);
    if (row == null) return null;
    final x = parse(row['tripStatusLogJson']);
    // نفس عمود QTY في شاشة الـ Tipper على الـ FMS: وزن بوليصة التحميل للرحلة.
    final loadWeight = _num(row['loadWayBillWeight'] ?? row['LoadWayBillWeight']);
    return (quantity: loadWeight ?? x.quantity, waybill: x.waybill);
  }

  static double? _num(dynamic v) {
    final d = double.tryParse('${v ?? ''}');
    return (d == null || d <= 0) ? null : d;
  }

  /// احتياطي لو الرحلة مافيهاش loadWayBillWeight: الوزن المتسجّل مع بوليصة التحميل
  /// (آخر وزن عليه WayBill)، وإلا آخر وزن متسجّل. والـ Waybill آخر واحد متسجّل.
  static TripExtras parse(dynamic logJson) {
    final logs = <Map>[];
    if (logJson is String && logJson.trim().isNotEmpty) {
      final d = jsonDecode(logJson);
      if (d is List) logs.addAll(d.whereType<Map>().where((l) => l['IsDeleted'] != true));
    }
    double? qty, qtyWithWaybill;
    var waybill = '';
    for (final l in logs) {
      final w = _num(l['Weight']);
      final b = '${l['WayBill'] ?? ''}'.trim();
      final hasWaybill = b.isNotEmpty && b != 'null';
      if (hasWaybill) waybill = b;
      if (w != null) {
        qty = w;
        if (hasWaybill) qtyWithWaybill = w;
      }
    }
    return (quantity: qtyWithWaybill ?? qty, waybill: waybill);
  }
}

String _date(DateTime? d) => d == null
    ? '-'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

const _blue = Color(0xFF60A5FA);

/// ألوان الجدول على حسب الثيم (غامق زي الـ FMS، وفاتح لو الثيم فاتح).
class _Palette {
  _Palette(BuildContext context) : dark = Theme.of(context).brightness == Brightness.dark;
  final bool dark;
  Color get card => dark ? const Color(0xFF111827) : Colors.white;
  Color get header => dark ? const Color(0xFF1F2937) : const Color(0xFFF1F5F9);
  Color get line => dark ? const Color(0xFF374151) : const Color(0xFFE2E8F0);
  Color get text => dark ? Colors.white : const Color(0xFF0F172A);
  Color get muted => dark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B);
  Color get totalBg => dark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
  Color get chip => dark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
  Color get chipText => dark ? _blue : const Color(0xFF1D4ED8);
  Color get accent => dark ? const Color(0xFF34D399) : const Color(0xFF059669);
}

/// تفاصيل النقلات: جدول بالمشاريع وعدد نقلات كل مشروع، والضغط على المشروع
/// يفتح نقلاته بالتفصيل.
class ProjectTripsView extends StatefulWidget {
  const ProjectTripsView({super.key, required this.start, required this.end, required this.driverName});

  final DateTime start, end;
  final String driverName;

  @override
  State<ProjectTripsView> createState() => _ProjectTripsViewState();
}

class _ProjectTripsViewState extends State<ProjectTripsView> {
  late Future<List<TipperTrip>?> _future = _load();

  Future<List<TipperTrip>?> _load() => TipperTripsRepo.get(widget.driverName, widget.start, widget.end);

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    return FutureBuilder<List<TipperTrip>?>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 240,
                height: 240,
                child: Lottie.asset('assets/animation/truck-material-onsite.lottie', options: LottieOptions()),
              ),
              Text('جاري تحميل النقلات...',
                  style: TextStyle(color: p.muted, fontSize: 14, fontWeight: FontWeight.w600)),
            ]),
          );
        }
        final list = snap.data;
        if (list == null) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('حصلت مشكلة في تحميل النقلات'),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () {
                  final f = _load();
                  setState(() => _future = f);
                },
                child: const Text('حاول تاني'),
              ),
            ]),
          );
        }
        if (list.isEmpty) {
          return Center(child: Text('لا توجد نقلات في هذا الشهر', style: TextStyle(color: p.text)));
        }
        final projects = ProjectTrips.group(list);
        return Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [_table(context, p, projects)],
          ),
        );
      },
    );
  }

  Widget _table(BuildContext context, _Palette p, List<ProjectTrips> projects) {
    final count = projects.fold<int>(0, (a, e) => a + e.trips.length);

    Widget row({
      required Widget project,
      required Widget trips,
      Color? bg,
      VoidCallback? onTap,
    }) =>
        Material(
          color: bg ?? Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.line))),
              child: Row(children: [
                Expanded(flex: 5, child: project),
                Expanded(flex: 3, child: Center(child: trips)),
              ]),
            ),
          ),
        );

    final headStyle = TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Row(children: [
            Icon(Icons.info_outline, size: 15, color: _blue),
            const SizedBox(width: 6),
            Expanded(
              child: Text('اضغط على اسم المشروع لعرض تفاصيل النقلات',
                  style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          ]),
        ),
        row(
          bg: p.header,
          project: Text('المشروع', style: headStyle),
          trips: Text('عدد النقلات', style: headStyle),
        ),
        for (final pr in projects)
          row(
            onTap: () => _openProject(context, pr),
            project: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pr.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.text, fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('اضغط للتفاصيل', style: TextStyle(color: p.muted, fontSize: 11)),
            ]),
            trips: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: p.chip, borderRadius: BorderRadius.circular(20)),
              child: Text('${pr.trips.length} نقلة',
                  style: TextStyle(color: p.chipText, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        row(
          bg: p.totalBg,
          project: Text('الإجمالي', style: TextStyle(color: p.accent, fontSize: 15, fontWeight: FontWeight.w900)),
          trips: Text('$count', style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }

  void _openProject(BuildContext context, ProjectTrips pr) {
    // نافذة في نص الشاشة زي الـ FMS
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 40),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
          child: _ProjectSheet(project: pr, scroll: ScrollController()),
        ),
      ),
    );
  }
}

/// نافذة تفاصيل نقلات مشروع: ملخص + جدول النقلات.
class _ProjectSheet extends StatelessWidget {
  const _ProjectSheet({required this.project, required this.scroll});
  final ProjectTrips project;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(context);
    final n = project.trips.length;

    Widget stat(String label, String value, Color color) => Expanded(
          child: Column(children: [
            Text(label, style: TextStyle(color: p.muted, fontSize: 11)),
            const SizedBox(height: 4),
            FittedBox(
              child: Text(value, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900)),
            ),
          ]),
        );

    const cols = ['#', 'Sales Order', 'التاريخ', 'الكمية', 'رقم السيارة', 'Trip ID'];
    const widths = [32.0, 100.0, 90.0, 70.0, 90.0, 120.0];

    Widget cell(int i, Widget child) => SizedBox(
          width: widths[i],
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: child),
        );
    TextStyle cs({bool bold = false, Color? color}) => TextStyle(
        color: color ?? p.text, fontSize: 12, fontWeight: bold ? FontWeight.w800 : FontWeight.w500);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView(
          controller: scroll,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('تفاصيل النقلات',
                        style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(project.title, style: TextStyle(color: p.accent, fontSize: 13)),
                  ]),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: p.text),
                  style: IconButton.styleFrom(backgroundColor: p.header),
                ),
              ]),
            ),
            Container(
              color: p.header,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: Row(children: [
                stat('إجمالي النقلات', '$n', p.text),
                stat('أول نقلة', _date(project.trips.first.start), p.accent),
                stat('آخر نقلة', _date(project.trips.last.start), _blue),
              ]),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: p.line),
                  borderRadius: BorderRadius.circular(12),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  Container(
                    color: p.header,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(children: [
                      for (var i = 0; i < cols.length; i++)
                        cell(i, Text(cols[i], style: cs(bold: true, color: p.muted))),
                    ]),
                  ),
                  for (var r = 0; r < n; r++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
                      child: FutureBuilder<TripExtras?>(
                        future: TripExtrasRepo.get(project.trips[r].tripId),
                        builder: (context, snap) {
                          final t = project.trips[r];
                          final loading = snap.connectionState != ConnectionState.done;
                          final x = snap.data;
                          String extra(String? v) => loading ? '...' : ((v ?? '').isEmpty ? '-' : v!);
                          final qty = x?.quantity;
                          return Row(children: [
                            cell(0, Text('${r + 1}', style: cs(color: p.muted))),
                            cell(1, Text(t.salesOrder.isEmpty ? '-' : t.salesOrder, style: cs())),
                            cell(2, Text(_date(t.start), style: cs(bold: true))),
                            cell(3, Text(extra(qty == null ? null : _qty(qty)), style: cs(bold: true))),
                            cell(4, Text(t.vehiclePlate.isEmpty ? '-' : t.vehiclePlate, style: cs(bold: true))),
                            cell(5, Text(t.tripName.isEmpty ? '${t.tripId}' : t.tripName, style: cs())),                          ]);
                        },
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  static String _qty(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
}
