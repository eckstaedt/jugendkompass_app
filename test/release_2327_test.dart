import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/car_library.dart';
import 'package:jugendkompass_app/core/services/deep_link_service.dart';
import 'package:jugendkompass_app/data/models/app_announcement_model.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/category_model.dart';
import 'package:jugendkompass_app/data/models/feedback_thread.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/models/video_model.dart';
import 'package:jugendkompass_app/data/repositories/announcement_repository.dart';
import 'package:jugendkompass_app/data/repositories/audio_repository.dart';
import 'package:jugendkompass_app/data/repositories/video_repository.dart';
import 'package:jugendkompass_app/data/repositories/feedback_repository.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/category_provider.dart';
import 'package:jugendkompass_app/domain/providers/edition_provider.dart';
import 'package:jugendkompass_app/domain/providers/post_view_count_provider.dart';
import 'package:jugendkompass_app/presentation/screens/podcast/podcast_screen.dart';
import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'package:jugendkompass_app/domain/providers/video_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart';
import 'package:jugendkompass_app/presentation/screens/profile/feedback_screen.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_texts.dart';
import 'package:jugendkompass_app/presentation/widgets/announcement/announcement_overlay.dart';
import 'package:jugendkompass_app/presentation/widgets/common/html_inline_image.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Announcements implements AnnouncementRepository {
  _Announcements(this.item);
  final AppAnnouncement item;
  int dismissed = 0;

  @override
  Future<AppAnnouncement?> fetchAnnouncementToShow(String language) async => item;
  @override
  Future<void> markDismissed(String id) async => dismissed++;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Audios implements AudioRepository {
  List<AudioModel> list = [];
  bool offline = false;
  int calls = 0;

  @override
  Future<List<AudioModel>> getAudioListLocalized(String language,
      {String? categoryId, int limit = 1000, int offset = 0}) async {
    calls++;
    if (offline) throw Exception('offline');
    return list;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Videos implements VideoRepository {
  List<VideoModel> list = [];

  @override
  Future<List<VideoModel>> getVideoListLocalized(String language, {int limit = 20, int offset = 0}) async => list;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Feedback extends FeedbackRepository {
  @override
  bool get hasKey => true;
  @override
  Future<List<FeedbackThread>> loadThreads() async => [
        FeedbackThread(id: 'f1', createdAt: DateTime(2026, 12, 1), rating: 5, text: 'Frage', messages: [
          FeedbackMessage(id: 'm', fromTeam: true, text: 'Unsere Antwort', createdAt: DateTime(2026, 12, 2)),
        ]),
      ];
  @override
  Future<void> markSeen(String feedbackId) async {}
}

AudioModel _audio(String id) => AudioModel(id: id, url: 'https://x/$id.mp3', title: 'Titel $id');

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'J', packageName: 'p', version: '2.3.27', buildNumber: '1', buildSignature: '');
  });
  setUp(() async {
    dotenv.testLoad(fileInput: 'SUPABASE_URL=https://api.jugendkompass.com\nSUPABASE_ANON_KEY=x');
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
  });

  test('month after "since" in Russian and Polish', () {
    AppTranslations.setLanguage(AppLanguage.ru);
    expect(recapMonth(5, inSentence: true), 'мая');
    expect(recapMonth(5), 'Май');
    AppTranslations.setLanguage(AppLanguage.pl);
    expect(recapMonth(5, inSentence: true), 'maja');
    AppTranslations.setLanguage(AppLanguage.de);
    expect(recapMonth(5, inSentence: true), 'Mai');
  });

  testWidgets('back button closes the popup, not the page behind it', (tester) async {
    final repo = _Announcements(AppAnnouncement.fromJson({
      'id': 'a1', 'title': 'Neu', 'message': 'Text', 'dismissible': true, 'show_once': true,
      'starts_at': '2026-01-01', 'ends_at': '2030-01-01',
    }));
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        navigatorKey: nav,
        builder: (_, child) => AnnouncementOverlay(repository: repo, navigatorKey: nav, child: child!),
        home: const Text('Seite'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Neu'), findsOneWidget);
    expect(AnnouncementOverlay.handleBack(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Neu'), findsNothing);
    expect(repo.dismissed, 1);
    expect(AnnouncementOverlay.handleBack(), isFalse);
  });

  testWidgets('images in articles: cover not repeated, broken ones leave no gap', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Html(
        data: '<p>A</p><img src="https://a.de/bild-1024x683.jpg"><img src="https://b.de/anders.png"><p>B</p>',
        extensions: [htmlInlineImageExtension(coverUrl: 'https://c.de/x/Bild.jpg?v=1', hideBroken: true)],
      ),
    ));
    final images = tester.widgetList<HtmlInlineImage>(find.byType(HtmlInlineImage)).toList();
    expect(images.map((i) => i.src), ['https://b.de/anders.png']);
    expect(images.single.hideBroken, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a page on top is reported to the video, sheets are not', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: nav, navigatorObservers: [FullPlayerRouteObserver()], home: const Scaffold()));
    final before = FullPlayerRouteObserver.pagesOpened.value;
    showModalBottomSheet<void>(context: nav.currentContext!, builder: (_) => const Text('Blatt'));
    await tester.pumpAndSettle();
    expect(FullPlayerRouteObserver.pagesOpened.value, before);
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('Neu')));
    await tester.pumpAndSettle();
    expect(FullPlayerRouteObserver.pagesOpened.value, before + 1);
  });

  testWidgets('push about a feedback reply opens its chat', (tester) async {
    AppTranslations.setLanguage(AppLanguage.de);
    late WidgetRef ref;
    late BuildContext context;
    await tester.pumpWidget(ProviderScope(
      overrides: [feedbackRepositoryProvider.overrideWithValue(_Feedback())],
      child: MaterialApp(home: Consumer(builder: (c, r, _) {
        ref = r;
        context = c;
        return const Text('Start');
      })),
    ));
    await DeepLinkService.instance.handleNotificationTap(
        context: context, ref: ref, data: {'contentType': 'feedback', 'feedbackId': 'f1'});
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackChatScreen), findsOneWidget);
    expect(find.text('Unsere Antwort'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackScreen), findsOneWidget);
  });

  test('car: no YouTube, refreshes after a while, keeps the list offline', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final audios = _Audios()..list = [_audio('1')];
    final videos = _Videos()
      ..list = [
        VideoModel(id: 'v1', title: 'Datei', url: 'https://x/v.mp4', contentId: 'c', createdAt: DateTime(2026)),
        VideoModel(id: 'v2', title: 'YT', url: 'https://youtu.be/abcdefghijk', contentId: 'c', createdAt: DateTime(2026)),
      ];
    final c = ProviderContainer(overrides: [
      audioRepositoryProvider.overrideWithValue(audios),
      videoRepositoryProvider.overrideWithValue(videos),
    ]);
    addTearDown(c.dispose);
    CarLibrary.init(c);
    expect(CarLibrary.stale, isTrue);
    expect(await CarLibrary.load(), isTrue);
    expect(CarLibrary.videos.map((v) => v.id), ['v1']);
    expect(CarLibrary.stale, isFalse);

    CarLibrary.loadedAt = DateTime.now().subtract(const Duration(minutes: 11));
    CarLibrary.triedAt = CarLibrary.loadedAt;
    expect(CarLibrary.stale, isTrue);
    audios.offline = true;
    expect(await CarLibrary.load(), isTrue, reason: 'old list stays');
    expect(CarLibrary.audios.single.id, '1');
    expect(CarLibrary.stale, isFalse, reason: 'just tried');
  });

  testWidgets('podcast search text and category survive a tab and a language change', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppTranslations.setLanguage(AppLanguage.de);
    var glaube = 'Glaube';
    AudioModel a(String id, String title, String category) => AudioModel(
        id: id,
        url: 'https://x/$id.mp3',
        title: title,
        post: PostModel(id: 'p$id', title: title, body: '', categoryName: category, createdAt: DateTime(2026)));
    final c = ProviderContainer(overrides: [
      audioListProvider.overrideWith((ref) async => [a('1', 'Mut', glaube), a('2', 'Musik', 'Leben')]),
      audioBodiesProvider.overrideWith((ref) async => {}),
      editionsListProvider.overrideWith((ref) async => []),
      categoriesProvider.overrideWith((ref) async => [CategoryModel(id: 'g', name: glaube)]),
      postViewCountProvider.overrideWith((ref, id) => Stream.value(0)),
    ]);
    addTearDown(c.dispose);
    Widget app(Widget home) => UncontrolledProviderScope(container: c, child: MaterialApp(home: home));

    await tester.pumpWidget(app(const PodcastScreen()));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'Musik');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Mut'), findsNothing);
    await tester.pumpWidget(app(const SizedBox())); // other tab
    await tester.pumpWidget(app(const PodcastScreen()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Musik');
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(find.text('Mut'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilterChip, 'Glaube'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Musik'), findsNothing);
    glaube = 'Faith'; // names of the new language
    c.invalidate(categoriesProvider);
    c.invalidate(audioListProvider);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Faith')).selected, isTrue);
    expect(find.text('Mut'), findsOneWidget);
    expect(find.text('Musik'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
