import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/domain/providers/story_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/fade_page_route.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show kStoryRouteName;
import 'package:jugendkompass_app/presentation/screens/story/story_screen.dart';
import 'package:jugendkompass_app/presentation/screens/story/story_texts.dart';
import 'package:jugendkompass_app/presentation/widgets/poster/poster_design.dart';

/// Row of circles above the verse of the day; takes no space without stories.
class StoryCircles extends ConsumerStatefulWidget {
  const StoryCircles({super.key});

  @override
  ConsumerState<StoryCircles> createState() => _StoryCirclesState();
}

class _StoryCirclesState extends ConsumerState<StoryCircles> with WidgetsBindingObserver {
  Timer? _expiry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _expiry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Not while a story is open: its list must stay the same.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final loaded = ref.read(storiesProvider.notifier).loadedAt;
    if (loaded == null || DateTime.now().difference(loaded) > const Duration(minutes: 2)) {
      ref.invalidate(storiesProvider);
    }
  }

  /// A circle disappears by itself while the home screen stays open.
  void _scheduleExpiry(List<StoryGroup> groups) {
    _expiry?.cancel();
    final ends = [for (final g in groups) for (final s in g.stories) s.endsAt]..sort();
    if (ends.isEmpty) return;
    _expiry = Timer(ends.first.difference(DateTime.now()) + const Duration(seconds: 1), () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(storiesProvider).valueOrNull;
    final groups = state == null ? const <StoryGroup>[] : StoryGroup.from(state.stories, state.seen);
    _scheduleExpiry(groups);
    if (groups.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal - 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < groups.length; i++)
            _Circle(
              group: groups[i],
              onTap: () => Navigator.of(context).push(FadePageRoute<void>(
                settings: const RouteSettings(name: kStoryRouteName),
                builder: (_) => StoryScreen(groups: groups, initialGroup: i, seen: state!.seen),
              )),
            ),
        ]),
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.group, required this.onTap});

  final StoryGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final label = storyCircleLabel(group.circle);
    return Semantics(
      button: true,
      label: '${context.tr('stories_name')}: $label${group.unseen ? ', ${context.tr('story_new')}' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey('story_circle_${group.circle.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 86,
          child: Column(children: [
            CustomPaint(
              size: const Size.square(72),
              painter: _CirclePainter(
                ring: group.unseen
                    ? DesignTokens.primaryRed
                    : DesignTokens.getTextSecondary(brightness).withValues(alpha: 0.35),
                ringWidth: group.unseen ? 3 : 1.5,
              ),
              child: SizedBox.square(
                dimension: 72,
                child: Icon(storyCircleIcon(group.circle), color: PosterPalette.ink.text, size: 28),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.uiStyle(
                fontSize: 12,
                fontWeight: group.unseen ? FontWeight.w700 : FontWeight.w500,
                color: group.unseen
                    ? DesignTokens.getTextPrimary(brightness)
                    : DesignTokens.getTextSecondary(brightness),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The poster as a small disc: dark, red light in the corner, a thin compass
/// and the slanted bar behind the icon.
class _CirclePainter extends CustomPainter {
  const _CirclePainter({required this.ring, required this.ringWidth});

  final Color ring;
  final double ringWidth;

  @override
  void paint(Canvas canvas, Size size) {
    const palette = PosterPalette.ink;
    final c = size.center(Offset.zero);
    final outer = size.width / 2;
    canvas.drawCircle(
        c,
        outer - ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringWidth
          ..color = ring);

    final r = outer - 6;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
    canvas.drawPaint(Paint()..color = palette.background);
    final glow = c + Offset(-r * 0.7, -r * 0.7);
    canvas.drawCircle(
        glow,
        r * 1.5,
        Paint()
          ..shader = RadialGradient(colors: [palette.glow, palette.glow.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: glow, radius: r * 1.5)));
    canvas.translate(c.dx, c.dy);
    canvas.rotate(math.pi / 4);
    canvas.drawPath(
        posterNeedle(r * 0.95, r * 0.24),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = palette.text.withValues(alpha: 0.18));
    canvas.restore();
    drawPosterBar(
        canvas, Rect.fromLTRB(c.dx - r * 0.55, c.dy + r * 0.3, c.dx + r * 0.6, c.dy + r * 0.56), palette.accent);
  }

  @override
  bool shouldRepaint(_CirclePainter old) => old.ring != ring || old.ringWidth != ringWidth;
}
