import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/presentation/widgets/poster/poster_design.dart';

/// Poll, quiz or slider of a story, with the result after the answer.
class StoryInteractionView extends StatefulWidget {
  const StoryInteractionView({super.key, required this.story, required this.palette, required this.onAnswer});

  final Story story;
  final PosterPalette palette;
  final Future<void> Function(int) onAnswer;

  @override
  State<StoryInteractionView> createState() => _StoryInteractionViewState();
}

class _StoryInteractionViewState extends State<StoryInteractionView> {
  /// The tapped option until the server has answered.
  int? _sending;

  Future<void> _send(int answer) async {
    if (_sending != null || widget.story.answered) return;
    setState(() => _sending = answer);
    await widget.onAnswer(answer);
    if (mounted) setState(() => _sending = null);
  }

  @override
  Widget build(BuildContext context) {
    final story = widget.story;
    final results = story.results;
    final p = widget.palette;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (story.interaction == StoryInteraction.slider)
        _Slider(story: story, palette: p, sending: _sending, onAnswer: _send)
      else
        for (var i = 0; i < story.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Option(
              key: ValueKey('story_option_$i'),
              text: story.options[i],
              palette: p,
              mine: story.myAnswer == i || _sending == i,
              percent: story.answered ? results?.percent(i) : null,
              right: story.answered && story.interaction == StoryInteraction.quiz ? results?.correct == i : null,
              onTap: story.answered ? null : () => _send(i),
            ),
          ),
      if (story.answered && results != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            [
              if (story.interaction == StoryInteraction.quiz)
                context.tr(results.correct == story.myAnswer ? 'story_quiz_right' : 'story_quiz_wrong'),
              context.tr('story_votes', {'count': '${results.total}'}),
            ].join('  '),
            style: AppFonts.uiStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text.withValues(alpha: 0.8)),
          ),
        ),
    ]);
  }
}

class _Option extends StatelessWidget {
  const _Option({
    super.key,
    required this.text,
    required this.palette,
    required this.mine,
    required this.percent,
    required this.right,
    required this.onTap,
  });

  final String text;
  final PosterPalette palette;
  final bool mine;

  /// Null before the answer.
  final int? percent;

  /// Quiz after the answer: is this the right one?
  final bool? right;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final bar = switch (right) {
      true => DesignTokens.successColor,
      false when !mine => p.text.withValues(alpha: 0.16),
      _ => mine ? p.accent : p.text.withValues(alpha: 0.16),
    };
    return Semantics(
      button: onTap != null,
      selected: mine,
      child: Material(
        color: p.card.withValues(alpha: 0.88),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: mine ? p.text : p.text.withValues(alpha: 0.22), width: mine ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            if (percent != null)
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: percent! / 100),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, w, _) => FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: w,
                    child: ColoredBox(color: bar),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              child: Row(children: [
                Expanded(
                  child: Text(
                    text,
                    style: AppFonts.uiStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text),
                  ),
                ),
                if (right != null && (right! || mine)) ...[
                  const SizedBox(width: 8),
                  Icon(right! ? Icons.check_rounded : Icons.close_rounded, color: p.text, size: 20),
                ],
                if (percent != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    '$percent %',
                    style: AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.text),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Emoji on a line: drag and let go. Afterwards a mark shows the average.
class _Slider extends StatefulWidget {
  const _Slider({required this.story, required this.palette, required this.sending, required this.onAnswer});

  final Story story;
  final PosterPalette palette;
  final int? sending;
  final void Function(int) onAnswer;

  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  static const _thumb = 46.0;

  double _value = 0.5;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final story = widget.story;
    final average = story.results?.average;
    final fixed = story.myAnswer ?? widget.sending;
    final value = fixed == null ? _value : fixed / 100;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Semantics(
      slider: true,
      value: '${(value * 100).round()} %',
      increasedValue: '${((value + 0.1).clamp(0, 1) * 100).round()} %',
      decreasedValue: '${((value - 0.1).clamp(0, 1) * 100).round()} %',
      onIncrease: fixed != null ? null : () => setState(() => _value = (_value + 0.1).clamp(0, 1)),
      onDecrease: fixed != null ? null : () => setState(() => _value = (_value - 0.1).clamp(0, 1)),
      onTap: fixed != null ? null : () => widget.onAnswer((_value * 100).round()),
      child: LayoutBuilder(builder: (context, box) {
        final way = box.maxWidth - _thumb;
        void move(double dx) => setState(() {
              final v = ((dx - _thumb / 2) / way).clamp(0.0, 1.0);
              _value = rtl ? 1 - v : v;
            });
        void send() => widget.onAnswer((_value * 100).round());
        return GestureDetector(
          key: const ValueKey('story_slider'),
          behavior: HitTestBehavior.opaque,
          onTapUp: fixed != null
              ? null
              : (d) {
                  move(d.localPosition.dx);
                  send();
                },
          onHorizontalDragStart: fixed != null ? null : (d) => move(d.localPosition.dx),
          onHorizontalDragUpdate: fixed != null ? null : (d) => move(d.localPosition.dx),
          onHorizontalDragEnd: fixed != null ? null : (_) => send(),
          child: SizedBox(
            height: 74,
            child: Stack(alignment: AlignmentDirectional.centerStart, children: [
              Container(
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: p.text.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              Container(
                height: 14,
                width: way * value + _thumb / 2,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(7)),
              ),
              if (average != null)
                PositionedDirectional(
                  start: way * average / 100 + _thumb / 2 - 2,
                  top: 18,
                  bottom: 18,
                  child: Container(
                    width: 4,
                    decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              PositionedDirectional(
                start: way * value,
                width: _thumb,
                child: Text(story.sliderEmoji, textAlign: TextAlign.center, style: const TextStyle(fontSize: 36)),
              ),
            ]),
          ),
        );
      }),
    );
  }
}

/// Button in the poster's accent colour.
class StoryButton extends StatelessWidget {
  const StoryButton({super.key, required this.label, required this.palette, required this.onTap});

  final String label;
  final PosterPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: palette.accent,
          foregroundColor: palette.onAccent,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppFonts.uiStyle(fontSize: 17, fontWeight: FontWeight.w700, color: palette.onAccent),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
}

class StoryReactions extends StatelessWidget {
  const StoryReactions({super.key, required this.selected, required this.palette, required this.onTap});

  /// The same set as in the database (story_responses.reaction).
  static const emojis = ['❤️', '🙏', '🔥', '👏', '😮'];

  final String? selected;
  final PosterPalette palette;
  final void Function(String) onTap;

  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final e in emojis)
          Semantics(
            button: true,
            selected: selected == e,
            child: GestureDetector(
              key: ValueKey('story_reaction_$e'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(e),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 52,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected == e ? palette.accent : palette.text.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: AnimatedScale(
                  scale: selected == e ? 1.2 : 1,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  child: Text(e, style: const TextStyle(fontSize: 23)),
                ),
              ),
            ),
          ),
      ]);
}
