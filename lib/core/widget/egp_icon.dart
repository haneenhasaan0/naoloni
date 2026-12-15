import 'package:flutter/material.dart';

/// علامة الجنيه المصري (EGP) بدل أيقونة الدولار.
class EgpIcon extends StatelessWidget {
  const EgpIcon({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size * 1.6,
      height: size,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'EGP',
          style: TextStyle(
            fontSize: size * 0.6,
            fontWeight: FontWeight.w800,
            color: color ?? IconTheme.of(context).color,
          ),
        ),
      ),
    );
  }
}
