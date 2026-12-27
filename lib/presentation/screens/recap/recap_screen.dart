import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/recap_share_service.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/core/utils/localized_format.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';
import 'package:jugendkompass_app/domain/providers/recap_provider.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_background.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_share_card.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_texts.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';

enum RecapPage { intro, total, first, months, time, type, verses, end }

/// The pages worth showing for [d].
List<RecapPage> recapPages(RecapData d) => [
      RecapPage.intro,
      if (d.total >= 3) RecapPage.total,
      if ((d.first?.title ?? '').trim().isNotEmpty) RecapPage.first,
      if (d.rich) ...[RecapPage.months, RecapPage.time, RecapPage.type],
      if (d.verses.isNotEmpty) RecapPage.verses,
      RecapPage.end,
    ];

/// The year in the app as a story: tap for the next page, tap on the left for
/// the previous one, hold to pause, swipe down to close.
class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({super.key});

  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends ConsumerState<RecapScreen> with SingleTickerProviderStateMixin {
  /// Fixed while the story is open.
  late final RecapData _data = ref.read(recapProvider);
  late final List<RecapPage> _pages = recapPages(_data);

  late final _clock = AnimationController(vsync: this, duration: const Duration(seconds: 9))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(1);
    });

  int _index = 0;
  bool _forward = true;

  /// The answer on the "which type are you" page.
  RecapType? _guess;

  RecapPage get _page => _pages[_index];

  /// Pages that wait for the user instead of moving on by themselves.
  bool get _waits =>
      _page == RecapPage.intro ||
      _page == RecapPage.end ||
      _page == RecapPage.verses ||
      (_page == RecapPage.type && _guess == null) ||
      MediaQuery.of(context).accessibleNavigation;

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  void _go(int step) {
    final next = _index + step;
    if (next < 0 || next >= _pages.length) return;
    HapticFeedback.selectionClick();
    setState(() {
      _forward = step > 0;
      _index = next;
    });
    _restartClock();
  }

  void _restartClock() {
    _clock.reset();
    if (!_waits) _clock.forward();
  }

  void _resume() {
    if (!_waits && !_clock.isCompleted) _clock.forward();
  }

  void _restart() {
    setState(() {
      _forward = false;
      _index = 0;
      _guess = null;
    });
    _clock.reset();
  }

  void _onGuess(RecapType t) {
    if (_guess != null) return;
    HapticFeedback.mediumImpact();
    setState(() => _guess = t);
    _restartClock();
  }

  RecapPalette get _palette => switch (_page) {
        RecapPage.intro => RecapPalette.wine,
        RecapPage.total => RecapPalette.paper,
        RecapPage.first => RecapPalette.dusk,
        RecapPage.months => RecapPalette.wine,
        RecapPage.time => switch (_data.time) {
            RecapTime.morning => RecapPalette.dawn,
            RecapTime.day => RecapPalette.day,
            RecapTime.evening => RecapPalette.dusk,
            RecapTime.night => RecapPalette.night,
          },
        RecapPage.type => RecapPalette.paper,
        RecapPage.verses => RecapPalette.dusk,
        RecapPage.end => RecapPalette.night,
      };

  Widget _content(RecapPalette p) => switch (_page) {
        RecapPage.intro => _Intro(data: _data, palette: p),
        RecapPage.total => _Total(data: _data, palette: p),
        RecapPage.first => _First(data: _data, palette: p),
        RecapPage.months => _Months(data: _data, palette: p),
        RecapPage.time => _Time(data: _data, palette: p),
        RecapPage.type => _Type(data: _data, palette: p, guess: _guess, onGuess: _onGuess),
        RecapPage.verses => _Verses(data: _data, palette: p),
        RecapPage.end => _End(data: _data, palette: p, onRestart: _restart),
      };

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.isLight ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Scaffold(
          backgroundColor: palette.bottom,
          body: Stack(fit: StackFit.expand, children: [
            Positioned.fill(child: RecapBackground(palette: palette, page: _index)),
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('recap_tap'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final x = d.globalPosition.dx / MediaQuery.sizeOf(context).width;
                  _go((rtl ? 1 - x : x) < 0.3 ? -1 : 1);
                },
                onLongPressStart: (_) => _clock.stop(),
                onLongPressEnd: (_) => _resume(),
                onLongPressCancel: _resume,
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) > 300) Navigator.of(context).maybePop();
                },
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 64, 28, 20),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 420),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) {
                        final entering = child.key == ValueKey(_index);
                        final side = (entering == _forward ? 1 : -1) * (rtl ? -1 : 1);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(begin: Offset(0.35 * side, 0), end: Offset.zero).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: _Fit(key: ValueKey(_index), child: _content(palette)),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 8, 0),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AnimatedBuilder(
                    animation: _clock,
                    builder: (context, _) => Row(children: [
                      for (var i = 0; i < _pages.length; i++)
                        Expanded(
                          child: Container(
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: palette.text.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            alignment: AlignmentDirectional.centerStart,
                            child: FractionallySizedBox(
                              widthFactor: i < _index || (i == _index && _waits)
                                  ? 1
                                  : i == _index
                                      ? _clock.value
                                      : 0,
                              heightFactor: 1,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: palette.text,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 12),
                    ]),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: IconButton(
                      tooltip: context.tr('close'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: Icon(Icons.close_rounded, color: palette.text, size: 28),
                    ),
                  ),
                ]),
              ),
            ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Building blocks ──

