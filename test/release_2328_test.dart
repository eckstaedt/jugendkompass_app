import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';
import 'package:jugendkompass_app/data/services/bible_text_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/data/services/year_stats_service.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/presentation/screens/home/widgets/verse_card.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_chapter_reader.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    dotenv.testLoad(fileInput: 'SUPABASE_URL=https://api.jugendkompass.com\nSUPABASE_ANON_KEY=x');
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
    AppTranslations.setLanguage(AppLanguage.de);
  });

  group('year stats', () {
    test('counts per day, survives a restart, new year starts empty', () async {
      var now = DateTime(2027, 1, 31, 23, 59);
      final s = YearStatsService(clock: () => now)
        ..add(YearStat.opens)
        ..add(YearStat.audioSeconds, 90)
        ..topics(['Glaube', ' ', 'Glaube', 'Leben']);
      now = DateTime(2027, 2, 1);
      s.add(YearStat.audioSeconds, 30);
      final again = YearStatsService(clock: () => now);
      expect(again.total(YearStat.audioSeconds, 2027), 120);
      expect(again.total(YearStat.opens, 2027), 1);
      expect(again.dataOf(2027)['days'].keys, ['0131', '0201']);
      expect(again.dataOf(2027)['topics'], {'Glaube': 2, 'Leben': 1});
      now = DateTime(2028, 1, 1);
      again.add(YearStat.opens);
      expect(again.total(YearStat.opens, 2028), 1);
      expect(again.total(YearStat.opens, 2027), 1, reason: 'the old year stays');
    });

    test('"Daten löschen" leaves nothing behind', () async {
      final s = YearStatsService(clock: () => DateTime(2027, 3, 1))..add(YearStat.shares);
      await UserPreferencesService.instance.clearAll();
      s.forget();
      expect(s.total(YearStat.shares, 2027), 0);
      s.add(YearStat.shares);
      expect(s.total(YearStat.shares, 2027), 1);
    });

    test('broken data does not disturb the app', () async {
      await UserPreferencesService.instance.setString(YearStatsService.storageKey(2027), '{kaputt');
      final s = YearStatsService(clock: () => DateTime(2027, 3, 1))..add(YearStat.opens);
      expect(s.total(YearStat.opens, 2027), 1);
      expect(jsonDecode(UserPreferencesService.instance.getString('year_stats_2027')!), isA<Map>());
    });
  });

  testWidgets('a verse can be tapped on the number and between the lines', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await UserPreferencesService.instance.setBool('bible_plan_show_favorites', true);
    BibleTextService.instance.debugPut('Psalm', 23, [
      for (var i = 1; i <= 4; i++)
        BibleVerse(i, 'Vers $i mit genug Text, damit er über mehr als eine Zeile läuft und Platz hat.'),
    ]);
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(home: Scaffold(body: Consumer(builder: (c, r, _) {
        ref = r;
        return TextButton(
            onPressed: () => showBibleChapterReader(c, book: 'Psalm', chapter: 23), child: const Text('auf'));
      }))),
    ));
    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();
    List<String> saved() => [
          for (final i in ref.read(collectionProvider))
            if (i.type == CollectionItemType.verse) i.id
        ];
    // The number of verse 3.
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    expect(saved().single, contains('3'));

    // Between the first two lines of verse 1, and right of the last line.
    final text = tester.renderObject<RenderParagraph>(find
        .byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('Vers 4 mit genug'))
        .first);
    final line = text.getFullHeightForCaret(const TextPosition(offset: 5));
    await tester.tapAt(text.localToGlobal(Offset(text.size.width / 2, line)));
    await tester.pumpAndSettle();
    expect(saved().length, 2);
    await tester.tapAt(text.localToGlobal(Offset(text.size.width - 2, text.size.height - 3)));
    await tester.pumpAndSettle();
    expect(saved().length, 3);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('verse card: photo behind the text, without photo as before', (tester) async {
    VerseModel verse(String? photo) => VerseModel(
        id: '1', verse: 'Der HERR ist mein Hirte.', reference: 'Psalm 23,1', date: DateTime(2027, 1, 5), backgroundImageUrl: photo);
    Future<void> show(String? photo) => tester.pumpWidget(MaterialApp(
        theme: ThemeData.light(), home: Scaffold(body: SingleChildScrollView(child: VerseCard(verse: verse(photo))))));
    await show('https://api.jugendkompass.com/storage/v1/object/public/verses/a.jpg');
    expect(find.byType(CorsNetworkImage), findsOneWidget);
    expect(tester.widget<Text>(find.text('Der HERR ist mein Hirte.')).style!.color, Colors.white);
    await show(null);
    expect(find.byType(CorsNetworkImage), findsNothing);
    expect(tester.widget<Text>(find.text('Der HERR ist mein Hirte.')).style!.color, isNot(Colors.white));
    await tester.pumpWidget(const SizedBox());
  });
}
