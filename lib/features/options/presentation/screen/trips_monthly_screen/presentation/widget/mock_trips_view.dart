import 'package:flutter/material.dart';

import '../../data/mock_trips.dart';

/// عرض مؤقت لتفاصيل النقلات: ملخص (العدد / الإجمالي / المتوسط) + كارت لكل نقلة.
class MockTripsView extends StatelessWidget {
  const MockTripsView({super.key});

  static const _blue = Color(0xFF2563EB);
  static const _sky = Color(0xFF38BDF8);
  static const _green = Color(0xFF10B981);

  static String _money(double v) {
    final s = v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '$s ج.م';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.textTheme.bodyMedium?.color ?? (isDark ? Colors.white : Colors.black87);
    final muted = textColor.withValues(alpha: 0.6);
    final total = kMockTrips.fold<double>(0, (a, t) => a + t.amount);
    final avg = kMockTrips.isEmpty ? 0.0 : total / kMockTrips.length;

    Widget stat(IconData icon, String label, String value) => Expanded(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(height: 8),
              FittedBox(
                child: Text(value,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
            ],
          ),
        );

    Widget field(IconData icon, String label, String value, {bool bold = false}) => Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 17, color: _blue),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontSize: 11, color: muted)),
                    const SizedBox(height: 1),
                    Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            color: textColor,
                            fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        );

    Widget tripCard(int i) {
      final t = kMockTrips[i];
      return TweenAnimationBuilder<double>(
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
          child: Column(
            children: [
              // الشريط العلوي: رقم النقلة + التاريخ
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [_sky, _blue])),
                child: Row(
                  children: [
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
                      child: Text(t.tripId,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25), borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.event, color: Colors.white, size: 13),
                          const SizedBox(width: 4),
                          Text(t.date,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(children: [
                      field(Icons.receipt_long_outlined, 'أمر البيع', t.salesOrder),
                      const SizedBox(width: 10),
                      field(Icons.inventory_2_outlined, 'إذن الشحن', t.packingSlip),
                    ]),
                    const SizedBox(height: 12),
                    Row(children: [
                      field(Icons.pin_outlined, 'رقم السيارة', t.vehicle, bold: true),
                      const SizedBox(width: 10),
                      field(Icons.description_outlined, 'Waybill', t.waybill),
                    ]),
                    const SizedBox(height: 12),
                    Divider(height: 1, color: muted.withValues(alpha: 0.25)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        // الكمية
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                              color: _blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.scale_rounded, size: 16, color: _blue),
                              const SizedBox(width: 6),
                              Text('${t.quantity} طن',
                                  style: const TextStyle(color: _blue, fontWeight: FontWeight.w800, fontSize: 13)),
                            ],
                          ),
                        ),
                        const Spacer(),
                        // المبلغ
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          decoration: BoxDecoration(
                              color: _green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.payments_rounded, size: 16, color: _green),
                              const SizedBox(width: 6),
                              Text(_money(t.amount),
                                  style: const TextStyle(color: _green, fontWeight: FontWeight.w800, fontSize: 14)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          // كارت الملخص
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFF2563EB), Color(0xFF7C3AED)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: _blue.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Row(
              children: [
                stat(Icons.local_shipping_rounded, 'إجمالي النقلات', '${kMockTrips.length}'),
                stat(Icons.account_balance_wallet_rounded, 'إجمالي المبلغ', _money(total)),
                stat(Icons.trending_up_rounded, 'متوسط النقلة', _money(avg)),
              ],
            ),
          ),
          for (var i = 0; i < kMockTrips.length; i++) tripCard(i),
        ],
      ),
    );
  }
}
