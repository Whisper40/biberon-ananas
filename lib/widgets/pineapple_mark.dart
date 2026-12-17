import 'package:flutter/material.dart';

import '../theme.dart';

/// Petit ananas dessiné au trait, sur une pastille jaune.
class PineappleMark extends StatelessWidget {
  const PineappleMark({this.size = 48, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: AnanasColors.pineapple,
      borderRadius: BorderRadius.circular(size / 3),
    ),
    alignment: Alignment.center,
    child: CustomPaint(
      size: Size.square(size * 0.6),
      painter: _PineapplePainter(),
    ),
  );
}

class _PineapplePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 24;
    final paint = Paint()
      ..color = AnanasColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * unit
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Offset p(double x, double y) => Offset(x * unit, y * unit);

    canvas.drawOval(
      Rect.fromLTRB(6.5 * unit, 8 * unit, 17.5 * unit, 21 * unit),
      paint,
    );
    canvas.drawLine(p(12, 8), p(12, 3), paint);
    canvas.drawLine(p(12, 7), p(9, 4), paint);
    canvas.drawLine(p(12, 7), p(15, 4), paint);
    canvas.drawLine(p(9.5, 12), p(14.5, 17), paint);
    canvas.drawLine(p(14.5, 12), p(9.5, 17), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
