import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/app_styles/app_styles.dart';
import 'package:qr_code/features/vehicles/data/repo/vehicle_trip_repo.dart';

enum _TripStep { idle, started }

/// كارت الرحلة: "وصلت مكان التحميل" ← "بداية رحلة" ← "شغالة" (من الـ FMS).
/// الرحلة بتخلص من الـ FMS، وأول ما تخلص أو تتمسح الكارت يرجع لـ
/// "وصلت مكان التحميل" عشان رحلة جديدة.
/// بيظهر للعربية اللي مش عليها RFR بس.
class TripCard extends StatefulWidget {
  const TripCard({super.key, required this.vehicleId, this.plate});
  final int vehicleId;
  final String? plate;

  @override
  State<TripCard> createState() => _TripCardState();
}

class _TripCardState extends State<TripCard> {
  _TripStep _step = _TripStep.idle;
  DateTime? _startedAt;

  CurrentTrip? _trip; // الرحلة من النظام
  bool _checking = false;
  /// العربية سجّلت الوصول لمكان التحميل النهارده (Arrive في شاشة الـ Tipper)؟
  /// لازم قبل "ابدأ الرحلة".
  bool _arrived = false;
  String? _notice; // رسالة تحت الزرار لو الرحلة لسه ما بدأتش / الطلب فشل

  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _checkFms();
    // نبص على الـ FMS كل 30 ثانية: لو الرحلة خلصت أو اتمسحت، أو حد علّم/شال
    // ARRIVE بإيده في شاشة الـ Tipper، الكارت يتغيّر معاه.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _checkFms(silent: true));
  }

  /// بنسأل الـ FMS: العربية عليها رحلة شغالة؟ لو أيوه الكارت بيبقى "شغالة".
  /// [silent]: من غير loading (للمتابعة الدورية).
  Future<void> _checkFms({bool fromButton = false, bool silent = false}) async {
    if (_checking) return;
    if (!silent) {
      setState(() {
        _checking = true;
        _notice = null;
      });
    }
    final res = await VehicleTripRepo.currentTrip(widget.vehicleId);
    // الرحلة شغالة: "وصلت مكان التحميل" بتاعها خلاص اتستهلك
    if (res?.found == true) await VehicleTripRepo.clearArrival(widget.vehicleId);
    // الرحلة كانت شغالة واتمسحت أو خلصت من الـ FMS: نبدأ من الأول بـ "وصلت مكان التحميل"
    final tripGone = _step == _TripStep.started && res != null && !res.found;
    if (tripGone) await VehicleTripRepo.clearArrival(widget.vehicleId);
    // مفيش رحلة شغالة: نشوف العربية وصلت مكان التحميل ولا لسه
    final arrival = res != null && !res.found && !tripGone
        ? await VehicleTripRepo.arrivalState(widget.vehicleId)
        : null;
    if (!mounted) return;
    // زرار اتداس والمتابعة الدورية شغالة: نسيب الزرار يكمّل
    if (silent && _checking) return;
    setState(() {
      _checking = false;
      if (res?.found == true || tripGone) _arrived = false;
      if (arrival != null) _arrived = arrival.arrived;
      if (res == null) {
        if (fromButton) _notice = 'مقدرناش نوصل للنظام، جرّب تاني';
        return;
      }
      if (res.found) {
        _trip = res.trip;
        _step = _TripStep.started;
        _startedAt = res.trip!.startDate ?? DateTime.now();
      } else {
        _trip = null;
        if (_step == _TripStep.started) _step = _TripStep.idle;
        if (fromButton) _notice = 'لسه مفيش رحلة متسجّلة للعربية دي على النظام';
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  static String _time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// اليوم + التاريخ + الساعة، مثلًا: الثلاثاء 24/11/2026 - 14:39
  static String _dayDateTime(DateTime d) {
    const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
    final date =
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return '${days[d.weekday - 1]} $date - ${_time(d)}';
  }

  /// "ابدأ الرحلة": لو الـ FMS فيه رحلة شغالة للعربية بنعرضها، وإلا بنبدأ رحلة
  /// جديدة (Trip/Add) وبعدها نسأل الـ FMS تاني عشان الكارت يبقى "شغالة".
  Future<void> _start() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _notice = null;
    });
    final existing = await VehicleTripRepo.currentTrip(widget.vehicleId);
    if (!mounted) return;
    if (existing == null) {
      setState(() {
        _checking = false;
        _notice = 'مقدرناش نوصل للنظام، جرّب تاني';
      });
      return;
    }
    if (!existing.found) {
      final err = await VehicleTripRepo.startTrip(widget.vehicleId, plate: widget.plate);
      if (!mounted) return;
      if (err != null) {
        setState(() {
          _checking = false;
          _notice = err;
        });
        return;
      }
    }
    setState(() => _checking = false);
    await _checkFms(fromButton: true);
  }

  /// "وصلت مكان التحميل": بيعلّم Arrive في شاشة الـ Tipper، وبعدها يظهر "ابدأ الرحلة".
  Future<void> _arrive() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _notice = null;
    });
    final err = await VehicleTripRepo.markArrived(widget.vehicleId);
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (err == null) {
        _arrived = true;
      } else {
        _notice = err;
      }
    });
  }

  /// الرحلة اتعملت بس "بداية رحلة" ما اتسجّلتش: نجرّب تاني.
  Future<void> _retryBegin() async {
    final id = _trip?.tripId;
    if (_checking || id == null || id <= 0) return;
    setState(() {
      _checking = true;
      _notice = null;
    });
    final err = await VehicleTripRepo.markBegin(id);
    if (!mounted) return;
    setState(() => _checking = false);
    if (err != null) {
      setState(() => _notice = err);
      return;
    }
    await _checkFms();
  }

  Widget _primaryButton(String label, IconData icon, VoidCallback onTap, Color color) =>
      SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: onTap,
          icon: Icon(icon),
          label: Text(label, style: AppStyles.bold.copyWith(color: Colors.white)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyLarge?.color;
    final muted = theme.textTheme.bodyMedium?.color;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.focusColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.route_rounded, color: AppColors.purpleColor),
              const SizedBox(width: 8),
              Text('الرحلة',
                  style: AppStyles.bold.copyWith(color: textColor, fontSize: 16)),
              const Spacer(),
              if (_step == _TripStep.started) _chip('شغالة', AppColors.greenColor),
            ],
          ),
          const SizedBox(height: 12),
          if (_step == _TripStep.idle) ...[
            Text(
                _arrived
                    ? 'وصلت مكان التحميل. اضغط "بداية رحلة" لما تتحرك.'
                    : 'اضغط "وصلت مكان التحميل" أول ما توصل.',
                style: TextStyle(color: muted, height: 1.5)),
            const SizedBox(height: 12),
            _checking
                ? const Center(child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator()))
                : _arrived
                    ? _primaryButton('بداية رحلة', Icons.play_arrow_rounded, _start,
                        AppColors.purpleColor)
                    : _primaryButton('وصلت مكان التحميل', Icons.place_rounded, _arrive,
                        AppColors.greenColor),
            if (_notice != null) ...[
              const SizedBox(height: 8),
              Text(_notice!,
                  style: TextStyle(color: AppColors.redColor, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ] else if (_step == _TripStep.started &&
              _trip != null &&
              !VehicleTripRepo.isBegin(_trip!.status) &&
              _trip!.statusAr.trim().isEmpty) ...[
            // الرحلة اتعملت في الـ FMS بس من غير حالة: لازم "بداية رحلة" الأول
            Text('الرحلة ${_trip!.tripName} اتعملت بس لسه "بداية رحلة" ما اتسجّلتش.',
                style: TextStyle(color: muted, height: 1.5)),
            const SizedBox(height: 12),
            _checking
                ? const Center(child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator()))
                : _primaryButton('بداية رحلة', Icons.play_arrow_rounded, _retryBegin,
                    AppColors.purpleColor),
            if (_notice != null) ...[
              const SizedBox(height: 8),
              Text(_notice!,
                  style: TextStyle(color: AppColors.redColor, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ] else if (_step == _TripStep.started) ...[
            _beginRow(textColor),
            const SizedBox(height: 8),
            Text('بدأت ${_dayDateTime(_startedAt!)}',
                style: TextStyle(color: muted)),
            if (_trip != null && _trip!.tripName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('رقم الرحلة: ${_trip!.tripName}', style: TextStyle(color: muted)),
            ],
            if (_trip != null && !VehicleTripRepo.isBegin(_trip!.status) && _trip!.statusAr.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('المرحلة: ${_trip!.statusAr}', style: TextStyle(color: muted)),
            ],
            const SizedBox(height: 8),
            // الرحلة بتخلص من الـ FMS، وأول ما تخلص الكارت يرجع لـ "وصلت مكان التحميل"
            Text('الرحلة بتخلص من النظام.', style: TextStyle(color: muted, fontSize: 12)),
          ],
        ],
      ),
    );
  }

  /// علامة "بداية رحلة" منوّرة (✓) لما الـ FMS يقول إن الرحلة بدأت.
  Widget _beginRow(Color? textColor) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.greenColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.greenColor.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(Icons.check_box_rounded, color: AppColors.greenColor),
            const SizedBox(width: 8),
            Text('بداية رحلة',
                style: AppStyles.bold.copyWith(color: AppColors.greenColor, fontSize: 14)),
          ],
        ),
      );

  Widget _chip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: AppStyles.bold.copyWith(color: color, fontSize: 12)),
      );
}
