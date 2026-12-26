import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jugendkompass_app/app.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/localized_format.dart';
import 'package:jugendkompass_app/data/models/feedback_thread.dart';
import 'package:jugendkompass_app/data/models/poll_model.dart';
import 'package:jugendkompass_app/data/repositories/feedback_repository.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';
import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'package:jugendkompass_app/domain/providers/poll_provider.dart';
import 'package:jugendkompass_app/data/models/poll_vote_model.dart';
import 'package:jugendkompass_app/presentation/screens/home/widgets/verse_card.dart';
import 'package:jugendkompass_app/presentation/screens/poll/poll_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/profile/feedback_screen.dart';
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFeedback extends FeedbackRepository {
  List<FeedbackMessage> messages = [
    FeedbackMessage(
      id: 'm1',
      fromTeam: true,
      text: 'Danke dir! Das bauen wir ein.',
      createdAt: DateTime.now(),
      seen: false,
    ),
  ];
  int seenCalls = 0;

  @override
  bool get hasKey => true;

  @override
  Future<List<FeedbackThread>> loadThreads() async => [
        FeedbackThread(
          id: 'f1',
          createdAt: DateTime.now(),
          rating: 4,
          text: 'Super App, aber bitte größere Schrift',
          messages: messages,
        ),
      ];

  @override
  Future<void> markSeen(String feedbackId) async {
    seenCalls++;
    messages = [
      for (final m in messages)
        FeedbackMessage(id: m.id, fromTeam: m.fromTeam, text: m.text, createdAt: m.createdAt),
    ];
  }

  @override
  Future<void> sendMessage(String feedbackId, String text) async {
    messages = [
      ...messages,
      FeedbackMessage(id: 'm${messages.length + 1}', fromTeam: false, text: text, createdAt: DateTime.now()),
    ];
  }
}

PollModel _poll({DateTime? expiresAt}) => PollModel(
      id: 'p1',
      question: 'Frage?',
      isActive: true,
      expiresAt: expiresAt,
      createdAt: DateTime(2026),
      options: [
        for (final (i, v) in [3, 1].indexed)
          PollOptionModel(
            id: 'o$i', pollId: 'p1', optionText: 'Option $i', votes: v, sortOrder: i, createdAt: DateTime(2026)),
      ],
    );

