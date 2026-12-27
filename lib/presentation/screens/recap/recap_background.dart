import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Colors of one recap page.
class RecapPalette {
  const RecapPalette(this.top, this.bottom, this.glow, this.text, this.accent);

  final Color top;
  final Color bottom;
  final Color glow;
  final Color text;

  /// Highlighted bars, needle, small headings.
  final Color accent;

  bool get isLight => text.computeLuminance() < 0.5;

  static const _cream = Color(0xFFFFE9DC);

  static const wine =
      RecapPalette(Color(0xFF8B0000), Color(0xFF3D0208), Color(0xFFD1332B), Colors.white, Color(0xFFFFC9A8));
  static const paper =
      RecapPalette(Color(0xFFF7EFE9), Color(0xFFEBD9CF), Colors.white, Color(0xFF2A0A0A), Color(0xFF8B0000));
  static const night =
      RecapPalette(Color(0xFF1B0B14), Color(0xFF060408), Color(0xFF5B1230), Colors.white, Color(0xFFFF9A7A));
  static const dawn =
      RecapPalette(Color(0xFFC6452F), Color(0xFF6E0A14), Color(0xFFFFB067), Colors.white, _cream);
  static const day =
      RecapPalette(Color(0xFFE07A3F), Color(0xFF9C1F1B), Color(0xFFFFD79A), Colors.white, _cream);
  static const dusk =
      RecapPalette(Color(0xFF5A1236), Color(0xFF2B0616), Color(0xFFC4413A), Colors.white, Color(0xFFFFB48E));

  static RecapPalette lerp(RecapPalette a, RecapPalette b, double t) => RecapPalette(
        Color.lerp(a.top, b.top, t)!,
        Color.lerp(a.bottom, b.bottom, t)!,
        Color.lerp(a.glow, b.glow, t)!,
        Color.lerp(a.text, b.text, t)!,
        Color.lerp(a.accent, b.accent, t)!,
      );
}

class RecapPaletteTween extends Tween<RecapPalette> {
  RecapPaletteTween({super.end});

  @override
  RecapPalette lerp(double t) => RecapPalette.lerp(begin!, end!, t);
}

/// Slowly drifting light and one large compass that turns on to the next
/// direction with every page.
class RecapBackground extends StatefulWidget {
  const RecapBackground({super.key, required this.palette, required this.page});

  final RecapPalette palette;
  final int page;

  @override
  State<RecapBackground> createState() => _RecapBackgroundState();
}

class _RecapBackgroundState extends State<RecapBackground> with SingleTickerProviderStateMixin {
  late final _drift = AnimationController(vsync: this, duration: const Duration(seconds: 24));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion in the phone settings: a still picture.
    if (MediaQuery.disableAnimationsOf(context)) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<RecapPalette>(
      tween: RecapPaletteTween(end: widget.palette),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOut,
      builder: (context, palette, _) => TweenAnimationBuilder<double>(
        tween: Tween(end: widget.page * 0.72 - 0.5),
        duration: const Duration(milliseconds: 1300),
        curve: Curves.elasticOut,
        builder: (context, needle, _) => RepaintBoundary(
          child: CustomPaint(painter: _BackgroundPainter(_drift, palette, needle), size: Size.infinite),
        ),
      ),
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.drift, this.palette, this.needle) : super(repaint: drift);

  final Animation<double> drift;
  final RecapPalette palette;
  final double needle;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final a = drift.value * 2 * math.pi;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.top, palette.bottom],
        ).createShader(rect),
    );

    void glow(double x, double y, double radius, double alpha) {
      final c = Offset(size.width * x, size.height * y);
      final r = size.longestSide * radius;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [palette.glow.withValues(alpha: alpha), palette.glow.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(0.15 + 0.12 * math.sin(a), 0.2 + 0.06 * math.cos(a), 0.45, 0.55);
    glow(0.95 + 0.1 * math.cos(a * 2), 0.72 + 0.08 * math.sin(a), 0.4, 0.35);

    // Compass, partly outside of the lower corner.
    final center = Offset(size.width * 0.86, size.height * 0.88);
    final radius = size.width * 0.62;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = palette.text.withValues(alpha: 0.13);
    canvas.drawCircle(Offset.zero, radius, line);
    canvas.drawCircle(Offset.zero, radius * 0.8, line);
    canvas.save();
    canvas.rotate(a / 4);
    for (var i = 0; i < 72; i++) {
      final long = i % 9 == 0;
      canvas.drawLine(Offset(0, -radius * 0.98), Offset(0, -radius * (long ? 0.86 : 0.93)), line);
      canvas.rotate(math.pi / 36);
    }
    canvas.restore();
    canvas.rotate(needle + 0.03 * math.sin(a * 5));
    Path half(double tip) => Path()
      ..moveTo(0, tip * radius * 0.74)
      ..lineTo(radius * 0.085, 0)
      ..lineTo(-radius * 0.085, 0)
      ..close();
    canvas.drawPath(half(-1), Paint()..color = palette.accent.withValues(alpha: 0.4));
    canvas.drawPath(half(1), Paint()..color = palette.text.withValues(alpha: 0.12));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) => old.palette != palette || old.needle != needle;
}
