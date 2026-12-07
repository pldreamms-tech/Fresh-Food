import 'package:material_ui/material_ui.dart';

import '../theme/bao_theme.dart';

enum FoodKind { milk, yogurt, eggs, bread, bottle, jar }

FoodKind foodKindOf(String name) {
  if (name.contains('酸奶')) return FoodKind.yogurt;
  if (name.contains('奶')) return FoodKind.milk;
  if (name.contains('蛋')) return FoodKind.eggs;
  if (name.contains('面包') || name.contains('吐司') || name.contains('蛋糕')) return FoodKind.bread;
  if (name.contains('酱油') ||
      name.contains('生抽') ||
      name.contains('老抽') ||
      name.contains('醋') ||
      name.contains('油') ||
      name.contains('汁') ||
      name.contains('酱')) {
    return FoodKind.bottle;
  }
  return FoodKind.jar;
}

class FoodArt extends StatelessWidget {
  const FoodArt({required this.name, super.key, this.size = 52});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _FoodPainter(foodKindOf(name)),
    );
  }
}

class _FoodPainter extends CustomPainter {
  const _FoodPainter(this.kind);

  final FoodKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = const Color(0xFF6B4632)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final paper = Paint()..color = const Color(0xFFFFF7EE);
    final accent = Paint()..color = BaoColors.primary;
    switch (kind) {
      case FoodKind.milk:
        _milk(canvas, size, ink, paper, accent);
      case FoodKind.yogurt:
        _yogurt(canvas, size, ink, paper, accent);
      case FoodKind.eggs:
        _eggs(canvas, size, ink, paper, accent);
      case FoodKind.bread:
        _bread(canvas, size, ink, paper, accent);
      case FoodKind.bottle:
        _bottle(canvas, size, ink, paper, accent);
      case FoodKind.jar:
        _jar(canvas, size, ink, paper, accent);
    }
  }

  void _milk(Canvas canvas, Size size, Paint ink, Paint paper, Paint accent) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.22, size.height * 0.28, size.width * 0.5, size.height * 0.62),
      Radius.circular(size.width * 0.06),
    );
    canvas.drawRRect(body, paper);
    canvas.drawRRect(body, ink);
    final roof = Path()
      ..moveTo(size.width * 0.22, size.height * 0.32)
      ..lineTo(size.width * 0.47, size.height * 0.1)
      ..lineTo(size.width * 0.72, size.height * 0.32);
    canvas.drawPath(roof, paper);
    canvas.drawPath(roof, ink);
    canvas.drawCircle(Offset(size.width * 0.47, size.height * 0.55), size.width * 0.1, accent);
  }

  void _yogurt(Canvas canvas, Size size, Paint ink, Paint paper, Paint accent) {
    final bowl = Path()
      ..moveTo(size.width * 0.16, size.height * 0.38)
      ..lineTo(size.width * 0.84, size.height * 0.38)
      ..quadraticBezierTo(size.width * 0.78, size.height * 0.86, size.width * 0.5, size.height * 0.86)
      ..quadraticBezierTo(size.width * 0.22, size.height * 0.86, size.width * 0.16, size.height * 0.38);
    canvas.drawPath(bowl, paper);
    canvas.drawPath(bowl, ink);
    canvas.drawOval(
      Rect.fromLTWH(size.width * 0.28, size.height * 0.3, size.width * 0.44, size.height * 0.16),
      accent,
    );
    canvas.drawLine(
      Offset(size.width * 0.62, size.height * 0.22),
      Offset(size.width * 0.8, size.height * 0.08),
      ink,
    );
  }

  void _eggs(Canvas canvas, Size size, Paint ink, Paint paper, Paint accent) {
    final basket = Path()
      ..moveTo(size.width * 0.12, size.height * 0.48)
      ..lineTo(size.width * 0.88, size.height * 0.48)
      ..quadraticBezierTo(size.width * 0.8, size.height * 0.92, size.width * 0.5, size.height * 0.92)
      ..quadraticBezierTo(size.width * 0.2, size.height * 0.92, size.width * 0.12, size.height * 0.48);
    canvas.drawPath(basket, Paint()..color = const Color(0xFFE7C39A));
    canvas.drawPath(basket, ink);
    for (final center in [
      Offset(size.width * 0.36, size.height * 0.42),
      Offset(size.width * 0.58, size.height * 0.38),
      Offset(size.width * 0.5, size.height * 0.56),
    ]) {
      final egg = Rect.fromCenter(center: center, width: size.width * 0.28, height: size.height * 0.34);
      canvas.drawOval(egg, paper);
      canvas.drawOval(egg, ink);
    }
    canvas.drawCircle(Offset(size.width * 0.72, size.height * 0.2), 3, accent);
  }

  void _bread(Canvas canvas, Size size, Paint ink, Paint paper, Paint accent) {
    final loaf = RRect.fromRectAndCorners(
      Rect.fromLTWH(size.width * 0.12, size.height * 0.34, size.width * 0.76, size.height * 0.5),
      topLeft: Radius.circular(size.width * 0.28),
      topRight: Radius.circular(size.width * 0.28),
      bottomLeft: Radius.circular(size.width * 0.08),
      bottomRight: Radius.circular(size.width * 0.08),
    );
    canvas.drawRRect(loaf, Paint()..color = const Color(0xFFF0C48A));
    canvas.drawRRect(loaf, ink);
    canvas.drawLine(
      Offset(size.width * 0.28, size.height * 0.48),
      Offset(size.width * 0.28, size.height * 0.78),
      ink,
    );
    canvas.drawLine(
      Offset(size.width * 0.5, size.height * 0.42),
      Offset(size.width * 0.5, size.height * 0.8),
      ink,
    );
    canvas.drawCircle(Offset(size.width * 0.74, size.height * 0.28), 3, accent);
  }

  void _bottle(Canvas canvas, Size size, Paint ink, Paint paper, Paint accent) {
    final neck = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.4, size.height * 0.08, size.width * 0.2, size.height * 0.22),
      Radius.circular(size.width * 0.04),
    );
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.28, size.height * 0.28, size.width * 0.44, size.height * 0.62),
      Radius.circular(size.width * 0.12),
    );
    canvas.drawRRect(body, accent);
    canvas.drawRRect(body, ink);
    canvas.drawRRect(neck, paper);
    canvas.drawRRect(neck, ink);
    canvas.drawCircle(Offset(size.width * 0.5, size.height * 0.58), size.width * 0.08, paper);
  }

  void _jar(Canvas canvas, Size size, Paint ink, Paint paper, Paint accent) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.18, size.height * 0.32, size.width * 0.64, size.height * 0.58),
      Radius.circular(size.width * 0.18),
    );
    canvas.drawRRect(body, paper);
    canvas.drawRRect(body, ink);
    final lid = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.24, size.height * 0.16, size.width * 0.52, size.height * 0.18),
      Radius.circular(size.width * 0.08),
    );
    canvas.drawRRect(lid, paper);
    canvas.drawRRect(lid, ink);
    canvas.drawCircle(Offset(size.width * 0.5, size.height * 0.58), size.width * 0.12, accent);
  }

  @override
  bool shouldRepaint(covariant _FoodPainter oldDelegate) => oldDelegate.kind != kind;
}
