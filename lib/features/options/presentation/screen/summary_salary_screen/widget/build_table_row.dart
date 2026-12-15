import 'package:flutter/material.dart';

class BuildTableRow extends StatelessWidget {
  const BuildTableRow({super.key,
    required this.item,
    required this.amount,
    this.isHeader = false,
    this.isTotal =false,
  });

  final String item;
  final String amount;
  final bool isHeader;
  final bool isTotal;
  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium;
    // خط أصغر، والعنوان والإجمالي بس بيبانوا أتخن
    final style = base?.copyWith(
      fontSize: isHeader ? 11 : (isTotal ? 14 : 12),
      fontWeight: (isHeader || isTotal) ? FontWeight.bold : FontWeight.w500,
      height: 1.2,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: isHeader ? 6 : 9),
      decoration: BoxDecoration(
        color: isHeader
            ? Colors.transparent
            : Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(item, textAlign: TextAlign.right, style: style),
          ),
          Expanded(
            flex: 4,
            child: Text(amount, textAlign: TextAlign.left, style: style),
          ),
        ],
      ),
    );
  }
}