/// Centers a page and shrinks it on small screens instead of cutting it off.
class _Fit extends StatelessWidget {
  const _Fit({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: math.min(box.maxWidth, 460), child: child),
          ),
        ),
      );
}

/// Fades and rises in after [delay] milliseconds.
class _Rise extends StatelessWidget {
  const _Rise({required this.child, this.delay = 0, this.scale = false});

  final Widget child;
  final int delay;
  final bool scale;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final total = delay + 650;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: scale ? Curves.easeOutBack : Curves.easeOutCubic),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: scale
            ? Transform.scale(scale: 0.6 + 0.4 * t, child: child)
            : Transform.translate(offset: Offset(0, 28 * (1 - t)), child: child),
      ),
    );
  }
}

class _CountUp extends StatelessWidget {
  const _CountUp(this.value, {required this.style, this.delay = 0});

  final int value;
  final TextStyle style;
  final int delay;

  @override
  Widget build(BuildContext context) {
    final total = delay + 1100;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, _) => Text('${v.round()}', style: style),
    );
  }
}

TextStyle _big(RecapPalette p, [double size = 38]) =>
    AppFonts.uiStyle(fontSize: size, fontWeight: FontWeight.w800, height: 1.12, letterSpacing: -0.5, color: p.text);

TextStyle _body(RecapPalette p) =>
    AppFonts.uiStyle(fontSize: 18, height: 1.45, fontWeight: FontWeight.w500, color: p.text.withValues(alpha: 0.85));

TextStyle _small(RecapPalette p) => AppFonts.uiStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.accent);

class _Page extends StatelessWidget {
  const _Page(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: children);
}

// ── Pages ──

class _Intro extends StatelessWidget {
  const _Intro({required this.data, required this.palette});

  final RecapData data;
  final RecapPalette palette;

  @override
  Widget build(BuildContext context) => _Page([
        _Rise(
          scale: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
            child: Image.asset('assets/images/logo.png', width: 68, height: 68, cacheWidth: 204),
          ),
        ),
        const SizedBox(height: 28),
        _Rise(delay: 200, child: Text(context.tr('recap_title'), style: _big(palette, 60))),
        if (data.sinceMonth > 1) ...[
          const SizedBox(height: 12),
          _Rise(
            delay: 400,
            child: Text(
              context.tr('recap_since', {'month': recapMonth(data.sinceMonth, inSentence: true)}),
              style: _body(palette),
            ),
          ),
        ],
        const SizedBox(height: 48),
        _Rise(
          delay: 900,
          child: Row(children: [
            Icon(Icons.touch_app_rounded, color: palette.accent),
            const SizedBox(width: 10),
            Expanded(child: Text(context.tr('recap_tap'), style: _small(palette))),
          ]),
        ),
      ]);
}

class _Total extends StatelessWidget {
  const _Total({required this.data, required this.palette});

  final RecapData data;
  final RecapPalette palette;

