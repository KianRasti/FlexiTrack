import 'dart:math' as math;
import 'package:flutter/material.dart';

class SakuraBackground extends StatelessWidget {
  final Widget child;
  final bool isEnabled;

  const SakuraBackground({
    Key? key,
    required this.child,
    this.isEnabled = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!isEnabled) return child;
    return CustomPaint(
      painter: _SakuraPainter(),
      child: child,
    );
  }
}

class _SakuraPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFFD1DC).withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = const Color(0xFFFFB7C5).withValues(alpha: 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Draw a few cherry blossoms at specific aesthetic positions
    // Top Right Flower
    _drawSakuraFlower(canvas, paint, strokePaint, Offset(size.width * 0.85, size.height * 0.1), 32);
    // Center Left Flower
    _drawSakuraFlower(canvas, paint, strokePaint, Offset(size.width * 0.15, size.height * 0.45), 24);
    // Bottom Right Flower
    _drawSakuraFlower(canvas, paint, strokePaint, Offset(size.width * 0.8, size.height * 0.75), 28);

    // Let's paint some falling petals
    _drawPetal(canvas, paint, strokePaint, Offset(size.width * 0.7, size.height * 0.22), 12, 0.4);
    _drawPetal(canvas, paint, strokePaint, Offset(size.width * 0.3, size.height * 0.35), 10, -0.6);
    _drawPetal(canvas, paint, strokePaint, Offset(size.width * 0.25, size.height * 0.7), 14, 0.8);
    _drawPetal(canvas, paint, strokePaint, Offset(size.width * 0.85, size.height * 0.55), 11, -0.2);
    _drawPetal(canvas, paint, strokePaint, Offset(size.width * 0.5, size.height * 0.85), 13, 0.5);
  }

  void _drawSakuraFlower(Canvas canvas, Paint fillPaint, Paint strokePaint, Offset center, double radius) {
    for (int i = 0; i < 5; i++) {
      final double angle = (i * 2 * math.pi / 5) - (math.pi / 2);
      final petalCenter = Offset(
        center.dx + radius * 0.6 * math.cos(angle),
        center.dy + radius * 0.6 * math.sin(angle),
      );

      final path = Path();
      final double p1x = petalCenter.dx + radius * 0.5 * math.cos(angle - 0.4);
      final double p1y = petalCenter.dy + radius * 0.5 * math.sin(angle - 0.4);
      final double p2x = petalCenter.dx + radius * 0.5 * math.cos(angle + 0.4);
      final double p2y = petalCenter.dy + radius * 0.5 * math.sin(angle + 0.4);
      
      final double indentX = petalCenter.dx + radius * 0.35 * math.cos(angle);
      final double indentY = petalCenter.dy + radius * 0.35 * math.sin(angle);

      path.moveTo(center.dx, center.dy);
      path.quadraticBezierTo(p1x, p1y, indentX, indentY);
      path.quadraticBezierTo(p2x, p2y, center.dx, center.dy);
      path.close();

      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, strokePaint);
    }

    final stamenPaint = Paint()
      ..color = const Color(0xFFFF85A7).withValues(alpha: 0.4)
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < 8; i++) {
      final double angle = i * 2 * math.pi / 8;
      final end = Offset(
        center.dx + radius * 0.3 * math.cos(angle),
        center.dy + radius * 0.3 * math.sin(angle),
      );
      canvas.drawLine(center, end, stamenPaint);
      canvas.drawCircle(end, 1.5, fillPaint);
    }
  }

  void _drawPetal(Canvas canvas, Paint fillPaint, Paint strokePaint, Offset center, double radius, double rotation) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);

    final path = Path();
    path.moveTo(0, -radius);
    path.quadraticBezierTo(radius * 0.6, -radius * 0.5, radius * 0.3, radius);
    path.quadraticBezierTo(0, radius * 0.7, -radius * 0.3, radius);
    path.quadraticBezierTo(-radius * 0.6, -radius * 0.5, 0, -radius);
    path.close();

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class SakuraCardBackground extends StatelessWidget {
  final Widget child;
  final bool isEnabled;
  final Color? flowerColor;
  final Color? stamenColor;

  final BorderRadius? borderRadius;

  const SakuraCardBackground({
    Key? key,
    required this.child,
    this.isEnabled = true,
    this.flowerColor,
    this.stamenColor,
    this.borderRadius,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!isEnabled) return child;
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(20),
      child: CustomPaint(
        painter: _SakuraCardPainter(
          flowerColor: flowerColor,
          stamenColor: stamenColor,
        ),
        child: child,
      ),
    );
  }
}

class _SakuraCardPainter extends CustomPainter {
  final Color? flowerColor;
  final Color? stamenColor;

  _SakuraCardPainter({this.flowerColor, this.stamenColor});

  @override
  void paint(Canvas canvas, Size size) {
    final fillPaint = Paint()
      ..color = (flowerColor ?? const Color(0xFFFFD1DC)).withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = (flowerColor ?? const Color(0xFFFFB7C5)).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final stamenPaint = Paint()
      ..color = (stamenColor ?? const Color(0xFFFF85A7)).withValues(alpha: 0.2)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    // Draw one beautiful flower in the bottom right corner of the card
    final double radius = size.height * 0.42; // Size proportional to card height
    final Offset center = Offset(size.width * 0.92, size.height * 0.72);

    // Draw a five-petal blossom
    for (int i = 0; i < 5; i++) {
      final double angle = (i * 2 * math.pi / 5) - (math.pi / 2) + 0.2; // slight rotation
      final petalCenter = Offset(
        center.dx + radius * 0.55 * math.cos(angle),
        center.dy + radius * 0.55 * math.sin(angle),
      );

      final path = Path();
      final double p1x = petalCenter.dx + radius * 0.45 * math.cos(angle - 0.4);
      final double p1y = petalCenter.dy + radius * 0.45 * math.sin(angle - 0.4);
      final double p2x = petalCenter.dx + radius * 0.45 * math.cos(angle + 0.4);
      final double p2y = petalCenter.dy + radius * 0.45 * math.sin(angle + 0.4);
      
      final double indentX = petalCenter.dx + radius * 0.32 * math.cos(angle);
      final double indentY = petalCenter.dy + radius * 0.32 * math.sin(angle);

      path.moveTo(center.dx, center.dy);
      path.quadraticBezierTo(p1x, p1y, indentX, indentY);
      path.quadraticBezierTo(p2x, p2y, center.dx, center.dy);
      path.close();

      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, strokePaint);
    }

    // Draw stamen lines
    for (int i = 0; i < 8; i++) {
      final double angle = i * 2 * math.pi / 8;
      final end = Offset(
        center.dx + radius * 0.25 * math.cos(angle),
        center.dy + radius * 0.25 * math.sin(angle),
      );
      canvas.drawLine(center, end, stamenPaint);
      canvas.drawCircle(end, 1.2, fillPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
