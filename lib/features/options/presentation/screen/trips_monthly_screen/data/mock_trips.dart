/// داتا مؤقتة لتفاصيل النقلات: نفس البيانات عند كل السواقين ولكل الشهور.
/// لما الربط الحقيقي يجهز، خلّي [kUseMockTrips] = false.
const bool kUseMockTrips = true;

const String kMockTripsProject = 'كلنكر لافارج -0221';

class MockTrip {
  const MockTrip({
    required this.salesOrder,
    required this.date,
    required this.packingSlip,
    required this.quantity,
    required this.vehicle,
    required this.waybill,
    required this.tripId,
    required this.amount,
  });

  final String salesOrder, date, packingSlip, quantity, vehicle, waybill, tripId;
  final double amount;
}

const List<MockTrip> kMockTrips = [
  MockTrip(
    salesOrder: 'SO-0031558',
    date: '29/09/2026',
    packingSlip: 'PckSlip-00422419',
    quantity: '61.9',
    vehicle: '3296 ك ك',
    waybill: '30012088604',
    tripId: 'T-T-108695-26',
    amount: 500,
  ),
  MockTrip(
    salesOrder: 'SO-0031558',
    date: '30/09/2026',
    packingSlip: 'PckSlip-00422430',
    quantity: '60.9',
    vehicle: '3296 ك ك',
    waybill: '30012089217',
    tripId: 'T-T-108784-26',
    amount: 500,
  ),
  MockTrip(
    salesOrder: 'SO-0031558',
    date: '21/09/2026',
    packingSlip: 'PckSlip-00419224',
    quantity: '58.4',
    vehicle: '3296 ك ك',
    waybill: '30012084917',
    tripId: 'T-T-108076-26',
    amount: 500,
  ),
];