  @override
  Widget build(BuildContext context) {
    final rows = data.counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final still = MediaQuery.disableAnimationsOf(context);
    return _Page([
      _Rise(child: Text(context.tr('recap_total_title'), style: _big(palette, 30))),
      const SizedBox(height: 4),
      _Rise(
        delay: 150,
        child: _CountUp(
          data.total,
          delay: 200,
          style: AppFonts.uiStyle(
              fontSize: 120, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -5, color: palette.accent),
        ),
      ),
      const SizedBox(height: 18),
      for (final (i, e) in rows.indexed)
        _Rise(
          delay: 500 + i * 140,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(children: [
              Icon(recapTypeIcon(e.key), color: palette.accent, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(recapTypeLabel(e.key),
                          style: AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w600, color: palette.text)),
                    ),
                    Text('${e.value}',
                        style: AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w800, color: palette.text)),
                  ]),
                  const SizedBox(height: 6),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: e.value / rows.first.value),
                    duration: still ? Duration.zero : Duration(milliseconds: 1300 + i * 140),
                    curve: const Interval(0.4, 1, curve: Curves.easeOutCubic),
                    builder: (context, v, _) => ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: v,
                        minHeight: 8,
                        color: palette.accent,
                        backgroundColor: palette.text.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

class _First extends StatelessWidget {
  const _First({required this.data, required this.palette});

  final RecapData data;
  final RecapPalette palette;

  @override
  Widget build(BuildContext context) {
    final item = data.first!;
    final image = item.imageUrl ?? '';
    return _Page([
      _Rise(child: Text(context.tr('recap_first_title'), style: _big(palette))),
      const SizedBox(height: 26),
      if (image.startsWith('http'))
        _Rise(
          delay: 250,
          scale: true,
          child: Transform.rotate(
            angle: -0.035,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(DesignTokens.radiusSmall),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 30, offset: const Offset(0, 14)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: AspectRatio(
                  aspectRatio: 1.25,
                  child: CorsNetworkImage(
                    imageUrl: image,
                    fit: BoxFit.cover,
                    errorWidget: ColoredBox(
                      color: palette.bottom,
                      child: Icon(recapTypeIcon(item.type), color: palette.accent, size: 64),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      const SizedBox(height: 28),
      _Rise(
        delay: 500,
        child: Row(children: [
          Icon(recapTypeIcon(item.type), color: palette.accent, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(LocalizedFormat.longDate(item.readAt), style: _small(palette))),
        ]),
      ),
      const SizedBox(height: 6),
      _Rise(
        delay: 600,
        child: Text(HtmlUtils.stripHtml(item.title!),
            maxLines: 4, overflow: TextOverflow.ellipsis, style: _big(palette, 24)),
      ),
    ]);
  }
}

class _Months extends StatelessWidget {
  const _Months({required this.data, required this.palette});

  final RecapData data;
  final RecapPalette palette;

  @override
  Widget build(BuildContext context) {
    final top = data.topMonth;
    final max = data.perMonth[top - 1];
    final still = MediaQuery.disableAnimationsOf(context);
    return _Page([
      _Rise(child: Text(context.tr('recap_month_title'), style: _small(palette))),
      const SizedBox(height: 4),
      _Rise(delay: 700, child: Text(recapMonth(top), style: _big(palette, 48))),
      const SizedBox(height: 26),
      SizedBox(
        height: 210,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var m = data.sinceMonth; m <= 12; m++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (data.perMonth[m - 1] > 0)
                    _Rise(
                      delay: 900 + (m - data.sinceMonth) * 70,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${data.perMonth[m - 1]}',
                            style: AppFonts.uiStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: m == top ? palette.accent : palette.text.withValues(alpha: 0.7))),
                      ),
                    ),
                  const SizedBox(height: 4),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: data.perMonth[m - 1] / max),
                    duration: still ? Duration.zero : Duration(milliseconds: 800 + (m - data.sinceMonth) * 90),
                    curve: Curves.easeOutBack,
                    builder: (context, v, _) => Container(
                      height: math.max(4, 140 * v),
                      decoration: BoxDecoration(
                        color: m == top ? palette.accent : palette.text.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(recapMonthLetter(m),
                      style: AppFonts.uiStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.text)),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 26),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
              child: _Rise(
                  delay: 1100, child: _Tile(value: data.activeDays, label: 'recap_days', palette: palette))),
          if (data.streak >= 2) ...[
            const SizedBox(width: 12),
            Expanded(
                child: _Rise(
                    delay: 1250, child: _Tile(value: data.streak, label: 'recap_streak', palette: palette))),
          ],
        ]),
      ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.label, required this.palette});

  final int value;
  final String label;
  final RecapPalette palette;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: palette.text.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _CountUp(value, delay: 1100, style: _big(palette, 34)),
          const SizedBox(height: 2),
          Text(AppTranslations.t(label), style: _small(palette)),
        ]),
      );
}

class _Time extends StatelessWidget {
  const _Time({required this.data, required this.palette});

  final RecapData data;
  final RecapPalette palette;

  /// Where the hand of the big clock ends.
  double get _turn => switch (data.time) {
        RecapTime.morning => 8 / 12,
        RecapTime.day => 14 / 12,
        RecapTime.evening => 20 / 12,
        RecapTime.night => 24 / 12,
      };

