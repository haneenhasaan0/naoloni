import 'package:flutter/material.dart';
import 'package:qr_code/core/services/api_provider/api_provider.dart';
import 'package:qr_code/core/services/local/shared_pref.dart';

/// مأمورية عارضة واحدة (من Driver/SearchCasualMission).
class CasualMissionRow {
  CasualMissionRow({
    required this.id,
    required this.date,
    required this.type,
    required this.plate,
    required this.days,
    required this.value,
    required this.notes,
  });

  /// قيمة المأمورية = قيمة اليوم × عدد الأيام (زي إجمالي ملخص الراتب).
  double get total => value * days;

  final int id;
  final DateTime? date;
  final String type, plate, notes;
  final int days;
  final double value;

  factory CasualMissionRow.fromJson(Map j) => CasualMissionRow(
        id: (j['id'] as num?)?.toInt() ?? 0,
        date: DateTime.tryParse('${j['casualMissionDate']}'),
        type: (j['casualMissionTypeNameAr'] ?? j['casualMissionTypeNameEn'] ?? '').toString(),
        plate: (j['licensePlate'] ?? '').toString(),
        days: (j['days'] as num?)?.toInt() ?? 0,
        value: (j['value'] as num?)?.toDouble() ?? 0,
        notes: (j['notes'] ?? '').toString().trim(),
      );
}

class MissionsRepo {
  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// القطاعات اللي بنسأل عنها (Transportation / Oil&Gas / Sky Services / ...).
  /// السيرفر بيرجّع فاضي من غير BusinessSectorId، فبنسأل كل قطاع ونجمع بالـ id.
  static const _sectorIds = [1, 2, 3, 1017, 1018];

  static Future<List<Map>> _fetch(DateTime from, DateTime to, int sectorId) async {
    final res = await ApiProvider.get(
      endPoint: 'Driver/SearchCasualMission',
      queryParam: {'FromDate': _fmt(from), 'ToDate': _fmt(to), 'BusinessSectorId': sectorId},
      header: {
        'Authorization': 'Bearer ${SharedPref.getToken()}',
        'Accept': 'application/json',
      },
    );
    return (res.data['data'] as List? ?? []).cast<Map>();
  }

  /// مأموريات قطاع واحد في يوم [day] بس (لكل السواقين)، كـ JSON خام.
  /// بيرمي exception لو الطلب فشل.
  static Future<List<Map>> sectorDay(DateTime day, int sectorId) async {
    final d = DateTime(day.year, day.month, day.day);
    final rows = await _fetch(d, d, sectorId);
    return rows.where((r) {
      final m = DateTime.tryParse('${r['casualMissionDate']}');
      return m != null && DateTime(m.year, m.month, m.day) == d;
    }).toList();
  }

  /// كل المأموريات (لكل السواقين وكل القطاعات) اللي بدايتها من [from] لحد [to]،
  /// كـ JSON خام. null لو كل الطلبات فشلت.
  static Future<List<Map>?> allBetween(DateTime from, DateTime to) async {
    final f = DateTime(from.year, from.month, from.day);
    final t = DateTime(to.year, to.month, to.day);
    var failures = 0;
    final results = await Future.wait([
      for (final s in _sectorIds)
        // بنعلّم كل صف بالقطاع اللي جه منه (_sector) لأن الـ FMS بيرجّع BusinessSectorID فاضي
        _fetch(f, t, s)
            .then((rows) => [for (final r in rows) {...r, '_sector': s}])
            .catchError((Object e) {
          failures++;
          debugPrint('MISSIONS DAY sector $s ERROR: $e');
          return <Map>[];
        }),
    ]);
    if (failures == _sectorIds.length) return null;
    final byId = <int, Map>{};
    for (final r in results.expand((x) => x)) {
      byId[(r['id'] as num?)?.toInt() ?? -byId.length - 1] = r;
    }
    // السيرفر ممكن يرجّع أيام برّه الفترة: بنسيب اللي جوّاها بس
    return byId.values.where((r) {
      final m = DateTime.tryParse('${r['casualMissionDate']}');
      if (m == null) return false;
      final d = DateTime(m.year, m.month, m.day);
      return !d.isBefore(f) && !d.isAfter(t);
    }).toList();
  }

  /// مأموريات السواق (برقم الموظف) في الفترة [from]..[to]، null لو الطلب فشل.
  static Future<List<CasualMissionRow>?> get(String employeeNo, DateTime from, DateTime to) async {
    try {
      var failures = 0;
      final results = await Future.wait([
        for (final s in _sectorIds)
          _fetch(from, to, s).catchError((Object e) {
            failures++;
            debugPrint('MISSIONS sector $s ERROR: $e');
            return <Map>[];
          }),
      ]);
      if (failures == _sectorIds.length) return null;
      final byId = <int, Map>{};
      for (final r in results.expand((x) => x)) {
        byId[(r['id'] as num?)?.toInt() ?? byId.length] = r;
      }
      final rows = byId.values.toList();
      debugPrint('MISSIONS ${_fmt(from)} -> ${_fmt(to)} | me="$employeeNo" | rows=${rows.length} '
          'employees=${rows.map((e) => e['employeeNo']).toSet()}');
      final mine = rows
          .where((e) => e['employeeNo']?.toString().trim() == employeeNo.trim())
          .map(CasualMissionRow.fromJson)
          .where((m) => m.date == null || (!m.date!.isBefore(from) && m.date!.isBefore(to.add(const Duration(days: 1)))))
          .toList()
        ..sort((a, b) => (b.date ?? DateTime(0)).compareTo(a.date ?? DateTime(0)));
      return mine;
    } catch (e) {
      debugPrint('MISSIONS ERROR employeeNo="$employeeNo": $e');
      return null;
    }
  }
}

