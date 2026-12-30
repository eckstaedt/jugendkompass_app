import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/deep_link_service.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/impulse_provider.dart';
import 'package:jugendkompass_app/domain/providers/story_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/fade_page_route.dart';
import 'package:jugendkompass_app/presentation/screens/impulse/impulse_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/story/story_fit.dart';
import 'package:jugendkompass_app/presentation/screens/story/story_interactions.dart';
import 'package:jugendkompass_app/presentation/screens/story/story_texts.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:jugendkompass_app/presentation/widgets/poster/poster_background.dart';
import 'package:jugendkompass_app/presentation/widgets/poster/poster_design.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

/// Stories in full screen: tap for the next one, tap on the left for
/// the previous one, hold to pause, swipe sideways for the next circle, swipe
/// down to close. Ends with "that's it for today" instead of starting over.
class StoryScreen extends ConsumerStatefulWidget {
  const StoryScreen({super.key, required this.groups, required this.initialGroup, this.initialStory, this.seen = const {}});

  /// Fixed while the screen is open, also when a story expires meanwhile.
  final List<StoryGroup> groups;
  final int initialGroup;

  /// Starts with this story of the group (push), otherwise with the first unseen one.
  final String? initialStory;
  final Set<String> seen;

  @override
  ConsumerState<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends ConsumerState<StoryScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _resultTime = Duration(seconds: 5);

