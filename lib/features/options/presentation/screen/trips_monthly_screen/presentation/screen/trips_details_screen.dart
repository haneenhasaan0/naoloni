import 'package:flutter/material.dart';

import '../widget/tipper_trips_view.dart';

/// تفاصيل نقلات السواق في الشهر، من Tippers/SearchTripTipper.
class TripsDetailsScreen extends StatelessWidget {
  const TripsDetailsScreen({
    super.key,
    required this.start,
    required this.end,
    required this.driverName,
  });

  final DateTime start;
  final DateTime end;
  final String driverName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل النقلات')),
      body: TipperTripsView(start: start, end: end, driverName: driverName),
    );
  }
}
