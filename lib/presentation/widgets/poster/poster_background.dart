import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jugendkompass_app/presentation/widgets/poster/poster_design.dart';

/// Red light in two opposite corners and one large compass; both turn on with
/// every page.
class PosterBackground extends StatefulWidget {
  const PosterBackground({super.key, required this.palette, required this.page});

  final PosterPalette palette;
  final int page;

  @override
  State<PosterBackground> createState() => _PosterBackgroundState();
}

class _PosterBackgroundState extends State<PosterBackground> with SingleTickerProviderStateMixin {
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
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: widget.page.toDouble()),
        duration: const Duration(milliseconds: 1300),
        curve: Curves.elasticOut,
        builder: (context, page, _) => RepaintBoundary(
          child: CustomPaint(painter: _BackgroundPainter(_drift, widget.palette, page), size: Size.infinite),
        ),
      );
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.drift, this.palette, this.page) : super(repaint: drift);

  final Animation<double> drift;
  final PosterPalette palette;
  final double page;

  @override
  void paint(Canvas canvas, Size size) {
    final a = drift.value * 2 * math.pi;
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);

    void glow(double angle, double radius, double alpha) {
      final c = Offset(size.width * (0.5 + 0.62 * math.cos(angle)), size.height * (0.5 + 0.56 * math.sin(angle)));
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

    // Starts at the upper left, a sixth of a turn per page.
    final angle = -2.35 + page * math.pi / 3 + 0.12 * math.sin(a);
    glow(angle, 0.5 + 0.03 * math.cos(a), 0.62);
    glow(angle + math.pi, 0.42 + 0.03 * math.sin(a), 0.38);

    // Compass, partly outside of the lower corner.
    final radius = size.width * 0.62;
    canvas.save();
    canvas.translate(size.width * 0.86, size.height * 0.88);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = palette.text.withValues(alpha: 0.1);
    canvas.drawCircle(Offset.zero, radius, line);
    canvas.drawCircle(Offset.zero, radius * 0.66, line);
    canvas.rotate(page * 0.72 - 0.5 + 0.03 * math.sin(a * 5));
    canvas.drawPath(posterNeedle(radius * 1.3, radius * 0.2), line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackgroundPainter old) => old.palette != palette || old.page != page;
}
