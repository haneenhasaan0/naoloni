import 'package:flutter/material.dart';
import 'package:qr_code/features/licence/data/repo/driver_details_repo.dart';
import 'package:qr_code/features/licence/presentation/screen/licence_screen.dart';

/// شارتين صغيرين جوه بانر الرئيسية: الرخصة والبطاقة ساريين ولا لأ.
/// شفافين على خلفية البانر، ونقطة ملوّنة بتقول الحالة. الضغط بيفتح شاشة الرخص.
class DocsValidityChips extends StatefulWidget {
  const DocsValidityChips({super.key, required this.employeeNo});

  final String employeeNo;

  @override
  State<DocsValidityChips> createState() => _DocsValidityChipsState();
}

class _DocsValidityChipsState extends State<DocsValidityChips> {
  bool _loaded = false;
  DateTime? _license;
  DateTime? _card;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = (await DriverDetailsRepo.getDriverDetails(widget.employeeNo))
          ?.data
          .firstOrNull;
      _license = d?.licenseExpiryDate;
      _card = d?.cardIdExpiryDate;
    } catch (e) {
      debugPrint('DOCS VALIDITY ERROR: $e');
    }
    if (mounted) setState(() => _loaded = true);
  }

  /// (النص، لون النقطة) على حسب الأيام الفاضلة.
  static (String, Color) _status(DateTime? date) {
    if (date == null) return ('مش متسجلة', const Color(0xFFCBD5E1));
    final now = DateTime.now();
    final days = DateTime(date.year, date.month, date.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    if (days < 0) return ('منتهية', const Color(0xFFF87171));
    if (days <= 30) return ('فاضل $days يوم', const Color(0xFFFBBF24));
    return ('سارية', const Color(0xFF4ADE80));
  }

  Widget _chip(IconData icon, String title, DateTime? date) {
    final (label, dot) = _status(date);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 5),
          Text('$title ',
              style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: dot.withValues(alpha: 0.8), blurRadius: 6)],
            ),
          ),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _loaded ? 1 : 0,
      duration: const Duration(milliseconds: 400),
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => LicenceScreen(id: widget.employeeNo),
        )),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _chip(Icons.badge_outlined, 'الرخصة', _license),
            _chip(Icons.credit_card_outlined, 'البطاقة', _card),
          ],
        ),
      ),
    );
  }
}
