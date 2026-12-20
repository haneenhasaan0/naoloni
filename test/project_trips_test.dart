import 'package:flutter_test/flutter_test.dart';
import 'package:qr_code/features/options/presentation/screen/trips_monthly_screen/presentation/widget/project_trips_view.dart';
import 'package:qr_code/features/options/presentation/screen/trips_monthly_screen/presentation/widget/tipper_trips_view.dart';

TipperTrip trip(int id, String project, String code, int day) => TipperTrip(
      tripId: id,
      tripName: 'T-T-$id-26',
      vehiclePlate: '3296 ك ك',
      trailerPlate: '',
      driverName: 'x',
      start: DateTime(2026, 7, day),
      project: project,
      projectCode: code,
      status: '',
      statusGroup: '',
      salesOrder: 'SO-1',
      packingSlip: 'P-1',
    );

void main() {
  test('project code from projectIdStr', () {
    expect(TipperTrip.codeOf('Proj-0221-0001'), '0221');
    expect(TipperTrip.codeOf('Proj-0132'), '0132');
  });

  test('groups trips by project, most trips first', () {
    final g = ProjectTrips.group([
      trip(1, 'سلاج', '0267', 3),
      trip(2, 'كلنكر لافارج', '0221', 5),
      trip(3, 'كلنكر لافارج', '0221', 1),
    ]);
    expect(g.length, 2);
    expect(g.first.title, 'كلنكر لافارج -0221');
    expect(g.first.trips.map((t) => t.tripId), [3, 2]); // oldest first
  });

  test('quantity = loaded - empty weight, last waybill', () {
    final x = TripExtrasRepo.parse(
        '[{"Weight":20.5,"WayBill":""},{"Weight":80.15,"WayBill":"300120"},{"Weight":0}]');
    expect(x.quantity, closeTo(59.65, 0.001));
    expect(x.waybill, '300120');
    expect(TripExtrasRepo.parse(null).quantity, isNull);
  });
}
