import 'package:flutter/material.dart';

import '../../../../core/app_colors/app_colors.dart';
import '../../../options/presentation/screen/trips_monthly_screen/presentation/widget/tipper_trips_view.dart';
import 'custom_container.dart';

/// عدد النقلات: نفس نقلات تفاصيل النقلات (نفس الـ endpoint ونفس الفترة).
class NoOfTripsWidget extends StatelessWidget {
  const NoOfTripsWidget({super.key, required this.driverName, required this.end, required this.start});
  final DateTime start, end;
  final String driverName;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<TipperTrip>?>(
      future: TipperTripsRepo.get(driverName, start, end),
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final trips = snap.data;
        return CustomContainer(
          color: AppColors.purpleColor,
          icon: Icons.local_shipping,
          iconColor: Colors.white,
          text1: "النقلات",
          text2: loading ? '...' : (trips == null ? '-' : trips.length.toString()),
        );
      },
    );
  }
}
