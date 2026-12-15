import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/widget/snack_bar.dart';
import 'package:shimmer/shimmer.dart';
import 'package:qr_code/features/vehicles/data/repo/vehicle_mission_repo.dart';
import '../../vehicle_with_rfr_details/data/model/rfr_vehicle_details.dart';
import '../../vehicle_with_rfr_details/data/repo/vehicle_mission_info_repo.dart';
import '../../vehicle_with_rfr_details/presentation/cubit/rfr_cubit/rfr_vehicle_cubit.dart';
import '../../vehicle_with_rfr_details/presentation/cubit/rfr_cubit/rfr_vehicle_state.dart';
import '../../vehicle_with_rfr_details/presentation/widget/specification_card.dart';

class SpecificationsGrid extends StatelessWidget {
  const SpecificationsGrid({super.key, required this.plateNumber});
  final String plateNumber;

  static String? _s(Object? v) {
    final t = v?.toString().trim();
    return (t == null || t.isEmpty || t == 'null') ? null : t;
  }

  static const _noRfrText = 'مش عليها بلاغ';

  /// حالة البلاغ: Active أو Opened، ولو Closed بنرجّع "مش عليها بلاغ".
  /// أمر الورشة بيحدد من workOrderStatus (1 Active، 2 Closed، 3 Opened)،
  /// وبلاغ الـ RFR من status (Open / Closed).
  static String? _rfrState(Datum d) {
    switch (d.workOrderStatus) {
      case 1:
        return 'Active';
      case 2:
        return _noRfrText;
      case 3:
        return 'Opened';
    }
    switch (_s(d.status)?.toLowerCase()) {
      case 'open':
      case 'opened':
        return 'Opened';
      case 'active':
        return 'Active';
      case 'closed':
        return _noRfrText;
    }
    return _s(d.status);
  }

  static String? _num(double? v) {
    if (v == null) return null;
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (BuildContext context) {
        return RfrVehicleCubit()..getVehicleDetails(plateNumber);
      },
      child: Builder(
        builder: (context) {
          return BlocConsumer<RfrVehicleCubit, RfrVehicleState>(
            listener: (context,state){
              if(state is RfrVehicleFailState){
                showToast(context, state.errorMsg,StateType.error);
              }
            },
            builder: (context, state) {
              if (state is RfrVehicleInitState ||
                  state is RfrVehicleLoadingState) {
                return const SpecificationsShimmer();
              } else if (state is RfrVehicleSuccessState) {
                if (state.data.isEmpty) {
                  return const Text('مفيش بيانات للعربية');
                }
                final vehicle = state.data.first;
                final rfrState = _rfrState(vehicle);
                // لو مقفول مفيش بلاغ، فمنخفيش رقم البلاغ القديم.
                final hasRfr = rfrState != _noRfrText;
                return VehicleInfoGrid(
                  vehicleId: vehicle.vehicleId,
                  plate: vehicle.vehiclePlateNumber,
                  before: [
                    if (hasRfr) ('رقم البلاغ', _s(vehicle.serialNo)),
                    ('حالة البلاغ', rfrState),
                    ('قراية العداد', _num(vehicle.vehicleKm)),
                  ],
                  project: _s(vehicle.projectNameAr) ?? _s(vehicle.projectNameEn),
                  trailerPlate: _s(vehicle.trailerPlateNumber),
                  showSalesOrder: true,
                );
              }
              return SizedBox();
            },
          );
        },
      ),
    );
  }
}

