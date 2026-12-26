import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';

/// Big animated check (circle pops in, check draws itself, sparks fly out)
/// with a haptic "success" pattern. Closes by itself or on tap.
Future<void> showDayDoneCelebration(
  BuildContext context, {
  required String title,
  required String subtitle,
  bool big = false,
}) async {
  HapticFeedback.heavyImpact();
  Future.delayed(const Duration(milliseconds: 140), HapticFeedback.mediumImpact);
  Future.delayed(const Duration(milliseconds: 420), HapticFeedback.lightImpact);
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, _, _) => _Celebration(title: title, subtitle: subtitle, big: big),
    transitionBuilder: (context, a, _, child) => FadeTransition(opacity: a, child: child),
  );
}

class _Celebration extends StatefulWidget {
  final String title;
  final String subtitle;
  final bool big;
  const _Celebration({required this.title, required this.subtitle, required this.big});

  @override
  State<_Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<_Celebration> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.big ? 1600 : 1200),
  )..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.big ? 2800 : 1900), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = widget.big ? 120.0 : 100.0;
    final brightness = theme.brightness;
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: Material(
        type: MaterialType.transparency,
        child: Center(
          // Solid card: the text must stay readable whatever is behind it.
          child: Container(
            constraints: const BoxConstraints(maxWidth: 360),
            margin: const EdgeInsets.all(28),
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            decoration: BoxDecoration(
              color: DesignTokens.getCardBackground(brightness),
              borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
              border: DesignTokens.cardBorder(brightness),
              boxShadow: [DesignTokens.shadowLargeCard],
            ),
            child: SingleChildScrollView(child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = _c.value;
              final pop = Curves.elasticOut.transform((t / 0.55).clamp(0.0, 1.0));
              final check = Curves.easeOutCubic.transform(((t - 0.25) / 0.4).clamp(0.0, 1.0));
              final text = Curves.easeOut.transform(((t - 0.45) / 0.4).clamp(0.0, 1.0));
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: size * 2.2,
                    height: size * 2.2,
                    child: CustomPaint(
                      painter: _SparksPainter(progress: t, count: widget.big ? 22 : 14),
                      child: Center(
                        child: Transform.scale(
                          scale: pop,
                          child: Container(
                            width: size,
                            height: size,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: DesignTokens.successColor,
                              boxShadow: [
                                BoxShadow(
                                  color: DesignTokens.successColor.withValues(alpha: 0.45),
                                  blurRadius: 32,
                                  spreadRadius: 4,
                                ),
                              ],
                            ),
                            child: CustomPaint(painter: _CheckPainter(check)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: text,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - text)),
                      child: Column(
                        children: [
                          WholeWordText(
                            widget.title,
                            textAlign: TextAlign.center,
                            style: AppFonts.uiStyle(
                              fontSize: 24,
                              height: 1.2,
                              color: DesignTokens.getTextPrimary(brightness),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          WholeWordText(
                            widget.subtitle,
                            textAlign: TextAlign.center,
                            style: AppFonts.uiStyle(
                              fontSize: 16,
                              height: 1.4,
                              color: DesignTokens.getTextBody(brightness),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          )),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  final double progress;
  _CheckPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.28, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.67)
      ..lineTo(size.width * 0.73, size.height * 0.37);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.09
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}

class _SparksPainter extends CustomPainter {
  final double progress;
  final int count;
  _SparksPainter({required this.progress, required this.count});

  static const _colors = [
    DesignTokens.primaryRed,
    Color(0xFFFFC233),
    DesignTokens.successColor,
    Color(0xFF3D7BF7),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = ((progress - 0.2) / 0.8).clamp(0.0, 1.0);
    if (t <= 0 || t >= 1) return;
    final center = size.center(Offset.zero);
    final eased = Curves.easeOutCubic.transform(t);
    final r0 = size.width * 0.24;
    final r1 = size.width * 0.48;
    for (var i = 0; i < count; i++) {
      final angle = i * 2 * math.pi / count + (i.isEven ? 0.12 : -0.08);
      final dist = r0 + (r1 - r0) * eased * (i % 3 == 0 ? 1 : 0.8);
      final p = center + Offset(math.cos(angle), math.sin(angle)) * dist;
      canvas.drawCircle(
        p,
        (i % 3 == 0 ? 5.0 : 3.5) * (1 - t * 0.7),
        Paint()..color = _colors[i % _colors.length].withValues(alpha: 1 - t),
      );
    }
  }

  @override
  bool shouldRepaint(_SparksPainter old) => old.progress != progress;
}
