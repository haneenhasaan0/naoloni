import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../data/repo/trips_repo.dart';

/// نقلة واحدة (من Trip/Search).
class TipperTrip {
  TipperTrip({
    required this.tripId,
    required this.tripName,
    required this.vehiclePlate,
    required this.trailerPlate,
    required this.driverName,
    required this.start,
    required this.project,
    required this.status,
    required this.statusGroup,
    required this.salesOrder,
    required this.packingSlip,
  });

  final int tripId;
  final String tripName, vehiclePlate, trailerPlate, driverName, project, status, statusGroup, salesOrder, packingSlip;
  final DateTime? start;
}

class TipperTripsRepo {
  static String _d2(int n) => n.toString().padLeft(2, '0');
  static String _fmt(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_d2(d.month)}-${_d2(d.day)}';

  /// توحيد الاسم للمقارنة: مسافات، وهمزات الألف، والياء/الألف المقصورة، والتاء المربوطة، والتشكيل.
  static String _norm(String s) => s
      .replaceAll(RegExp(r'[ً-ْـ]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// كاش بالـ Future: كارت العدد في صفحة الشهر وشاشة التفاصيل بيشاركوا نفس الطلب.
  /// لو الطلب فشل، بنمسحه من الكاش عشان "حاول تاني" يسأل السيرفر من جديد.
  static final Map<String, Future<List<TipperTrip>?>> _cache = {};

  static Future<List<TipperTrip>?> get(String driverName, DateTime start, DateTime end) {
    final key = '${_norm(driverName)}|${_fmt(start)}|${_fmt(end)}';
    final f = _cache.putIfAbsent(key, () => _load(driverName, start, end));
    f.then((v) {
      if (v == null) _cache.remove(key);
    });
    return f;
  }

  /// نقلات السواق في الفترة، بريكويست واحد على Trip/Search، null لو الطلب فشل.
  static Future<List<TipperTrip>?> _load(String driverName, DateTime start, DateTime end) async {
    final driver = _norm(driverName);
    final response = await TripsRepo.getTRipDetails(_fmt(start), _fmt(end));
    if (response == null) return null;
    final all = response.data.where((e) => !e.isDeleted).toList();
    final mine = all.where((e) => _norm(e.driverName ?? '') == driver).toList();
    debugPrint('TRIPS driver="$driver" ${_fmt(start)}->${_fmt(end)} serverRows=${response.data.length} '
        'mine=${mine.length}'
        '${mine.isEmpty && all.isNotEmpty ? ' sampleNames=${all.take(5).map((e) => _norm(e.driverName ?? '')).toSet()}' : ''}');
    final byId = <int, TipperTrip>{
      for (final e in mine)
        e.tripId: TipperTrip(
          tripId: e.tripId,
          tripName: e.tripName,
          vehiclePlate: e.vehiclePlateNumber,
          trailerPlate: e.trailerPlateNumber,
          driverName: e.driverName ?? '',
          start: e.startDate,
          project: (e.projectNameAr ?? '').trim().isNotEmpty ? e.projectNameAr!.trim() : e.projectNameEn.trim(),
          status: e.tripStatusAr,
          statusGroup: e.statusGroupAr,
          salesOrder: e.salesOrderId ?? '',
          packingSlip: e.packingSlip ?? '',
        ),
    };
    return byId.values.toList()..sort((a, b) => (b.start ?? DateTime(0)).compareTo(a.start ?? DateTime(0)));
  }
}

/// تفاصيل النقلات: كارت لكل نقلة.
class TipperTripsView extends StatefulWidget {
  const TipperTripsView({super.key, required this.start, required this.end, required this.driverName});

  final DateTime start, end;
  final String driverName;

  @override
  State<TipperTripsView> createState() => _TipperTripsViewState();
}

class _TipperTripsViewState extends State<TipperTripsView> {
  static const _blue = Color(0xFF2563EB);
  static const _sky = Color(0xFF38BDF8);

  late Future<List<TipperTrip>?> _future = _load();

  Future<List<TipperTrip>?> _load() => TipperTripsRepo.get(widget.driverName, widget.start, widget.end);

  static String _dt(DateTime? d) => d == null
      ? '-'
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  static String _tm(DateTime? d) => d == null
      ? ''
      : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.textTheme.bodyMedium?.color ?? Colors.black87;
    final muted = textColor.withValues(alpha: 0.6);

    Widget field(IconData icon, String label, String value, {bool bold = false}) => Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 17, color: _blue),
            const SizedBox(width: 6),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontSize: 11, color: muted)),
                const SizedBox(height: 1),
                Text(value.trim().isEmpty ? '-' : value.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, color: textColor, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
              ]),
            ),
          ]),
        );

    Widget card(int i, TipperTrip t) => TweenAnimationBuilder<double>(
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
              boxShadow: [BoxShadow(color: _blue.withValues(alpha: 0.16), blurRadius: 14, offset: const Offset(0, 5))],
            ),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [_sky, _blue])),
                child: Row(children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                    child: Text('${i + 1}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('كود الرحلة ${t.tripId}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                  if (t.statusGroup.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                      child: Text(t.statusGroup,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  Row(children: [
                    field(Icons.badge_outlined, 'اسم الرحلة', t.tripName, bold: true),
                    const SizedBox(width: 10),
                    field(Icons.event_outlined, 'تاريخ البدء', '${_dt(t.start)}  ${_tm(t.start)}'),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    field(Icons.folder_outlined, 'المشروع', t.project),
                    const SizedBox(width: 10),
                    field(Icons.flag_outlined, 'الحالة', t.status, bold: true),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    field(Icons.pin_outlined, 'رقم السيارة', t.vehiclePlate, bold: true),
                    const SizedBox(width: 10),
                    field(Icons.rv_hookup_rounded, 'المقطورة', t.trailerPlate),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    field(Icons.receipt_long_outlined, 'أمر البيع', t.salesOrder),
                    const SizedBox(width: 10),
                    field(Icons.inventory_2_outlined, 'إذن الشحن', t.packingSlip),
                  ]),
                ]),
              ),
            ]),
          ),
        );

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
                  style: TextStyle(color: muted, fontSize: 14, fontWeight: FontWeight.w600)),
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
                  setState(() {
                    _future = f;
                  });
                },
                child: const Text('حاول تاني'),
              ),
            ]),
          );
        }
        if (list.isEmpty) {
          return Center(child: Text('لا توجد نقلات في هذا الشهر', style: TextStyle(color: textColor)));
        }
        return Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 20),
            children: [
              for (var i = 0; i < list.length; i++) card(i, list[i]),
            ],
          ),
        );
      },
    );
  }
}
