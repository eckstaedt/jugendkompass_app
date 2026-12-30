import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/deep_link_service.dart';
import 'package:jugendkompass_app/data/models/impulse_model.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/data/repositories/story_repository.dart';
import 'package:jugendkompass_app/data/repositories/video_repository.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/impulse_provider.dart';
import 'package:jugendkompass_app/domain/providers/story_provider.dart';
import 'package:jugendkompass_app/presentation/screens/story/story_circles.dart';
import 'package:jugendkompass_app/presentation/screens/story/story_screen.dart';
import 'package:jugendkompass_app/presentation/widgets/poster/poster_design.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

Story _story(
  String id, {
  StoryCircle circle = StoryCircle.news,
  int hoursAgo = 2,
  String? headline,
  String subline = '',
  String body = '',
  String theme = 'ink',
  StoryInteraction interaction = StoryInteraction.none,
  List<String> options = const [],
  String actionType = 'none',
  int secondsLeft = 7200,
}) =>
    Story(
      id: id,
      circle: circle,
      postedAt: DateTime.now().subtract(Duration(hours: hoursAgo)),
      endsAt: DateTime.now().add(Duration(seconds: secondsLeft)),
      headline: headline ?? 'Story $id',
      subline: subline,
      body: body,
      theme: theme,
      interaction: interaction,
      options: options,
      actionType: actionType,
    );

class _Repo implements StoryRepository {
  _Repo(this.stories);

  List<Story> stories;
  bool offline = false;
  final calls = <String>[];

  @override
  Future<List<Story>> load(String language) async => offline ? throw Exception('offline') : stories;

  @override
  Future<void> seen(String id) async => calls.add('seen $id');

  @override
  Future<void> react(String id, String? reaction) async => calls.add('react $id $reaction');

  @override
  Future<(int, StoryResults)> answer(String id, int answer) async {
    if (offline) throw Exception('offline');
    calls.add('answer $id $answer');
    return (answer, const StoryResults(total: 4, counts: [3, 1], average: 60, correct: 0));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<_Repo> _pump(WidgetTester tester, List<Story> stories, {Size size = const Size(390, 844)}) async {
  final repo = _Repo(stories);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      storyRepositoryProvider.overrideWithValue(repo),
      dailyImpulsesProvider.overrideWith((ref) async => <ImpulseModel>[]),
    ],
    child: MaterialApp(
      builder: (context, child) => Directionality(
        textDirection: AppTranslations.currentLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: RepaintBoundary(key: const ValueKey('shot'), child: child!),
      ),
      home: const Scaffold(body: SafeArea(child: Column(children: [StoryCircles(), Text('Startseite')]))),
    ),
  ));
  await tester.pump();
  await tester.pump();
  return repo;
}

