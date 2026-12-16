import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/presentation/cubit/vehicle_details_cubit/vehicle_details_cubit.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/presentation/cubit/vehicle_details_cubit/vehicle_details_state.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/provider/app_theme_provider.dart';
import 'package:qr_code/features/details/widgets/specifications_grid.dart';
import '../../../vehicle_with_rfr_details/presentation/widget/vehicle_header_card.dart';
import '../widget/case2/case2.dart';
import '../widget/trip_card.dart';
import 'package:qr_code/features/vehicle_with_rfr_details/data/model/vehicle_details_response.dart';
class VehiclesScreen extends StatefulWidget {
  const VehiclesScreen({super.key,required this.vehicle, this.showBack = true});
  final Datum vehicle;
  final bool showBack;

  @override
  State<VehiclesScreen> createState() => _VehiclesScreenState();
}

/// إنشاء RFR على العربية، أو على المقطورة، أو بدء رحلة (واحد بس يظهر تحت التفاصيل).
enum _VehicleAction { rfrVehicle, rfrTrailer, trip }

class _VehiclesScreenState extends State<VehiclesScreen> {
  _VehicleAction? _picked;

  bool _allowed(_VehicleAction a, VehicleDetailSuccessState s) => switch (a) {
        _VehicleAction.rfrVehicle => s.canCreateOnVehicle,
        _VehicleAction.rfrTrailer => s.canCreateOnTrailer,
        _VehicleAction.trip => s.canStartTrip,
      };

  /// الاختيار الحالي لو لسه مسموح، وإلا أول اختيار متاح (null = مفيش حاجة متاحة).
  _VehicleAction? _current(VehicleDetailSuccessState s) {
    final p = _picked;
    if (p != null && _allowed(p, s)) return p;
    for (final a in _VehicleAction.values) {
      if (_allowed(a, s)) return a;
    }
    return null;
  }

  static String _phaseText(RfrPhase p) => switch (p) {
        RfrPhase.active => 'Active',
        RfrPhase.opened => 'Opened',
        RfrPhase.closed => 'Closed',
      };

  static Color _phaseColor(RfrPhase p) => switch (p) {
        RfrPhase.active => AppColors.redColor,
        RfrPhase.opened => const Color(0xFFF59E0B),
        RfrPhase.closed => const Color(0xFF16A34A),
      };