/// شيمر تحميل صفحة العربية: عنوان وكروت بنفس شكل كروت التفاصيل (عمودين).
class SpecificationsShimmer extends StatelessWidget {
  const SpecificationsShimmer({super.key, this.rows = 3});
  final int rows;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? Colors.grey.shade800 : Colors.grey.shade300;
    final highlight = dark ? Colors.grey.shade700 : Colors.grey.shade100;
    Widget box(double h, {double? w, double r = 16}) => Container(
          height: h,
          width: w,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(r),
          ),
        );
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: highlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          box(18, w: 110, r: 8),
          const SizedBox(height: 12),
          for (var i = 0; i < rows; i++) ...[
            Row(
              children: [
                Expanded(child: box(84)),
                const SizedBox(width: 12),
                Expanded(child: box(84)),
              ],
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// كروت تفاصيل العربية: [before] + المشروع + لوحة التريلا. لو المشروع أو لوحة
/// التريلا ناقصين بنكمّلهم من مأمورية العربية. الحقول الفاضية بتتشال.
class VehicleInfoGrid extends StatefulWidget {
  const VehicleInfoGrid({
    super.key,
    required this.vehicleId,
    this.plate,
    required this.before,
    this.project,
    this.trailerPlate,
    this.trailerFallback,
    this.showSalesOrder = false,
  });

  /// true لما العربية عليها RFR (شاشة RFR): بنعرض رقم أمر البيع بتاعه.
  final bool showSalesOrder;

  final int? vehicleId;
  final String? plate;
  final List<(String, String?)> before;
  final String? project;
  final String? trailerPlate;

  /// نص بيظهر في خانة التريلا لو مفيش لوحة (مثلًا "متوصّلة" / "لا يوجد").
  final String? trailerFallback;

  @override
  State<VehicleInfoGrid> createState() => _VehicleInfoGridState();
}

class _VehicleInfoGridState extends State<VehicleInfoGrid> {
  String? _project;
  String? _trailer;
  String? _driver1;
  String? _driver2;
  String? _salesOrder;
  VehicleLicenseInfo? _license;

  @override
  void initState() {
    super.initState();
    _project = widget.project;
    _trailer = widget.trailerPlate;
    final id = widget.vehicleId;
    if (id != null) {
      VehicleMissionInfoRepo.getByVehicleId(id).then((info) {
        if (!mounted || info == null) return;
        setState(() {
          _driver1 = info.driver1;
          _driver2 = info.driver2;
          _salesOrder = info.salesOrder;
          _trailer = info.trailerPlate ?? _trailer;
        });
      });
    }
    if (id != null) {
      VehicleMissionRepo.getLicenseInfo(id).then((l) {
        if (!mounted) return;
        setState(() => _license = l);
      });
    }
    if (id != null && (_project == null || _trailer == null)) {
      VehicleMissionRepo.getExtras(id, plate: widget.plate).then((e) {
        if (!mounted) return;
        setState(() {
          _project ??= e.project;
          _trailer ??= e.trailerPlate;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = <(String, String?)>[
      ...widget.before,
      // أمر البيع بيظهر بس لو العربية عليها RFR
      if (widget.showSalesOrder) ('رقم أمر البيع', _salesOrder),
      ('السواق الأول', _driver1),
      ('السواق التاني', _driver2),
      ('المقطورة', _trailer ?? widget.trailerFallback),
      ('تاريخ إصدار الرخصة', _license?.issued),
      ('تاريخ انتهاء الرخصة', _license?.expiry),
    ].where((f) => f.$2 != null).toList();

    Widget card(int i) {
      final (icon, color) = _style(fields[i].$1);
      // ظهور تدريجي: كل كارت يطلع بعد اللي قبله
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 350 + i * 120),
        curve: Curves.easeOutCubic,
        builder: (_, v, c) => Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: c),
        ),
        child: SpecificationCard(
          label: fields[i].$1,
          value: fields[i].$2!,
          icon: icon,
          accent: color,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'تفاصيل العربية',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < fields.length; i += 2) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: card(i)),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < fields.length ? card(i + 1) : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  /// أيقونة ولون كل معلومة.
  static (IconData, Color) _style(String label) {
    if (label.contains('أمر البيع')) return (Icons.confirmation_number_outlined, AppColors.purpleColor);
    if (label.contains('السواق')) return (Icons.person_outline_rounded, const Color(0xFFF59E0B));
    if (label.contains('حالة')) return (Icons.flag_rounded, AppColors.purpleColor);
    if (label.contains('بلاغ')) return (Icons.receipt_long_rounded, AppColors.redColor);
    if (label.contains('العداد')) return (Icons.speed_rounded, AppColors.purpleColor);
    if (label.contains('المشروع')) return (Icons.work_outline_rounded, const Color(0xFFF59E0B));
    if (label.contains('انتهاء')) return (Icons.event_busy_rounded, AppColors.redColor);
    if (label.contains('إصدار الرخصة')) return (Icons.event_available_rounded, AppColors.purpleColor);
    if (label.contains('جهة')) return (Icons.apartment_rounded, const Color(0xFFF59E0B));
    return (Icons.rv_hookup_rounded, AppColors.greenColor);
  }
}