  late final _clock = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(1);
    });

  late int _group = widget.initialGroup;
  late int _index = _start();
  bool _end = false;
  bool _forward = true;

  /// Counts shown stories: late images and videos of an older one are ignored.
  int _turn = 0;

  VideoPlayerController? _video;
  bool _muted = false;

  bool _ready = false;
  bool _held = false;
  bool _covered = false;
  bool _background = false;

  List<Story> get _stories => widget.groups[_group].stories;

  /// With the own answer and reaction, which only the provider knows.
  Story get _story {
    final s = _stories[_index];
    final live = ref.read(storiesProvider).valueOrNull?.stories.where((x) => x.id == s.id);
    return live == null || live.isEmpty ? s : live.first;
  }

  int _start() {
    final i = _stories.indexWhere((s) => s.id == widget.initialStory);
    return i < 0 ? _firstUnseen(_group) : i;
  }

  int _firstUnseen(int group) {
    final i = widget.groups[group].stories.indexWhere((s) => !widget.seen.contains(s.id));
    return i < 0 ? 0 : i;
  }

  /// Polls wait for the answer, screen reader users decide themselves.
  bool get _waits =>
      _end ||
      (_story.interaction != StoryInteraction.none && !_story.answered) ||
      MediaQuery.of(context).accessibleNavigation;

  /// The video's own length is the time of the story.
  bool _runsByVideo(Story s) => _video != null && s.interaction == StoryInteraction.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _show();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // An article, a video or a window above: wait until it is closed.
    final covered = !(ModalRoute.of(context)?.isCurrent ?? true);
    if (covered == _covered) return;
    _covered = covered;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _background = state != AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    _video?.dispose();
    super.dispose();
  }

  // ── Time ──

  Future<void> _show() async {
    final turn = ++_turn;
    _clock
      ..stop()
      ..value = 0;
    final old = _video;
    _video = null;
    _ready = false;
    if (old != null) unawaited(old.dispose());
    if (_end) return setState(() {});

    final story = _story;
    _clock.duration = story.duration;
    ref.read(storiesProvider.notifier).markSeen(story.id);
    setState(() {});

    if (story.media == StoryMedia.video) {
      final video = VideoPlayerController.networkUrl(Uri.parse(story.mediaUrl!));
      try {
        await video.initialize().timeout(const Duration(seconds: 15));
        if (!mounted || turn != _turn) return unawaited(video.dispose());
        ref.read(audioServiceProvider).pause();
        await video.setVolume(_muted ? 0 : 1);
        await video.setLooping(story.interaction != StoryInteraction.none);
        if (!mounted || turn != _turn) return unawaited(video.dispose());
        _video = video;
        if (video.value.duration > Duration.zero) video.addListener(_followVideo);
      } catch (e) {
        // The text stays readable without the video.
        debugPrint('[Story] video: $e');
        unawaited(video.dispose());
      }
    } else if (story.media == StoryMedia.image) {
      // The time starts with the picture, but never waits longer than this.
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    if (!mounted || turn != _turn) return;
    setState(() => _ready = true);
    _sync();
  }

  void _followVideo() {
    final v = _video?.value;
    if (v == null || !_ready || !_runsByVideo(_story)) return;
    if (v.hasError || (v.duration > Duration.zero && v.position >= v.duration)) {
      _video?.removeListener(_followVideo);
      if (_waits) return;
      scheduleMicrotask(() {
        if (mounted) _go(1);
      });
      return;
    }
    // Below 1, which would count as finished.
    _clock.value = (v.position.inMilliseconds / v.duration.inMilliseconds).clamp(0, 0.999);
  }

  /// Runs or stops clock and video, whatever just changed.
  void _sync() {
    if (!mounted || !_ready || _end) return;
    final run = !_held && !_covered && !_background;
    final video = _video;
    if (video != null) unawaited(run ? video.play() : video.pause());
    if (_runsByVideo(_story)) return;
    if (run && !_waits) {
      if (!_clock.isCompleted) _clock.forward();
    } else {
      _clock.stop();
    }
  }

  void _hold(bool on) {
    setState(() => _held = on);
    _sync();
  }

  // ── Moving ──

  void _go(int step) {
    if (!mounted) return;
    final next = _index + step;
    if (_end) {
      if (step > 0) return;
      setState(() => _end = false);
      _show();
    } else if (next >= 0 && next < _stories.length) {
      HapticFeedback.selectionClick();
      _forward = step > 0;
      _index = next;
      _show();
    } else {
      _goGroup(step);
    }
  }

  void _goGroup(int step) {
    if (_end) return _go(step);
    final next = _group + step;
    if (next < 0) return;
    HapticFeedback.selectionClick();
    _forward = step > 0;
    if (next >= widget.groups.length) {
      _end = true;
    } else {
      _group = next;
      _index = step > 0 ? _firstUnseen(next) : 0;
    }
    _show();
  }

  // ── Taking part ──

  Future<void> _answer(int answer) async {
    final turn = _turn;
    HapticFeedback.mediumImpact();
    try {
      await ref.read(storiesProvider.notifier).answer(_story.id, answer);
    } catch (e) {
      debugPrint('[Story] answer: $e');
      AppToast.show(AppTranslations.t('poll_vote_error'), kind: AppToastKind.error);
      return;
    }
    if (!mounted || turn != _turn) return;
    // Time to read the result.
    _clock
      ..duration = _resultTime
      ..value = 0;
    _sync();
  }

  void _react(String emoji) {
    HapticFeedback.lightImpact();
    ref.read(storiesProvider.notifier).react(_story.id, _story.myReaction == emoji ? null : emoji);
  }

  Future<void> _openTarget() async {
    final story = _story;
    if (story.actionType == 'url') {
      final uri = Uri.tryParse(story.actionId ?? '');
      if (uri != null && uri.hasScheme) await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    _hold(true);
    await DeepLinkService.instance.handleNotificationTap(
      context: context,
      ref: ref,
      data: {'contentType': story.actionType, 'contentId': ?story.actionId},
    );
    if (mounted) _hold(false);
  }

  void _toggleSound() {
    setState(() => _muted = !_muted);
    _video?.setVolume(_muted ? 0 : 1);
  }

  // ── View ──

  static PosterPalette _paletteOf(Story s) => s.media != StoryMedia.none
      ? PosterPalette.ink
      : switch (s.theme) {
          'red' => PosterPalette.red,
          'light' => PosterPalette.light,
          _ => PosterPalette.ink,
        };

  @override
  Widget build(BuildContext context) {
    ref.watch(storiesProvider);
    final story = _story;
    final palette = _end ? PosterPalette.ink : _paletteOf(story);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final page = widget.groups.take(_group).fold(0, (n, g) => n + g.stories.length) + _index + (_end ? 1 : 0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: identical(palette, PosterPalette.light) ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Scaffold(
          backgroundColor: palette.background,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PosterBackground(palette: palette, page: page),
              if (!_end && story.media != StoryMedia.none) _Media(key: ValueKey(story.id), story: story, video: _video),
              GestureDetector(
                key: const ValueKey('story_tap'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final x = d.globalPosition.dx / MediaQuery.sizeOf(context).width;
                  _go((rtl ? 1 - x : x) < 0.3 ? -1 : 1);
                },
                onLongPressStart: (_) => _hold(true),
                onLongPressEnd: (_) => _hold(false),
                onLongPressCancel: () {
                  if (_held) _hold(false);
                },
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) > 300) Navigator.of(context).maybePop();
                },
                onHorizontalDragEnd: (d) {
                  final v = (d.primaryVelocity ?? 0) * (rtl ? -1 : 1);
                  if (v.abs() > 300) _goGroup(v < 0 ? 1 : -1);
                },
                child: SafeArea(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final entering = child.key == ValueKey(page);
                      final side = (entering == _forward ? 1 : -1) * (rtl ? -1 : 1);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(begin: Offset(0.2 * side, 0), end: Offset.zero).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: _end
                        ? _EndPage(key: ValueKey(page), palette: palette)
                        : _StoryPage(
                            key: ValueKey(page),
                            story: story,
                            palette: palette,
                            onAnswer: _answer,
                            onReact: _react,
                            onOpen: _openTarget,
                          ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: SafeArea(
                  child: AnimatedOpacity(
                    // Holding shows the picture alone.
                    opacity: _held ? 0 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: _header(story, palette),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(Story story, PosterPalette palette) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(18, 10, 6, 0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_end)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: AnimatedBuilder(
              animation: _clock,
              builder: (context, _) => Row(
                children: [
                  for (var i = 0; i < _stories.length; i++)
                    Expanded(
                      child: Container(
                        height: 3,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: palette.text.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: i < _index
                              ? 1
                              : i == _index
                              ? _clock.value
                              : 0,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: palette.text, borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Row(
          children: [
            if (!_end) ...[
              PosterMark(size: 26, palette: palette),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: storyCircleLabel(story.circle),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: '  ${storyAge(story.postedAt)}',
                        style: TextStyle(color: palette.text.withValues(alpha: 0.7)),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.uiStyle(fontSize: 14, color: palette.text),
                ),
              ),
            ] else
              const Spacer(),
            if (!_end && story.media == StoryMedia.video)
              IconButton(
                tooltip: context.tr(_muted ? 'story_sound_on' : 'story_sound_off'),
                onPressed: _toggleSound,
                icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: palette.text),
              ),
            IconButton(
              tooltip: context.tr('close'),
              onPressed: () => Navigator.of(context).maybePop(),
              icon: Icon(Icons.close_rounded, color: palette.text, size: 28),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Picture or video over the whole screen, darker where the text stands.
class _Media extends StatelessWidget {
  const _Media({super.key, required this.story, required this.video});

  final Story story;
  final VideoPlayerController? video;

  @override
  Widget build(BuildContext context) {
    final v = video;
    final hasText =
        story.headline.isNotEmpty ||
        story.subline.isNotEmpty ||
        story.body.isNotEmpty ||
        story.interaction != StoryInteraction.none;
    final shade = PosterPalette.ink.background;
    double alpha(String position) => !hasText
        ? 0
        : story.textPosition == position
        ? 0.78
        : 0.12;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (story.media == StoryMedia.image)
          CorsNetworkImage(
            imageUrl: story.mediaUrl!,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            placeholder: const SizedBox.shrink(),
            errorWidget: const SizedBox.shrink(),
          )
        else if (v != null)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v)),
          )
        else
          Center(child: CircularProgressIndicator(color: PosterPalette.ink.text, strokeWidth: 2)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // The bars on top and the reactions below are always readable.
              colors: [
                shade.withValues(alpha: 0.6),
                shade.withValues(alpha: alpha('top')),
                shade.withValues(alpha: alpha('center')),
                shade.withValues(alpha: alpha('bottom')),
                shade.withValues(alpha: 0.7),
              ],
              stops: const [0, 0.22, 0.5, 0.75, 1],
            ),
          ),
        ),
      ],
    );
  }
}

class _StoryPage extends StatelessWidget {
  const _StoryPage({
    super.key,
    required this.story,
    required this.palette,
    required this.onAnswer,
    required this.onReact,
    required this.onOpen,
  });

  final Story story;
  final PosterPalette palette;
  final Future<void> Function(int) onAnswer;
  final void Function(String) onReact;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final alignment = switch (story.textPosition) {
      'top' => -1.0,
      'bottom' => 1.0,
      _ => 0.0,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 76, 28, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: StoryFit(
              alignment: alignment,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (story.headline.isNotEmpty) PosterHeadline(story.headline, size: 40, palette: palette),
                  if (story.subline.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(story.subline, style: AppFonts.serif(fontSize: 25, color: palette.text)),
                  ],
                  if (story.body.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      story.body,
                      style: AppFonts.uiStyle(
                        fontSize: 18,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                        color: palette.text.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                  if (story.interaction != StoryInteraction.none) ...[
                    const SizedBox(height: 26),
                    StoryInteractionView(story: story, palette: palette, onAnswer: onAnswer),
                  ],
                ],
              ),
            ),
          ),
          if (story.hasAction) ...[
            const SizedBox(height: 14),
            StoryButton(
              label: story.buttonLabel.isEmpty ? context.tr('story_open') : story.buttonLabel,
              palette: palette,
              onTap: onOpen,
            ),
          ],
          if (story.reactions) ...[
            const SizedBox(height: 14),
            StoryReactions(selected: story.myReaction, palette: palette, onTap: onReact),
          ],
        ],
      ),
    );
  }
}

/// After the last story: an end instead of an endless feed.
class _EndPage extends ConsumerWidget {
  const _EndPage({super.key, required this.palette});

  final PosterPalette palette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final impulses = ref.watch(dailyImpulsesProvider).valueOrNull ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 76, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PosterMark(size: 80, palette: palette),
                const SizedBox(height: 28),
                PosterHeadline(context.tr('story_end_title'), size: 36, palette: palette),
                if (impulses.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(context.tr('story_end_text'), style: AppFonts.serif(fontSize: 23, color: palette.text)),
                ],
              ],
            ),
          ),
          if (impulses.isNotEmpty) ...[
            StoryButton(
              label: context.tr('story_end_impulse'),
              palette: palette,
              onTap: () => Navigator.of(
                context,
              ).pushReplacement(FadePageRoute<void>(builder: (_) => ImpulseDetailScreen(impulse: impulses.first))),
            ),
            const SizedBox(height: 6),
          ],
          TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(
              context.tr('close'),
              style: AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w600, color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}
