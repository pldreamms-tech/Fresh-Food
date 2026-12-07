import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/bao_theme.dart';

class WhiskDoodle extends StatelessWidget {
  const WhiskDoodle({super.key, this.size = 58});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 1.15),
      painter: const _WhiskPainter(),
    );
  }
}

class _WhiskPainter extends CustomPainter {
  const _WhiskPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = BaoColors.primaryDeep
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final origin = Offset(size.width * 0.72, size.height * 0.18);
    for (var i = 0; i < 5; i++) {
      final end = Offset(size.width * (0.12 + i * 0.08), size.height * (0.55 + i * 0.08));
      canvas.drawLine(origin, end, ink);
    }
    canvas.drawOval(
      Rect.fromCenter(center: origin, width: 14, height: 10),
      ink,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ShelfDoodle extends StatelessWidget {
  const ShelfDoodle({super.key, this.size = 74});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(size, size * 0.72), painter: const _ShelfPainter());
  }
}

class _ShelfPainter extends CustomPainter {
  const _ShelfPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = BaoColors.primaryDeep
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = const Color(0xFFF6E2CF);
    final shelfY = size.height * 0.62;
    canvas.drawLine(Offset(0, shelfY), Offset(size.width, shelfY), ink);
    canvas.drawLine(Offset(4, shelfY), Offset(2, size.height), ink);
    canvas.drawLine(Offset(size.width - 4, shelfY), Offset(size.width - 2, size.height), ink);

    void jar(double x, double w, double h) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, shelfY - h, w, h),
        const Radius.circular(4),
      );
      canvas.drawRRect(rect, fill);
      canvas.drawRRect(rect, ink);
    }

    jar(size.width * 0.08, size.width * 0.22, size.height * 0.42);
    jar(size.width * 0.38, size.width * 0.18, size.height * 0.3);
    final pot = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.64, shelfY - size.height * 0.48, size.width * 0.22, size.height * 0.48),
      const Radius.circular(8),
    );
    canvas.drawRRect(pot, fill);
    canvas.drawRRect(pot, ink);
    canvas.drawCircle(Offset(size.width * 0.75, shelfY - size.height * 0.62), 7, Paint()..color = const Color(0xFF8EAE78));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class HeartDoodle extends StatelessWidget {
  const HeartDoodle({super.key, this.size = 16, this.color = BaoColors.primary});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _HeartPainter(color));
  }
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.4, size.width * 0.1)
      ..strokeCap = StrokeCap.round;
    final path = Path();
    final w = size.width;
    final h = size.height;
    path.moveTo(w * 0.5, h * 0.86);
    path.cubicTo(w * -0.05, h * 0.45, w * 0.15, h * 0.05, w * 0.5, h * 0.32);
    path.cubicTo(w * 0.85, h * 0.05, w * 1.05, h * 0.45, w * 0.5, h * 0.86);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _HeartPainter oldDelegate) => oldDelegate.color != color;
}

class LeafDoodle extends StatelessWidget {
  const LeafDoodle({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(size, size * 1.3), painter: const _LeafPainter());
  }
}

class _LeafPainter extends CustomPainter {
  const _LeafPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = const Color(0xFF6E8F62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final stem = Path()
      ..moveTo(size.width * 0.45, size.height)
      ..quadraticBezierTo(size.width * 0.2, size.height * 0.4, size.width * 0.7, size.height * 0.05);
    canvas.drawPath(stem, ink);
    final leaf = Path()
      ..moveTo(size.width * 0.55, size.height * 0.28)
      ..quadraticBezierTo(size.width, size.height * 0.18, size.width * 0.62, size.height * 0.55)
      ..quadraticBezierTo(size.width * 0.4, size.height * 0.48, size.width * 0.55, size.height * 0.28);
    canvas.drawPath(leaf, ink);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class DotCluster extends StatelessWidget {
  const DotCluster({super.key, this.color = BaoColors.primarySoft});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(28, 22), painter: _DotPainter(color));
  }
}

class _DotPainter extends CustomPainter {
  const _DotPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = BaoColors.primary.withValues(alpha: 0.45);
    const spots = [Offset(4, 14), Offset(10, 8), Offset(16, 15), Offset(22, 6), Offset(8, 2)];
    for (final spot in spots) {
      canvas.drawCircle(spot, 2.1, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class BrushUnderline extends StatelessWidget {
  const BrushUnderline({super.key, this.width = 120});

  final double width;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, 10),
      painter: const _BrushPainter(),
    );
  }
}

class _BrushPainter extends CustomPainter {
  const _BrushPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = BaoColors.primary
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(2, size.height * 0.45), Offset(size.width * 0.92, size.height * 0.7), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class WashiTape extends StatelessWidget {
  const WashiTape({super.key, this.width = 46, this.angle = 0.12, this.color = BaoColors.tape});

  final double width;
  final double angle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: width,
        height: 14,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