  @override
  Widget build(BuildContext context) {
    final (name, text, icon) = recapTime(data.time);
    return _Page([
      Center(
        child: _Rise(
          scale: true,
          child: SizedBox.square(
            dimension: 230,
            child: Stack(alignment: Alignment.center, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: _turn),
                duration:
                    MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 2200),
                curve: Curves.easeInOutCubic,
                builder: (context, v, _) =>
                    CustomPaint(size: const Size.square(230), painter: _ClockPainter(v, palette)),
              ),
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(color: palette.accent, shape: BoxShape.circle),
                child: Icon(icon, size: 56, color: palette.bottom),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 40),
      _Rise(delay: 500, child: Text(context.tr('recap_time_title'), style: _small(palette))),
      const SizedBox(height: 4),
      _Rise(delay: 1300, child: Text(name, style: _big(palette, 42))),
      const SizedBox(height: 10),
      _Rise(delay: 1500, child: Text(text, style: _body(palette))),
    ]);
  }
}

class _ClockPainter extends CustomPainter {
  _ClockPainter(this.turns, this.palette);

  final double turns;
  final RecapPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 8;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..color = palette.text.withValues(alpha: 0.18);
    canvas.drawCircle(c, r, ring);
    final a = turns * 2 * math.pi;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.min(a, 2 * math.pi),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = palette.accent.withValues(alpha: 0.85),
    );
    canvas.drawCircle(c + Offset(math.sin(a), -math.cos(a)) * r, 11, Paint()..color = palette.text);
  }

  @override
  bool shouldRepaint(_ClockPainter old) => old.turns != turns || old.palette != palette;
}

class _Type extends StatelessWidget {
  const _Type({required this.data, required this.palette, required this.guess, required this.onGuess});

  final RecapData data;
  final RecapPalette palette;
  final RecapType? guess;
  final ValueChanged<RecapType> onGuess;

  @override
  Widget build(BuildContext context) {
    final answered = guess != null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: answered ? _answer(context) : _question(context),
    );
  }

  Widget _question(BuildContext context) => _Page([
        _Rise(child: Text(context.tr('recap_type_ask'), style: _big(palette))),
        const SizedBox(height: 8),
        _Rise(delay: 150, child: Text(context.tr('recap_type_hint'), style: _body(palette))),
        const SizedBox(height: 26),
        for (final (i, t) in RecapType.values.indexed)
          _Rise(
            delay: 300 + i * 110,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(DesignTokens.radiusMedium),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => onGuess(t),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(children: [
                      Icon(recapPersona(t).$3, color: palette.accent, size: 28),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(recapPersona(t).$1,
                            style: AppFonts.uiStyle(fontSize: 18, fontWeight: FontWeight.w700, color: palette.text)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]);

  Widget _answer(BuildContext context) {
    final (name, text, icon) = recapPersona(data.type);
    return _Page([
      _Rise(
        scale: true,
        child: Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(color: palette.accent, shape: BoxShape.circle),
          child: Icon(icon, size: 62, color: Colors.white),
        ),
      ),
      const SizedBox(height: 32),
      _Rise(
        delay: 200,
        child: Text(context.tr(guess == data.type ? 'recap_type_right' : 'recap_type_wrong'), style: _small(palette)),
      ),
      const SizedBox(height: 4),
      _Rise(delay: 350, child: Text(name, style: _big(palette, 44))),
      const SizedBox(height: 12),
      _Rise(delay: 550, child: Text(text, style: _body(palette))),
    ]);
  }
}

/// Favourite verses as a pile of cards: tap or swipe the top one away.
class _Verses extends StatefulWidget {
  const _Verses({required this.data, required this.palette});

  final RecapData data;
  final RecapPalette palette;

  @override
  State<_Verses> createState() => _VersesState();
}

class _VersesState extends State<_Verses> with SingleTickerProviderStateMixin {
  late final _throw = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  int _top = 0;
  double _drag = 0;
  double _side = 1;

  @override
  void dispose() {
    _throw.dispose();
    super.dispose();
  }

  Future<void> _next(double side) async {
    if (_throw.isAnimating || widget.data.verses.length < 2) return;
    HapticFeedback.lightImpact();
    _side = side;
    await _throw.forward(from: 0);
    if (!mounted) return;
    _throw.reset();
    setState(() {
      _top++;
      _drag = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final verses = widget.data.verses;
    final many = verses.length > 1;
    final palette = widget.palette;
    return _Page([
      _Rise(child: Text(context.tr('recap_verses_title'), style: _big(palette))),
      const SizedBox(height: 30),
      _Rise(
        delay: 250,
        child: SizedBox(
          height: 330,
          child: AnimatedBuilder(
            animation: _throw,
            builder: (context, _) => Stack(alignment: Alignment.center, children: [
              for (var depth = math.min(verses.length, 3) - 1; depth >= 0; depth--)
                _card(verses[(_top + depth) % verses.length], depth, many),
            ]),
          ),
        ),
      ),
      if (many) ...[
        const SizedBox(height: 24),
        _Rise(delay: 600, child: Text(context.tr('recap_verses_hint'), style: _small(palette))),
      ],
    ]);
  }

  Widget _card(({String text, String reference}) v, int depth, bool many) {
    final t = Curves.easeIn.transform(_throw.value);
    final d = depth == 0 ? 0.0 : depth - t; // the others move up
    final dx = depth == 0 ? _drag + _side * t * 520 : 0.0;
    final card = Transform.translate(
      offset: Offset(dx, d * 14),
      child: Transform.rotate(
        angle: depth == 0 ? dx * 0.0007 : (depth.isOdd ? 0.045 : -0.04) * d,
        child: Transform.scale(
          scale: 1 - d * 0.05,
          child: Container(
            width: double.infinity,
            height: 290,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Color.lerp(Colors.white, const Color(0xFFE9CFC4), (d / 2).clamp(0, 1)),
              borderRadius: BorderRadius.circular(DesignTokens.radiusLarge),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 22, offset: const Offset(0, 10)),
              ],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    v.text,
                    maxLines: 7,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.uiStyle(
                        fontSize: v.text.length > 160 ? 16 : 20,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: DesignTokens.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(v.reference,
                  style: AppFonts.uiStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: DesignTokens.primaryRed)),
            ]),
          ),
        ),
      ),
    );
    if (depth > 0 || !many) return card;
    return GestureDetector(
      key: const ValueKey('recap_verse'),
      onTap: () => _next(1),
      onHorizontalDragUpdate: (e) {
        if (!_throw.isAnimating) setState(() => _drag += e.delta.dx);
      },
      onHorizontalDragEnd: (_) => _drag.abs() > 70 ? _next(_drag.sign) : setState(() => _drag = 0),
      child: card,
    );
  }
}

