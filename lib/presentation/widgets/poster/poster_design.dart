import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';

/// Marketing look of Jugendkompass (poster "Wir ziehen nicht um"): almost
/// black, dark red light in the corners, wide capitals in white and red, a
/// slanted red bar, a bold italic serif for the second sentence.

/// Capitals in the app language (Turkish: i becomes İ).
String posterUpper(String s) =>
    (AppTranslations.currentLanguage == AppLanguage.tr ? s.replaceAll('i', 'İ') : s).toUpperCase();

/// Wide capitals, the last word in red. Smaller when a word would not fit
/// into one line, so words never break.
class PosterHeadline extends StatelessWidget {
  const PosterHeadline(this.text, {super.key, required this.size, required this.palette, this.center = false});

  final String text;
  final double size;
  final PosterPalette palette;
  final bool center;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final words = posterUpper(text).trim().split(RegExp(r'\s+'));
        // A very short last word takes the one before it along.
        final red = words.length < 2 ? 0 : (words.length > 2 && words.last.length < 4 ? 2 : 1);
        final white = words.length - red;
        final scaler = MediaQuery.textScalerOf(context);
        var style = AppFonts.display(fontSize: size, color: palette.text);
        var widest = 0.0;
        for (final w in [...words.take(white), if (red > 0) words.skip(white).join('\u00A0')]) {
          final p = TextPainter(
              text: TextSpan(text: w, style: style), textDirection: TextDirection.ltr, textScaler: scaler)
            ..layout();
          widest = math.max(widest, p.width);
          p.dispose();
        }
        if (box.hasBoundedWidth && widest > box.maxWidth) {
          style = style.copyWith(fontSize: size * box.maxWidth / widest * 0.98);
        }
        return Text.rich(
          TextSpan(style: style, children: [
            TextSpan(text: words.take(white).join(' ')),
            if (red > 0)
              TextSpan(text: ' ${words.skip(white).join('\u00A0')}', style: TextStyle(color: palette.accent)),
          ]),
          textAlign: center ? TextAlign.center : TextAlign.start,
        );
      });
}

/// One line of wide capitals on the slanted red bar.
class PosterBarText extends StatelessWidget {
  const PosterBarText(this.text, {super.key, required this.size, required this.palette});

  final String text;
  final double size;
  final PosterPalette palette;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: CustomPaint(
          painter: _BarPainter(palette.accent),
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: size * 0.35, bottom: size * 0.12),
            child: Text(posterUpper(text), maxLines: 1, style: AppFonts.display(fontSize: size, color: palette.text)),
          ),
        ),
      );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => drawPosterBar(
      canvas, Rect.fromLTRB(size.width * 0.12, size.height * 0.6, size.width, size.height * 0.96), color);

  @override
  bool shouldRepaint(_BarPainter old) => old.color != color;
}

void drawPosterBar(Canvas canvas, Rect r, Color color) => canvas.drawPath(
    Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.right - r.height * 0.35, r.top)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.left + r.height * 0.35, r.bottom)
      ..close(),
    Paint()..color = color);

/// Compass in thin white lines standing on the red bar.
class PosterMark extends StatelessWidget {
  const PosterMark({super.key, required this.size, required this.palette});

  final double size;
  final PosterPalette palette;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size * 1.14, size), painter: _MarkPainter(palette));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.palette);

  final PosterPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    drawPosterBar(canvas, Rect.fromLTRB(size.width * 0.03, h * 0.82, size.width * 0.9, h), palette.accent);
    final c = Offset(size.width / 2, h * 0.46);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, h * 0.018)
      ..color = palette.text;
    canvas.drawCircle(c, h * 0.44, line);
    canvas.drawCircle(c, h * 0.29, line);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(0.98);
    canvas.drawPath(posterNeedle(h * 0.62, h * 0.1), line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.palette != palette;
}

/// Needle pointing up and down, around the origin.
Path posterNeedle(double length, double width) => Path()
  ..moveTo(0, -length)
  ..lineTo(width, 0)
  ..lineTo(0, length)
  ..lineTo(-width, 0)
  ..close();

class PosterPalette {
  const PosterPalette._({
    required this.background,
    required this.card,
    required this.glow,
    required this.text,
    required this.accent,
    required this.onAccent,
  });

  /// The poster: almost black, white and red.
  static const ink = PosterPalette._(
    background: Color(0xFF15161B),
    card: Color(0xFF22242B),
    glow: Color(0xFF8E1129),
    text: Color(0xFFF6F1F2),
    accent: Color(0xFFC8102C),
    onAccent: Color(0xFFF6F1F2),
  );

  /// Red background, the accent is the poster's black.
  static const red = PosterPalette._(
    background: Color(0xFFB00E27),
    card: Color(0xFF8E1129),
    glow: Color(0xFF5C0A1A),
    text: Color(0xFFFFFFFF),
    accent: Color(0xFF15161B),
    onAccent: Color(0xFFFFFFFF),
  );

  static const light = PosterPalette._(
    background: Color(0xFFF6F1F2),
    card: Color(0xFFFFFFFF),
    glow: Color(0xFFE59AA7),
    text: Color(0xFF15161B),
    accent: Color(0xFFC8102C),
    onAccent: Color(0xFFFFFFFF),
  );

  final Color background;
  final Color card;
  final Color glow;
  final Color text;
  final Color accent;

  /// Text on [accent].
  final Color onAccent;
}
