import 'package:flutter/material.dart';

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
    required this.projectCode,
    required this.status,
    required this.statusGroup,
    required this.salesOrder,
    required this.packingSlip,
  });

  final int tripId;
  final String tripName, vehiclePlate, trailerPlate, driverName, project, status, statusGroup, salesOrder, packingSlip;

  /// رقم المشروع من projectIdStr (Proj-0221-0001 → 0221).
  final String projectCode;
  final DateTime? start;

  static String codeOf(String projectIdStr) =>
      RegExp(r'Proj-(\d+)', caseSensitive: false).firstMatch(projectIdStr)?.group(1) ?? projectIdStr.trim();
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
          projectCode: TipperTrip.codeOf(e.projectIdStr),
          status: e.tripStatusAr,
          statusGroup: e.statusGroupAr,
          salesOrder: e.salesOrderId ?? '',
          packingSlip: e.packingSlip ?? '',
        ),
    };
    return byId.values.toList()..sort((a, b) => (b.start ?? DateTime(0)).compareTo(a.start ?? DateTime(0)));
  }
}
