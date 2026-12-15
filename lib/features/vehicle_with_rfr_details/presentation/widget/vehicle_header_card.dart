import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:qr_code/core/app_colors/app_colors.dart';
import 'package:qr_code/core/app_styles/app_styles.dart';
import 'package:qr_code/core/widget/snack_bar.dart';
import 'package:qr_code/features/home/widget/theme.dart';
import 'package:shimmer/shimmer.dart';
import '../cubit/rfr_cubit/rfr_vehicle_state.dart';
import '../cubit/vehicle_details_cubit/vehicle_details_cubit.dart';
import '../cubit/vehicle_details_cubit/vehicle_details_state.dart';

/// شيمر بنفس شكل الكارت (نفس الهوامش والارتفاع التقريبي): عنوان صغير، لوحة، حالة.
class _HeaderShimmer extends StatelessWidget {
  const _HeaderShimmer();

  Widget _bar(double w, double h, Color c, {double r = 8}) => Container(
        width: w,
        height: h,
        decoration:
            BoxDecoration(color: c, borderRadius: BorderRadius.circular(r)),
      );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? Colors.grey.shade800 : Colors.grey.shade300;
    final highlight = dark ? Colors.grey.shade700 : Colors.grey.shade100;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Shimmer.fromColors(
        baseColor: base,
        highlightColor: highlight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _bar(70, 12, Colors.white),
            const SizedBox(height: 10),
            _bar(double.infinity, 34, Colors.white),
            const SizedBox(height: 10),
            _bar(90, 22, Colors.white, r: 20),
          ],
        ),
      ),
    );
  }
}

/// كارت العربية في أول الصفحة: لوحة العربية بشكل كبير وحالتها (شغالة / ليها بلاغ).
class VehicleHeaderCard extends StatelessWidget {
  const VehicleHeaderCard({super.key,required this.colorCont,required this.text,required this.colorText});
  final Color colorCont;
  final Color colorText;
  final String text;

  Widget _hero(BuildContext context,
      {required String plate, String? subtitle, String? statusText, Color? statusColor}) {
    final label = statusText ?? text;
    final accent = statusColor ?? colorText;
    final theme = Theme.of(context);
    final textColor = theme.textTheme.bodyLarge?.color;
    final mutedColor = theme.textTheme.bodyMedium?.color;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        color: theme.focusColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // شريط لون الحالة على الجنب (أخضر: شغالة / أحمر: ليها بلاغ)
            Container(width: 6, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 6, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.local_shipping_rounded, color: AppColors.purpleColor, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          'عربيتي',
                          style: AppStyles.semiBold.copyWith(color: mutedColor, fontSize: 12),
                        ),
                        const Spacer(),
                        const SizedBox(
                          height: 30,
                          width: 30,
                          child: FittedBox(child: ThemeIcon()),
                        ),
                      ],
                    ),
                    // لوحة العربية في مربع بإطار، زي اللوحة الحقيقية
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 10),
                      margin: const EdgeInsetsDirectional.only(end: 6),
                      decoration: BoxDecoration(
                        border: Border.all(color: textColor ?? AppColors.borderColor, width: 1.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        plate,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppStyles.bold.copyWith(color: textColor, fontSize: 18, letterSpacing: 1),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(label, style: AppStyles.bold.copyWith(color: accent, fontSize: 12)),
                            ],
                          ),
                        ),
                        if (subtitle != null && subtitle.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppStyles.semiBold.copyWith(color: mutedColor, fontSize: 13),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<VehicleDetailsCubit, VehicleDetailState>(
      listener: (context, state) {
        if (state is RfrVehicleFailState) {
          showToast(context, "يوجد خطأ", StateType.error);
        }
      },
      builder: (context, state) {
        if (state is VehicleDetailInitState ||
            state is VehicleDetailLoadingState) {
          return const _HeaderShimmer();
        }
        if (state is VehicleDetailEmptyState) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text("لا يوجد بيانات لهذة العربية"),
          );
        }
        if (state is VehicleDetailSuccessState) {
          if (state.data.isEmpty) {
            return const Center(child: Text("لا توجد بيانات لهذه العربية"));
          }
          final vehicle = state.data.first;
          // لو على العربية بلاغ: بنعرض حالته (Opened / Active) ورقمه.
          final vRfr = state.vehicleRfr;
          if (vRfr != null) {
            final serial = (vRfr.record.serialNo ?? '').trim();
            return _hero(
              context,
              plate: vehicle.licensePlate,
              subtitle: serial.isEmpty ? null : 'رقم البلاغ $serial',
              statusText: switch (vRfr.phase) {
                RfrPhase.active => 'Active',
                RfrPhase.closed => 'Closed',
                RfrPhase.opened => 'Opened',
              },
              statusColor: switch (vRfr.phase) {
                RfrPhase.active => AppColors.redColor,
                RfrPhase.closed => const Color(0xFF16A34A),
                RfrPhase.opened => const Color(0xFFF59E0B),
              },
            );
          }
          return _hero(
            context,
            plate: vehicle.licensePlate,
            subtitle: state.recentlyClosed
                ? 'تم قفل البلاغ ${state.closedSerial}'.trim()
                : vehicle.vehicleBrandNameEn,
            statusText: state.recentlyClosed ? 'Closed' : null,
            statusColor:
                state.recentlyClosed ? const Color(0xFF16A34A) : null,
          );
        }
        if (state is VehicleRfrSuccessState) {
          if (state.data.isEmpty) {
            return const Center(child: Text("لا توجد بيانات لهذه العربية"));
          }
          // الحالة من مرحلة البلاغ في الـ FMS: Opened / Active
          final phase = state.phase;
          return _hero(
            context,
            plate: state.data.first.vehiclePlateNumber ?? "",
            subtitle: (state.data.first.serialNo ?? '').isEmpty
                ? null
                : 'رقم البلاغ ${state.data.first.serialNo}',
            statusText: switch (phase) {
              RfrPhase.active => 'Active',
              RfrPhase.closed => 'Closed',
              RfrPhase.opened => 'Opened',
            },
            statusColor: switch (phase) {
              RfrPhase.active => AppColors.redColor,
              RfrPhase.closed => const Color(0xFF16A34A),
              RfrPhase.opened => const Color(0xFFF59E0B),
            },
          );
        }
        return const SizedBox();
      },
    );
  }
}