void main() {
  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    SharedPreferences.setMockInitialValues({'onboarding_complete': true, 'feedback_prompt_v1_shown': true});
    PackageInfo.setMockInitialValues(
        appName: 'a', packageName: 'b', version: '2.3.23', buildNumber: '87', buildSignature: '');
    await UserPreferencesService.instance.init();
    AppTranslations.setLanguage(AppLanguage.de);
  });

  test('days across the clock change', () {
    expect(BibleReadingPlanService.daysBetween(DateTime(2027, 3, 20), DateTime(2027, 3, 30)), 10);
    expect(BibleReadingPlanService.daysBetween(DateTime(2027, 10, 20), DateTime(2027, 11, 5)), 16);
    // Easter 2027 is the day of the clock change, Pentecost 16 May.
    expect(holidayKey(DateTime(2027, 3, 28)), 'holiday_easter');
    expect(holidayKey(DateTime(2027, 5, 15)), isNull);
    expect(holidayKey(DateTime(2027, 5, 16)), 'holiday_pentecost');
  });

  testWidgets('a new day is noticed at midnight and after the background', (t) async {
    var now = DateTime(2026, 12, 26, 23, 59, 50);
    final day = CurrentDayNotifier(clock: () => now);
    final seen = <DateTime>[];
    day.addListener(seen.add, fireImmediately: false);
    now = DateTime(2026, 12, 27, 0, 0, 1);
    await t.pump(const Duration(seconds: 12));
    expect(seen, [DateTime(2026, 12, 27)]);
    now = DateTime(2026, 12, 28, 8);
    day.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(seen.last, DateTime(2026, 12, 28));
    day.dispose();
  });

  test('texts in the app language, no technical errors', () {
    final now = DateTime(2026, 12, 26, 12);
    expect(LocalizedFormat.views(1200), '1.2k Aufrufe');
    expect(LocalizedFormat.relativeDay(DateTime(2026, 12, 25, 23), now: now), 'Gestern');
    expect(LocalizedFormat.relativeDay(DateTime(2026, 12, 23), now: now), 'vor 3 Tagen');
    AppTranslations.setLanguage(AppLanguage.en);
    expect(LocalizedFormat.views(5), '5 views');
    expect(LocalizedFormat.readingTime(3), '3 MIN READ');
    expect(LocalizedFormat.longDate(DateTime(2026, 12, 26)), 'December 26, 2026');
    expect(ErrorView.friendly(Exception('PostgrestException: x')), AppTranslations.t('error_loading'));
  });

  Future<void> pumpPoll(WidgetTester t, PollModel poll, {String? voted}) async {
    await t.pumpWidget(ProviderScope(
      overrides: [
        pollByIdProvider.overrideWith((ref, id) async => poll),
        userVoteProvider.overrideWith((ref, id) async => voted == null
            ? null
            : PollVoteModel.fromJson(
                {'id': 'v', 'poll_id': 'p1', 'option_id': voted, 'user_id': 'u', 'created_at': '2026-01-01T00:00:00'})),
      ],
      child: MaterialApp(home: PollDetailScreen(poll: poll)),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('poll shows results after voting without breaking', (t) async {
    await pumpPoll(t, _poll(), voted: 'o0');
    expect(t.takeException(), isNull);
    expect(find.text('75%'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('an ended poll shows results and no vote button', (t) async {
    await pumpPoll(t, _poll(expiresAt: DateTime(2026, 1, 2)));
    expect(find.text('Umfrage beendet'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);
  });

  testWidgets('an open poll can be voted on', (t) async {
    await pumpPoll(t, _poll());
    expect(find.byType(ElevatedButton), findsOneWidget);
  });

  testWidgets('feedback: list, chat with the reply of the team, writing back', (t) async {
    final repo = _FakeFeedback();
    final c = ProviderContainer(overrides: [feedbackRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: FeedbackScreen()),
    ));
    await t.pumpAndSettle();
    expect(c.read(feedbackReplyWaitingProvider), isTrue);
    expect(find.text('Neues Feedback'), findsOneWidget);
    expect(find.text('Neue Antwort'), findsOneWidget);

    await t.tap(find.text('Super App, aber bitte größere Schrift'));
    await t.pumpAndSettle();
    expect(find.text('Feedback abgegeben:'), findsOneWidget);
    expect(find.text('Danke dir! Das bauen wir ein.'), findsOneWidget);
    expect(find.text('Jugendkompass Team'), findsNWidgets(2)); // title + bubble
    expect(repo.seenCalls, 1);
    expect(c.read(feedbackReplyWaitingProvider), isFalse);

    await t.enterText(find.byType(TextField), ' Klasse ');
    await t.pump();
    await t.tap(find.byIcon(Icons.arrow_upward_rounded));
    await t.pumpAndSettle();
    expect(find.text('Klasse'), findsOneWidget);
  });

  testWidgets('dark mode: switch shows what is on screen, page stays', (t) async {
    t.view.physicalSize = const Size(430, 3000);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark; // phone is dark
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final c = ProviderContainer();
    await t.pumpWidget(UncontrolledProviderScope(container: c, child: const App()));
    c.read(bottomNavIndexProvider.notifier).setIndex(4);
    await t.pump(const Duration(milliseconds: 500));
    final tile = find.ancestor(of: find.text('Dark Mode'), matching: find.byType(Row)).first;
    Finder sw() => find.descendant(of: tile, matching: find.byType(Switch));
    expect(t.widget<Switch>(sw()).value, isTrue);

    await t.tap(sw());
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(t.widget<Switch>(sw()).value, isFalse);
    expect(c.read(bottomNavIndexProvider), 4);
    expect(Theme.of(t.element(sw())).brightness, Brightness.light);

    await t.pumpWidget(const SizedBox());
    c.dispose();
    await t.pump(const Duration(minutes: 2));
  });
}