class _End extends StatefulWidget {
  const _End({required this.data, required this.palette, required this.onRestart});

  final RecapData data;
  final RecapPalette palette;
  final VoidCallback onRestart;

  @override
  State<_End> createState() => _EndState();
}

class _EndState extends State<_End> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      debugPrint('[Recap] image: $e');
      if (mounted) SnackBarUtils.showError(context, context.tr('recap_image_error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final ok = await RecapShareService.save(context, widget.data);
    if (!mounted) return;
    ok
        ? SnackBarUtils.showSuccess(context, context.tr('image_saved_to_gallery'))
        : SnackBarUtils.showError(context, context.tr('gallery_permission_denied'));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final share = widget.data.total >= 3;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons));
    final label = AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w700);
    return _Page([
      _Rise(child: Text(context.tr('recap_end_title'), style: _big(p, 34))),
      const SizedBox(height: 8),
      _Rise(
        delay: 150,
        child: Text(context.tr(share ? 'recap_end_text' : 'recap_end_text_few'), style: _body(p)),
      ),
      const SizedBox(height: 24),
      if (share) ...[
        Center(
          child: _Rise(
            delay: 300,
            scale: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DesignTokens.radiusLarge),
              child: SizedBox(
                height: 380,
                child: FittedBox(child: RecapShareCard(data: widget.data)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        _Rise(
          delay: 600,
          child: Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _run(() => RecapShareService.share(context, widget.data)),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: DesignTokens.primaryRed,
                  disabledBackgroundColor: Colors.white60,
                  minimumSize: const Size.fromHeight(52),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: shape,
                  textStyle: label,
                ),
                icon: const Icon(Icons.ios_share_rounded, size: 20),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('share'), softWrap: false)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _run(_save),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white54),
                  minimumSize: const Size.fromHeight(52),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: shape,
                  textStyle: label,
                ),
                icon: const Icon(Icons.download_rounded, size: 20),
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('recap_save'), softWrap: false)),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 6),
      ],
      Center(
        child: TextButton.icon(
          onPressed: widget.onRestart,
          style: TextButton.styleFrom(foregroundColor: p.accent, textStyle: label),
          icon: const Icon(Icons.replay_rounded, size: 20),
          label: Text(context.tr('recap_again')),
        ),
      ),
    ]);
  }
}
