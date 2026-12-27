import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/models/recap_data.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';
import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'package:jugendkompass_app/domain/providers/recap_provider.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_card.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_design.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_screen.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_share_card.dart';

ReadHistoryItem _item(int i, ReadContentType type, DateTime at) =>
    ReadHistoryItem(id: '$i', type: type, readAt: at, title: 'Warum Vergebung manchmal so schwer ist $i');

/// May to December, mostly articles, late at night, best month November.
RecapData _full() {
  var n = 0;
  return RecapData.from(
    history: [
      _item(n++, ReadContentType.post, DateTime(2025, 12, 31, 12)), // other year
      for (final (month, count) in const [(5, 3), (6, 6), (8, 4), (9, 9), (10, 12), (11, 21), (12, 14)])
        for (var i = 0; i < count; i++)
          _item(n++, i % 4 == 0 ? ReadContentType.audio : i % 7 == 0 ? ReadContentType.video : ReadContentType.post,
              DateTime(2026, month, 2 + i, 23)),
      _item(n++, ReadContentType.post, DateTime(2027, 1, 1, 0, 5)), // other year
    ],
    favoriteVerses: [
      for (final (i, r) in const ['Psalm 23,1', 'Johannes 3,16', 'Römer 8,28'].indexed)
        VerseModel(
            id: '$i', verse: 'Der HERR ist mein Hirte; mir wird nichts mangeln.', reference: r, date: DateTime(2026, 6, i + 1)),
    ],
  );
}

Future<void> _pump(WidgetTester tester, RecapData data, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [recapProvider.overrideWithValue(data)],
    child: MaterialApp(
      home: Directionality(
        textDirection: AppTranslations.currentLanguage.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: const RepaintBoundary(child: RecapScreen()),
      ),
    ),
  ));
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _headline(String key) =>
    find.byWidgetPredicate((w) => w is RecapHeadline && w.text == AppTranslations.t(key));

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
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
    ]) {
      if (!File(path).existsSync()) continue;
      await (FontLoader(family)..addFont(File(path).readAsBytes().then((b) => ByteData.sublistView(b)))).load();
    }
  });
  tearDown(() => AppTranslations.setLanguage(AppLanguage.de));

  test('counts only 2026 and finds month, time, type and streak', () {
    final d = _full();
    expect(d.total, 69);
    expect(d.topMonth, 11);
    expect(d.sinceMonth, 5);
    expect(d.time, RecapTime.night);
    expect(d.type, RecapType.reader);
    expect(d.streak, 21);
    expect(d.activeDays, 69);
    expect(d.verses.length, 3);
    expect(d.first!.id, '1');
  });

  test('days in a row survive the clock change', () {
    final d = RecapData.from(history: [
      for (var i = 0; i < 5; i++) _item(i, ReadContentType.video, DateTime(2026, 10, 23 + i, 0, 30)),
    ]);
    expect(d.streak, 5);
    expect(d.type, RecapType.viewer);
  });

  test('times of day', () {
    for (final (h, t) in [
      (4, RecapTime.night), (5, RecapTime.morning), (11, RecapTime.day), (17, RecapTime.evening), (22, RecapTime.night)
    ]) {
      expect(RecapData.timeOf(DateTime(2026, 6, 1, h)), t, reason: '$h');
    }
  });

  test('few or no data: short version without statistics', () {
    expect(recapPages(RecapData.from(history: const [])), [RecapPage.intro, RecapPage.end]);
    final two = RecapData.from(history: [
      for (var i = 0; i < 2; i++) _item(i, ReadContentType.post, DateTime(2026, 12, 20, 9)),
    ]);
    expect(recapPages(two), [RecapPage.intro, RecapPage.first, RecapPage.end]);
    expect(recapPages(_full()), RecapPage.values);
  });

  testWidgets('card: until 31 January 2027, then gone; hidden without data', (tester) async {
    Future<bool> shown(DateTime day, RecapData data) async {
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          recapProvider.overrideWithValue(data),
          currentDayProvider.overrideWith((ref) {
            final n = CurrentDayNotifier(clock: () => day);
            return n;
          }),
        ],
        child: const MaterialApp(home: Scaffold(body: RecapCard())),
      ));
      final found = find.byIcon(Icons.explore_outlined).evaluate().isNotEmpty;
      await tester.pumpWidget(const SizedBox());
      return found;
    }

    expect(await shown(DateTime(2026, 12, 28), _full()), isTrue);
    expect(await shown(DateTime(2027, 1, 31, 23), _full()), isTrue);
    expect(await shown(DateTime(2027, 2, 1), _full()), isFalse);
    expect(await shown(DateTime(2026, 12, 28), RecapData.from(history: const [])), isFalse);
  });

  for (final lang in AppLanguage.values) {
    for (final size in const [Size(320, 568), Size(390, 844), Size(820, 1180)]) {
      testWidgets('all pages fit: ${lang.name} ${size.width.toInt()}', (tester) async {
        AppTranslations.setLanguage(lang);
        final data = _full();
        await _pump(tester, data, size: size);
        await _settle(tester);
        final forward = Offset(lang.isRtl ? size.width * 0.1 : size.width * 0.9, size.height - 30);
        for (final page in RecapPage.values) {
          expect(tester.takeException(), isNull, reason: '$page');
          if (size.width == 390 && Platform.environment['RECAP_PNG'] != null) {
            final box = tester.renderObject<RenderRepaintBoundary>(
                find.ancestor(of: find.byType(RecapScreen), matching: find.byType(RepaintBoundary)).first);
            await tester.runAsync(() async {
              final image = await box.toImage();
              final png = await image.toByteData(format: ui.ImageByteFormat.png);
              File('${Platform.environment['RECAP_PNG']}/${lang.name}_${page.index}.png')
                  .writeAsBytesSync(png!.buffer.asUint8List());
            });
          }
          if (page == RecapPage.type) {
            await tester.tap(find.byIcon(Icons.menu_book_rounded));
            await _settle(tester);
            expect(find.text(AppTranslations.t('recap_type_right')), findsOneWidget);
          }
          if (page != RecapPage.end) {
            await tester.tapAt(forward);
            await _settle(tester);
          }
        }
        expect(find.byType(RecapShareCard), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('moves on by itself, back on the left, verse pile turns', (tester) async {
    await _pump(tester, _full());
    await _settle(tester);
    await tester.tapAt(const Offset(350, 800));
    await _settle(tester);
    expect(_headline('recap_total_title'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await _settle(tester);
    expect(_headline('recap_first_title'), findsOneWidget);
    await tester.tapAt(const Offset(20, 800));
    await _settle(tester);
    expect(_headline('recap_total_title'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
