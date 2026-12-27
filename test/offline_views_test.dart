import 'package:intl/date_symbol_data_local.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/presentation/widgets/common/offline_home_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [360.0, 393.0]) {
    testWidgets('Offline-Karte der Startseite: Vers, Erneut versuchen, kein Überlauf ($w px)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(w * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var retried = 0;
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(home: Scaffold(body: ListView(children: [OfflineHomeCard(onRetry: () => retried++)]))),
      ));
      expect(find.text('Du bist offline'), findsOneWidget);
      expect(find.textContaining('Rufe mich an in der Not'), findsOneWidget);
      expect(find.text('Offline-Audios anhören'), findsNothing); // nichts gespeichert
      await tester.tap(find.text('Erneut versuchen'));
      expect(retried, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Fehlerseite offline: kein Fehlertext, Knopf nur mit gespeicherten Audios, führt zum Podcast-Tab', (t) async {
    SharedPreferences.setMockInitialValues({});
    final saved = OfflineAudioService.instance.saved;
    addTearDown(() => saved.value = const {});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(navigatorKey: nav, home: const Text('Tabs')),
    ));
    for (final error in [
      "Exception: Fehler beim Laden der Posts: ClientException with SocketException: Failed host lookup: 'api.example.com' (OS Error: nodename nor servname provided, errno = 8)",
      'TimeoutException after 0:00:10.000000: Future not completed',
    ]) {
      saved.value = const {};
      nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: ErrorView(message: error, onRetry: () {})),
      ));
      await t.pumpAndSettle();
      expect(find.text('Du bist offline'), findsOneWidget);
      expect(find.textContaining('xception'), findsNothing);
      expect(find.text('Offline-Audios anhören'), findsNothing);

      saved.value = const {'https://x/a.mp3': '/a.mp3'};
      await t.pump();
      await t.tap(find.text('Offline-Audios anhören'));
      await t.pumpAndSettle();
      expect(find.text('Tabs'), findsOneWidget);
      expect(find.byType(ErrorView), findsNothing);
      expect(c.read(bottomNavIndexProvider), 2);
      c.read(bottomNavIndexProvider.notifier).setIndex(0);
    }
  });

  testWidgets('Offline-Artikel: Knopf erscheint und öffnet die Liste', (t) async {
    await initializeDateFormatting();
    final articles = OfflineArticleService.instance.articles;
    addTearDown(() => articles.value = const []);
    articles.value = [PostModel(id: '1', title: 'Mut haben', body: 'x', createdAt: DateTime(2026))];
    await t.pumpWidget(const ProviderScope(
      child: MaterialApp(home: Scaffold(body: ErrorView(message: 'SocketException'))),
    ));
    expect(find.text('Offline-Audios anhören'), findsNothing);
    await t.tap(find.text('Offline-Artikel lesen'));
    await t.pumpAndSettle();
    expect(find.text('Mut haben'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