class MissionsDetailsScreen extends StatefulWidget {
  const MissionsDetailsScreen({super.key, required this.start, required this.end, required this.month});

  final DateTime start, end;
  final String month;

  @override
  State<MissionsDetailsScreen> createState() => _MissionsDetailsScreenState();
}

class _MissionsDetailsScreenState extends State<MissionsDetailsScreen> {
  static const _blue = Color(0xFF2563EB);
  static const _green = Color(0xFF10B981);

  late Future<List<CasualMissionRow>?> _future = _load();

  Future<List<CasualMissionRow>?> _load() =>
      MissionsRepo.get(SharedPref.getUser()?.userName ?? '', widget.start, widget.end);

  static String _d(DateTime? d) => d == null
      ? '-'
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _money(double v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2)} ج.م';

  static Color _typeColor(String t) {
    switch (t) {
      case 'صيانة':
        return const Color(0xFFF59E0B);
      case 'مرور':
        return const Color(0xFFEF4444);
      default:
        return _blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.textTheme.bodyMedium?.color ?? Colors.black87;
    final muted = textColor.withValues(alpha: 0.6);

    Widget stat(IconData icon, String label, String value) => Expanded(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(height: 8),
            FittedBox(
                child: Text(value,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800))),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
          ]),
        );

    Widget chip(IconData icon, String text, Color c) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        );

    Widget card(int i, CasualMissionRow m) {
      final c = _typeColor(m.type);
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 350 + (i > 8 ? 8 : i) * 80),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) =>
            Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: child)),
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: c.withValues(alpha: 0.18), blurRadius: 14, offset: const Offset(0, 5))],
          ),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(gradient: LinearGradient(colors: [c.withValues(alpha: 0.75), c])),
              child: Row(children: [
                const Icon(Icons.assignment_turned_in_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(m.type.isEmpty ? 'مأمورية' : m.type,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.event, color: Colors.white, size: 13),
                    const SizedBox(width: 4),
                    Text(_d(m.date),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.pin_outlined, size: 17, color: c),
                  const SizedBox(width: 6),
                  Text('رقم السيارة', style: TextStyle(fontSize: 11, color: muted)),
                  const SizedBox(width: 8),
                  Text(m.plate.isEmpty ? '-' : m.plate,
                      style: TextStyle(fontSize: 14, color: textColor, fontWeight: FontWeight.w800)),
                ]),
                if (m.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.notes_rounded, size: 17, color: c),
                    const SizedBox(width: 6),
                    Expanded(child: Text(m.notes, style: TextStyle(fontSize: 13, color: textColor))),
                  ]),
                ],
                const SizedBox(height: 12),
                Divider(height: 1, color: muted.withValues(alpha: 0.25)),
                const SizedBox(height: 12),
                Row(children: [
                  chip(Icons.timelapse_rounded, '${m.days} يوم', _blue),
                  const Spacer(),
                  chip(Icons.payments_rounded, _money(m.total), _green),
                ]),
              ]),
            ),
          ]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('تفاصيل المأموريات'),
          Text('${_d(widget.start)}  ←  ${_d(widget.end)}', style: TextStyle(fontSize: 12, color: muted)),
        ]),
      ),
      body: FutureBuilder<List<CasualMissionRow>?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data;
          if (list == null) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('حصلت مشكلة في تحميل المأموريات'),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () {
                      final f = _load();
                      setState(() {
                        _future = f;
                      });
                    }, child: const Text('حاول تاني')),
              ]),
            );
          }
          if (list.isEmpty) {
            return Center(child: Text('لا توجد مأموريات في هذا الشهر', style: TextStyle(color: textColor)));
          }
          final days = list.fold<int>(0, (a, m) => a + m.days);
          final total = list.fold<double>(0, (a, m) => a + m.total);
          return Directionality(
            textDirection: TextDirection.rtl,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 20),
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [BoxShadow(color: _blue.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
                  ),
                  child: Row(children: [
                    stat(Icons.assignment_rounded, 'عدد المأموريات', '${list.length}'),
                    stat(Icons.timelapse_rounded, 'إجمالي الأيام', '$days'),
                    stat(Icons.account_balance_wallet_rounded, 'إجمالي القيمة', _money(total)),
                  ]),
                ),
                for (var i = 0; i < list.length; i++) card(i, list[i]),
              ],
            ),
          );
        },
      ),
    );
  }
}
