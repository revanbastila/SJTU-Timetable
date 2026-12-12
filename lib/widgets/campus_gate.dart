import 'package:flutter/material.dart';

/// A small architectural vignette drawn in a 200 × 80 design space.
class CampusGate extends CustomPainter {
  const CampusGate(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 80);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.25;
    void line(double x, double y, double end, double bottom) =>
        canvas.drawLine(Offset(x, y), Offset(end, bottom), pen);
    void box(double x, double y, double w, double h) =>
        canvas.drawRect(Rect.fromLTWH(x, y, w, h), pen);
    void arch(double x, double y, double r) {
      canvas.drawPath(
          Path()
            ..moveTo(x - r, 75)
            ..lineTo(x - r, y)
            ..arcToPoint(Offset(x + r, y), radius: Radius.circular(r))
            ..lineTo(x + r, 75),
          pen);
    }

    for (final side in [false, true]) {
      canvas.save();
      if (side) {
        canvas.translate(200, 0);
        canvas.scale(-1, 1);
      }
      line(0, 75, 100, 75);
      line(10, 78, 100, 78);
      box(15, 54, 20, 21);
      for (double x = 18; x < 35; x += 4) {
        line(x, 56, x, 74);
      }
      box(35, 38, 29, 37);
      box(33, 35, 31, 3);
      line(35, 35, 40, 29);
      line(40, 29, 64, 29);
      arch(49, 55, 9);
      arch(49, 55, 7);
      box(64, 25, 9, 50);
      box(62, 21, 13, 4);
      box(62, 70, 13, 5);
      line(68.5, 29, 68.5, 66);
      line(73, 26, 100, 26);
      line(60, 21, 100, 21);
      line(60, 21, 72, 13);
      line(72, 13, 100, 13);
      line(76, 13, 100, 4);
      line(85, 13, 100, 8);
      for (double x = 74; x < 100; x += 4) {
        line(x, 16, x, 18);
      }
      canvas.restore();
    }
    arch(100, 55, 22);
    arch(100, 55, 19);
    box(94, 32, 12, 6);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CampusGate oldDelegate) => color != oldDelegate.color;
}

/// Single-stroke campus skyline for the schedule masthead.
class CampusSkyline extends CustomPainter {
  const CampusSkyline(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1080, size.height / 244);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = 6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(3, 237)
      ..lineTo(84, 237)
      ..cubicTo(155, 110, 182, 105, 200, 101)
      ..quadraticBezierTo(220, 96, 230, 120)
      ..quadraticBezierTo(240, 128, 250, 120)
      ..quadraticBezierTo(260, 96, 280, 101)
      ..cubicTo(298, 105, 325, 110, 396, 237)
      ..lineTo(427, 237)
      ..lineTo(427, 171)
      ..lineTo(413, 163)
      ..lineTo(388, 139)
      ..lineTo(391, 130)
      ..quadraticBezierTo(415, 140, 442, 137)
      ..quadraticBezierTo(451, 135, 451, 110)
      ..lineTo(459, 108)
      ..lineTo(459, 120)
      ..lineTo(564, 120)
      ..lineTo(564, 108)
      ..lineTo(572, 110)
      ..quadraticBezierTo(573, 135, 581, 137)
      ..quadraticBezierTo(608, 140, 633, 130)
      ..lineTo(636, 139)
      ..lineTo(611, 163)
      ..lineTo(597, 171)
      ..lineTo(427, 171)
      ..moveTo(427, 176)
      ..lineTo(597, 176)
      ..lineTo(597, 237)
      ..lineTo(626, 237)
      ..moveTo(99, 237)
      ..cubicTo(230, 8, 235, 138, 237, 237)
      ..moveTo(243, 237)
      ..cubicTo(245, 138, 250, 8, 381, 237)
      ..moveTo(492, 237)
      ..lineTo(492, 196)
      ..quadraticBezierTo(510, 186, 529, 196)
      ..lineTo(529, 237)
      ..moveTo(640, 202)
      ..cubicTo(640, 178, 615, 184, 616, 202)
      ..cubicTo(617, 216, 642, 207, 642, 225)
      ..cubicTo(642, 242, 616, 242, 616, 222)
      ..moveTo(644, 225)
      ..quadraticBezierTo(646, 246, 661, 233)
      ..lineTo(663, 226)
      ..lineTo(663, 188)
      ..moveTo(669, 188)
      ..lineTo(696, 188)
      ..moveTo(683, 188)
      ..lineTo(683, 237)
      ..moveTo(704, 188)
      ..lineTo(704, 222)
      ..cubicTo(704, 244, 729, 244, 729, 222)
      ..lineTo(729, 188)
      ..moveTo(716, 237)
      ..lineTo(745, 237)
      ..lineTo(745, 4)
      ..lineTo(895, 4)
      ..lineTo(895, 237)
      ..lineTo(1077, 237)
      ..moveTo(771, 237)
      ..lineTo(771, 83)
      ..lineTo(780, 83)
      ..lineTo(780, 74)
      ..lineTo(794, 62)
      ..lineTo(803, 62)
      ..lineTo(803, 54)
      ..lineTo(837, 54)
      ..lineTo(837, 62)
      ..lineTo(846, 62)
      ..lineTo(860, 74)
      ..lineTo(860, 83)
      ..lineTo(869, 83)
      ..lineTo(869, 237);
    canvas.drawPath(path, pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CampusSkyline oldDelegate) => oldDelegate.color != color;
}