  /// كارت حالة أصل واحد (عربية / مقطورة): عليه بلاغ (وحالته) ولا لأ.
  Widget _assetStatus({
    required String title,
    required IconData icon,
    required String? plate,
    required AssetRfr? rfr,
    String? absentText,
  }) {
    final theme = Theme.of(context);
    final has = rfr != null;
    final color = has ? _phaseColor(rfr.phase) : const Color(0xFF16A34A);
    final String status;
    if (absentText != null) {
      status = absentText;
    } else if (has) {
      final serial = (rfr.record.serialNo ?? '').trim();
      status = serial.isEmpty
          ? 'عليها بلاغ - ${_phaseText(rfr.phase)}'
          : 'عليها بلاغ $serial - ${_phaseText(rfr.phase)}';
    } else {
      status = 'مش عليها بلاغ';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.focusColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.purpleColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  plate == null || plate.isEmpty ? title : '$title  ($plate)',
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  status,
                  style: TextStyle(
                      color: absentText != null
                          ? theme.textTheme.bodyMedium?.color
                          : color,
                      fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// اختيار: RFR على العربية / RFR على المقطورة / بدء رحلة.
  /// الاختيار اللي مش مسموح بيظهر باهت ومينفعش يتداس.
  Widget _actionSwitcher(VehicleDetailSuccessState s, _VehicleAction? current) {
    Widget tab(_VehicleAction a, String label, IconData icon) {
      final selected = current == a;
      final enabled = _allowed(a, s);
      final muted = Theme.of(context).textTheme.bodyMedium?.color;
      return Expanded(
        child: GestureDetector(
          onTap: enabled ? () => setState(() => _picked = a) : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.4,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: BoxDecoration(
                color: selected ? AppColors.purpleColor : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon,
                      size: 20,
                      color: selected ? Colors.white : AppColors.borderColor),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Theme.of(context).focusColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderColor),
      ),
      child: Row(
        children: [
          tab(_VehicleAction.rfrVehicle, 'بلاغ على العربية',
              Icons.build_circle_outlined),
          tab(_VehicleAction.rfrTrailer, 'بلاغ على المقطورة',
              Icons.rv_hookup_rounded),
          tab(_VehicleAction.trip, 'بدء رحلة', Icons.route_rounded),
        ],
      ),
    );
  }

  /// سبب منع الرحلة (لو واحد بس عليه بلاغ).
  String? _tripBlockedReason(VehicleDetailSuccessState s) {
    if (s.canStartTrip) return null;
    if (s.vehicleRfr != null && s.trailerRfr != null) {
      return 'العربية والمقطورة عليهم بلاغ، مينفعش تبدأ رحلة';
    }
    return s.vehicleRfr != null
        ? 'العربية عليها بلاغ، مينفعش تبدأ رحلة'
        : 'المقطورة عليها بلاغ، مينفعش تبدأ رحلة';
  }

  String? _s(Object? v) {
    final t = v?.toString().trim();
    return (t == null || t.isEmpty || t == 'null') ? null : t;
  }

  /// تفاصيل العربية (الحقول الفاضية بتتشال)
  Widget _details() {
    final v = widget.vehicle;
    return VehicleInfoGrid(
      vehicleId: v.vehicleId,
      plate: v.licensePlate,
      before: [('قراية العداد', _s(v.odometer))],
      trailerFallback: v.attachedTrailer ? 'رقم اللوحة غير متوفر' : 'لا يوجد',
    );
  }

  Widget _blockedBox(String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.redColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: AppColors.redColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _actions(VehicleDetailSuccessState s) {
    final current = _current(s);
    final tripReason = _tripBlockedReason(s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _assetStatus(
          title: 'العربية',
          icon: Icons.local_shipping_rounded,
          plate: widget.vehicle.licensePlate,
          rfr: s.vehicleRfr,
        ),
        const SizedBox(height: 10),
        _assetStatus(
          title: 'المقطورة',
          icon: Icons.rv_hookup_rounded,
          plate: s.trailerPlate,
          rfr: s.trailerRfr,
          absentText: s.hasTrailer ? null : 'مفيش مقطورة مربوطة',
        ),
        const SizedBox(height: 16),
        if (current == null)
          _blockedBox('العربية والمقطورة عليهم بلاغ، مينفعش تعمل بلاغ جديد أو تبدأ رحلة')
        else ...[
          _actionSwitcher(s, current),
          if (tripReason != null) ...[
            const SizedBox(height: 8),
            Text(
              tripReason,
              style: TextStyle(
                color: AppColors.redColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          switch (current) {
            _VehicleAction.rfrVehicle => Case2(
                key: const ValueKey('rfr-vehicle'),
                vehicle: widget.vehicle,
                assetRfr: 1,
              ),
            _VehicleAction.rfrTrailer => Case2(
                key: const ValueKey('rfr-trailer'),
                vehicle: widget.vehicle,
                assetRfr: 2,
              ),
            _VehicleAction.trip => TripCard(
                key: ValueKey('trip-${widget.vehicle.vehicleId}'),
                vehicleId: widget.vehicle.vehicleId,
                plate: widget.vehicle.licensePlate,
              ),
          },
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Provider.of<AppThemeProvider>(context); // rebuild on theme change
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        automaticallyImplyLeading: widget.showBack,
        leading: widget.showBack
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.maybePop(context),
              )
            : null,
        title: const Text('تفاصيل العربية'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VehicleHeaderCard(colorCont: AppColors.darkGreenColor, text: "شغالة", colorText: AppColors.greenColor),
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _details(),
                        const SizedBox(height: 16),
                        BlocBuilder<VehicleDetailsCubit, VehicleDetailState>(
                          builder: (context, state) {
                            if (state is VehicleDetailSuccessState) {
                              return _actions(state);
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