/// The background moves forever, so pumpAndSettle would never return.
Future<void> _wait(WidgetTester tester, [int ms = 900]) async {
  for (var t = 0; t < ms; t += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(WidgetTester tester, StoryCircle circle) async {
  await tester.tap(find.byKey(ValueKey('story_circle_${circle.name}')));
  await _wait(tester);
}

Finder _headline(String text) => find.byWidgetPredicate((w) => w is PosterHeadline && w.text == text);

/// With the environment variable JK_SHOTS (a folder) the tests also save pictures of the screens.
Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['JK_SHOTS'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot'))).toImage();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    for (final (family, path) in [
      for (final f in Directory('assets/fonts').listSync().whereType<File>())
        if (f.path.endsWith('.ttf'))
          (
            f.path.contains('Inter')
                ? 'Inter'
                : f.path.contains('Archivo')
                    ? 'JKDisplay'
                    : f.path.contains('Unbounded')
                        ? 'JKDisplayCyrillic'
                        : 'JKSerif',
            f.path
          ),
      if (root != null) ('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
      if (Platform.environment['JK_SHOTS'] != null) ('Inter', '/System/Library/Fonts/Apple Color Emoji.ttc'),
    ]) {
      if (!File(path).existsSync()) continue;
      await (FontLoader(family)..addFont(File(path).readAsBytes().then((b) => ByteData.sublistView(b)))).load();
    }
  });
  setUp(() async {
    dotenv.testLoad(fileInput: 'SUPABASE_URL=https://api.jugendkompass.com\nSUPABASE_ANON_KEY=x');
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
    AppTranslations.setLanguage(AppLanguage.de);
  });
  tearDown(() => AppTranslations.setLanguage(AppLanguage.de));

  test('ages come from the server, not from the clock of the phone', () {
    final phone = DateTime(2020);
    final s = Story.fromJson({
      'id': 'a', 'circle': 'something new', 'age_seconds': 3600, 'seconds_left': 60,
      'media_type': 'image', 'media_url': null, 'interaction': 'poll', 'options': ['Ja', 'Nein'],
      'my_answer': 1, 'results': {'total': 3, 'counts': [1, 2], 'average': null, 'correct': null},
    }, now: phone);
    expect(s.postedAt, phone.subtract(const Duration(hours: 1)));
    expect(s.endsAt, phone.add(const Duration(minutes: 1)));
    expect(s.circle, StoryCircle.news);
    expect(s.media, StoryMedia.none);
    expect(s.results!.percent(1), 67);
  });

  test('new circles first, expired stories gone', () {
    final groups = StoryGroup.from([
      _story('1', hoursAgo: 5),
      _story('2', circle: StoryCircle.poll, hoursAgo: 9),
      _story('3', hoursAgo: 8),
      _story('4', circle: StoryCircle.team, secondsLeft: -1),
    ], {'1', '3'});
    expect(groups.map((g) => g.circle), [StoryCircle.poll, StoryCircle.news]);
    expect(groups.last.stories.map((s) => s.id), ['3', '1']);
    expect(groups.last.unseen, isFalse);
  });

  testWidgets('no stories or offline: no circles', (tester) async {
    await _pump(tester, []);
    expect(tester.getSize(find.byType(StoryCircles)).height, 0);
  });

  testWidgets('a circle disappears when its time is over', (tester) async {
    await _pump(tester, [_story('1', secondsLeft: 0)]);
    expect(find.byKey(const ValueKey('story_circle_news')), findsNothing);
  });

  testWidgets('tap through, back, next circle, and an end', (tester) async {
    final repo = await _pump(tester, [
      _story('1', headline: 'Wir ziehen nicht um', subline: 'Alles bleibt, wie es ist.', hoursAgo: 3, actionType: 'post'),
      _story('2', hoursAgo: 2, theme: 'light', headline: 'Neue Ausgabe', body: 'Ab morgen im Heft und in der App.'),
      _story('3', circle: StoryCircle.event, hoursAgo: 5, theme: 'red', headline: 'Jugendabend am Freitag', subline: 'Um 19 Uhr'),
    ]);
    await _shot(tester, 'circles');
    await _open(tester, StoryCircle.news);
    expect(_headline('Wir ziehen nicht um'), findsOneWidget);
    await _shot(tester, 'news');

    await tester.tapAt(const Offset(350, 200));
    await _wait(tester);
    expect(_headline('Neue Ausgabe'), findsOneWidget);
    await _shot(tester, 'light');
    await tester.tapAt(const Offset(20, 200));
    await _wait(tester);
    expect(_headline('Wir ziehen nicht um'), findsOneWidget);

    await tester.fling(find.byKey(const ValueKey('story_tap')), const Offset(-250, 0), 1500);
    await _wait(tester);
    expect(_headline('Jugendabend am Freitag'), findsOneWidget);
    await _shot(tester, 'red');
    await tester.tapAt(const Offset(350, 200));
    await _wait(tester);
    expect(_headline('Das war’s für heute'), findsOneWidget);
    await _shot(tester, 'end');
    expect(repo.calls, ['seen 1', 'seen 2', 'seen 3']);

    await tester.tap(find.text('Schließen'));
    await _wait(tester);
    expect(find.byType(StoryScreen), findsNothing);
    expect(UserPreferencesService.instance.getStringList('stories_seen').toSet(), {'1', '2', '3'});
    await _shot(tester, 'circles_seen');
  });

  testWidgets('goes on by itself; holding pauses; swiping down closes', (tester) async {
    await _pump(tester, [_story('1', hoursAgo: 3), _story('2')]);
    await _open(tester, StoryCircle.news);
    final finger = await tester.startGesture(const Offset(200, 300));
    await _wait(tester, 9000);
    expect(_headline('Story 1'), findsOneWidget);
    await finger.up();
    await _wait(tester, 8000);
    expect(_headline('Story 2'), findsOneWidget);
    await tester.fling(find.byKey(const ValueKey('story_tap')), const Offset(0, 300), 1500);
    await _wait(tester);
    expect(find.byType(StoryScreen), findsNothing);
  });

  testWidgets('poll waits for the answer, shows the result, then goes on', (tester) async {
    final repo = await _pump(tester, [
      _story('p', circle: StoryCircle.poll, hoursAgo: 3, headline: 'Welches Thema als Nächstes?',
          interaction: StoryInteraction.poll, options: ['Freundschaft', 'Zukunft und Beruf']),
      _story('2', circle: StoryCircle.poll),
    ]);
    await _open(tester, StoryCircle.poll);
    await _wait(tester, 12000);
    expect(find.text('Freundschaft'), findsOneWidget);
    await _shot(tester, 'poll');

    // Without a connection it can be answered again.
    repo.offline = true;
    await tester.tap(find.byKey(const ValueKey('story_option_0')));
    await _wait(tester);
    expect(find.text('75 %'), findsNothing);
    repo.offline = false;
    await tester.tap(find.byKey(const ValueKey('story_option_0')));
    await _wait(tester);
    expect(find.text('75 %'), findsOneWidget);
    expect(repo.calls, contains('answer p 0'));
    await _shot(tester, 'poll_result');
    await _wait(tester, 6000);
    expect(_headline('Story 2'), findsOneWidget);
  });

  testWidgets('quiz shows the right answer, reaction can be taken back', (tester) async {
    final repo = await _pump(tester, [
      _story('q', circle: StoryCircle.faith, headline: 'Wer baute die Arche?', interaction: StoryInteraction.quiz, options: ['Noah', 'Mose']),
    ]);
    await _open(tester, StoryCircle.faith);
    await tester.tap(find.byKey(const ValueKey('story_reaction_🔥')));
    await _wait(tester, 300);
    await tester.tap(find.byKey(const ValueKey('story_reaction_🔥')));
    await _wait(tester, 300);
    expect(repo.calls, containsAllInOrder(['react q 🔥', 'react q null']));
    await tester.tap(find.byKey(const ValueKey('story_option_1')));
    await _wait(tester);
    expect(find.textContaining('Leider falsch.'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await _shot(tester, 'quiz');
  });

  testWidgets('slider sends where the finger lets go', (tester) async {
    final repo = await _pump(tester, [
      _story('s', circle: StoryCircle.poll, headline: 'Wie war deine Woche?', interaction: StoryInteraction.slider),
    ]);
    await _open(tester, StoryCircle.poll);
    await tester.drag(find.byKey(const ValueKey('story_slider')), const Offset(500, 0));
    await _wait(tester);
    expect(repo.calls, contains('answer s 100'));
    await _shot(tester, 'slider');
  });

  testWidgets('push opens its story, says so when it is over or offline', (tester) async {
    final repo = await _pump(tester, []);
    final toasts = <String>[];
    AppToast.current.addListener(() {
      final t = AppToast.current.value;
      if (t != null) toasts.add(t.message);
    });
    late BuildContext context;
    late WidgetRef ref;
    Future<void> tap(String id) async {
      final element = tester.element(find.byType(StoryCircles, skipOffstage: false)) as ConsumerStatefulElement;
      (context, ref) = (element, element);
      unawaited(DeepLinkService.instance
          .handleNotificationTap(context: context, ref: ref, data: {'contentType': 'story', 'storyId': id}));
      await _wait(tester);
    }

    // Posted after the list was loaded; the older one of the circle is unseen.
    repo.stories = [_story('1', hoursAgo: 5), _story('2'), _story('3', circle: StoryCircle.team, hoursAgo: 1)];
    await tap('2');
    expect(_headline('Story 2'), findsOneWidget);
    await tap('3');
    expect(find.byType(StoryScreen, skipOffstage: false), findsOneWidget);
    expect(_headline('Story 3'), findsOneWidget);
    await tester.fling(find.byKey(const ValueKey('story_tap')), const Offset(0, 300), 1500);
    await _wait(tester);

    await tap('gone');
    repo.offline = true;
    repo.stories = [];
    await tap('new');
    expect(find.byType(StoryScreen), findsNothing);
    await _wait(tester, 3500); // the toast goes by itself
    expect(toasts, [startsWith('Diese Story ist schon'), startsWith('Die Story konnte nicht')]);
  });

  testWidgets('long text fits on a small phone in every language', (tester) async {
    for (final lang in AppLanguage.availableLanguages) {
      await UserPreferencesService.instance.setLanguage(lang.locale.languageCode);
      await _pump(tester, size: const Size(320, 568), [
        _story('1', headline: 'Jugendgottesdienstvorbereitungstreffen am Samstag', subline: 'Zweite Zeile ' * 8,
            body: 'Ein langer Text. ' * 20, interaction: StoryInteraction.poll,
            options: ['Eine recht lange Antwort, die umbrechen muss', 'B', 'C', 'D'], actionType: 'post'),
      ]);
      await _open(tester, StoryCircle.news);
      expect(tester.takeException(), isNull, reason: lang.name);
      expect(AppTranslations.currentLanguage, lang);
      // Smaller, but over the full width, and the button still works.
      final box = tester.getRect(find.byKey(const ValueKey('story_option_0')));
      expect(box.width, closeTo(320 - 56, 2), reason: lang.name);
      await tester.tap(find.byKey(const ValueKey('story_option_0')));
      await _wait(tester);
      expect(find.text('75 %'), findsOneWidget, reason: lang.name);
      await _shot(tester, 'small_${lang.name}');
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('push with the content id opens the video (videos.id is a number)', () async {
    final asked = <String>[];
    final repo = VideoRepository(SupabaseClient('https://x.supabase.co', 'key',
        httpClient: MockClient((request) async {
      final q = request.url.queryParameters;
      asked.addAll([for (final k in ['id', 'content_id']) if (q[k] != null) '$k ${q[k]}']);
      // Like Postgres: a UUID is no integer.
      if (q['id'] != null && int.tryParse(q['id']!.substring(3)) == null) {
        return http.Response('{"message":"invalid input syntax for type integer","code":"22P02"}', 400, request: request);
      }
      return http.Response(jsonEncode([
        {'id': 164, 'content_id': 'c0a80101-0000-4000-8000-000000000001', 'title': 'Wehrpflicht', 'url': 'https://x/v.mp4', 'created_at': '2026-12-30T10:00:00Z'},
      ]), 200, headers: {'content-type': 'application/json'}, request: request);
    })));
    final byContent = await repo.getVideoByAnyId('c0a80101-0000-4000-8000-000000000001', 'de');
    expect(byContent?.title, 'Wehrpflicht');
    final byId = await repo.getVideoByAnyId('164', 'de');
    expect(byId?.title, 'Wehrpflicht');
    expect(asked, ['content_id eq.c0a80101-0000-4000-8000-000000000001', 'id eq.164']);
  });
}
