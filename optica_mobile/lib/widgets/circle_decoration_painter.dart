import 'package:flutter/material.dart';

/// Réplica de CircleDecoration (PyQt6): los círculos translúcidos
/// y la línea diagonal sobre el panel naranja del login.
class CircleDecorationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint1 = Paint()..color = Colors.white.withOpacity(0.07);
    canvas.drawCircle(Offset(size.width * 0.85, -20), 170, paint1);

    final paint2 = Paint()..color = Colors.white.withOpacity(0.05);
    canvas.drawCircle(Offset(size.width * 0.02, size.height * 0.65), 130, paint2);

    final paint3 = Paint()..color = Colors.white.withOpacity(0.09);
    canvas.drawCircle(Offset(size.width * 0.9, size.height * 0.75), 60, paint3);

    final linePaint = Paint()
      ..color = Colors.white.withOpacity(0.08)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height * 0.95),
      Offset(size.width, 0),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}