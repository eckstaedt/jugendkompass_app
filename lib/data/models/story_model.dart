/// The circles on the home screen, in the order of the admin.
enum StoryCircle {
  news,
  poll,
  event,
  faith,
  team;

  static StoryCircle parse(Object? value) => values.asNameMap()[value] ?? news;
}

enum StoryMedia { none, image, video }

enum StoryInteraction { none, poll, quiz, slider }

/// Votes of a poll or quiz, average of a slider. The server sends them only
/// after the own answer.
class StoryResults {
  const StoryResults({required this.total, this.counts = const [], this.average, this.correct});

  final int total;
  final List<int> counts;
  final int? average;
  final int? correct;

  static StoryResults? parse(Object? json) => json is! Map
      ? null
      : StoryResults(
          total: (json['total'] as num?)?.toInt() ?? 0,
          counts: [for (final n in (json['counts'] as List?) ?? const []) (n as num).toInt()],
          average: (json['average'] as num?)?.round(),
          correct: (json['correct'] as num?)?.toInt(),
        );

  int percent(int option) =>
      total == 0 || option >= counts.length ? 0 : (counts[option] * 100 / total).round();
}

/// One story: a short message or poll that disappears after 24 hours.
class Story {
  const Story({
    required this.id,
    required this.circle,
    required this.postedAt,
    required this.endsAt,
    this.theme = 'ink',
    this.media = StoryMedia.none,
    this.mediaUrl,
    this.textPosition = 'center',
    this.headline = '',
    this.subline = '',
    this.body = '',
    this.duration = const Duration(seconds: 7),
    this.interaction = StoryInteraction.none,
    this.options = const [],
    this.sliderEmoji = '🔥',
    this.reactions = true,
    this.actionType = 'none',
    this.actionId,
    this.buttonLabel = '',
    this.myReaction,
    this.myAnswer,
    this.results,
  });

  /// [now]: the server sends ages in seconds, so a wrong phone clock is harmless.
  factory Story.fromJson(Map<String, dynamic> j, {DateTime? now}) {
    final at = now ?? DateTime.now();
    Duration seconds(String key) => Duration(seconds: (j[key] as num?)?.toInt() ?? 0);
    final url = j['media_url'] as String?;
    return Story(
      id: j['id'].toString(),
      circle: StoryCircle.parse(j['circle']),
      postedAt: at.subtract(seconds('age_seconds')),
      endsAt: at.add(seconds('seconds_left')),
      theme: j['theme'] as String? ?? 'ink',
      media: url == null ? StoryMedia.none : StoryMedia.values.asNameMap()[j['media_type']] ?? StoryMedia.none,
      mediaUrl: url,
      textPosition: j['text_position'] as String? ?? 'center',
      headline: (j['headline'] as String? ?? '').trim(),
      subline: (j['subline'] as String? ?? '').trim(),
      body: (j['body'] as String? ?? '').trim(),
      duration: Duration(seconds: (j['duration_seconds'] as num?)?.toInt() ?? 7),
      interaction: StoryInteraction.values.asNameMap()[j['interaction']] ?? StoryInteraction.none,
      options: [for (final o in (j['options'] as List?) ?? const []) '$o'],
      sliderEmoji: j['slider_emoji'] as String? ?? '🔥',
      reactions: j['reactions'] as bool? ?? true,
      actionType: j['action_type'] as String? ?? 'none',
      actionId: j['action_id'] as String?,
      buttonLabel: (j['button_label'] as String? ?? '').trim(),
      myReaction: j['my_reaction'] as String?,
      myAnswer: (j['my_answer'] as num?)?.toInt(),
      results: StoryResults.parse(j['results']),
    );
  }

  final String id;
  final StoryCircle circle;
  final DateTime postedAt;
  final DateTime endsAt;

  /// Colours: ink, red or light.
  final String theme;
  final StoryMedia media;
  final String? mediaUrl;

  /// top, center or bottom
  final String textPosition;
  final String headline;
  final String subline;
  final String body;
  final Duration duration;
  final StoryInteraction interaction;
  final List<String> options;
  final String sliderEmoji;
  final bool reactions;

  /// Target of the button, the same names as in push messages.
  final String actionType;
  final String? actionId;
  final String buttonLabel;

  final String? myReaction;

  /// Index of the option, or 0 to 100 on the slider.
  final int? myAnswer;
  final StoryResults? results;

  bool get hasAction => actionType != 'none';
  bool get answered => myAnswer != null;

  Story answeredWith(int answer, StoryResults results) => _copy(answer: answer, results: results);

  Story reactedWith(String? reaction) => _copy(reaction: (reaction,));

  Story _copy({int? answer, StoryResults? results, (String?,)? reaction}) => Story(
        id: id,
        circle: circle,
        postedAt: postedAt,
        endsAt: endsAt,
        theme: theme,
        media: media,
        mediaUrl: mediaUrl,
        textPosition: textPosition,
        headline: headline,
        subline: subline,
        body: body,
        duration: duration,
        interaction: interaction,
        options: options,
        sliderEmoji: sliderEmoji,
        reactions: reactions,
        actionType: actionType,
        actionId: actionId,
        buttonLabel: buttonLabel,
        myReaction: reaction == null ? myReaction : reaction.$1,
        myAnswer: answer ?? myAnswer,
        results: results ?? this.results,
      );
}

/// All stories of one circle, the oldest first.
class StoryGroup {
  const StoryGroup(this.circle, this.stories, {required this.unseen});

  final StoryCircle circle;
  final List<Story> stories;
  final bool unseen;

  /// Circles with something new first, then the one with the newest story.
  static List<StoryGroup> from(List<Story> stories, Set<String> seen, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final byCircle = <StoryCircle, List<Story>>{};
    for (final s in stories) {
      if (s.endsAt.isAfter(at)) byCircle.putIfAbsent(s.circle, () => []).add(s);
    }
    final groups = [
      for (final MapEntry(:key, :value) in byCircle.entries)
        StoryGroup(key, value..sort((a, b) => a.postedAt.compareTo(b.postedAt)),
            unseen: value.any((s) => !seen.contains(s.id))),
    ];
    return groups
      ..sort((a, b) => a.unseen != b.unseen
          ? (a.unseen ? -1 : 1)
          : b.stories.last.postedAt.compareTo(a.stories.last.postedAt));
  }
}
