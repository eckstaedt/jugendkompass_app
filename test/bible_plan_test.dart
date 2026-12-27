import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/data/services/bible_key_verses.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/bible_text_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<String> _refs(BiblePlan p) =>
    [for (final d in p.days) for (final c in d.chapters) '${c.book} ${c.chapter}'];

Set<String> _allChapters() => {
      for (final b in BiblePlanCatalog.books)
        for (var c = 1; c <= b.chapters; c++) '${b.name} $c',
    };

void main() {
  test('20 plans with unique ids, every day has reading', () {
    final plans = BiblePlanCatalog.plans;
    expect(plans.length, 20);
    expect(plans.map((p) => p.id).toSet().length, 20);
    for (final p in plans) {
      expect(p.days.every((d) => d.chapters.isNotEmpty), isTrue, reason: p.id);
      expect([for (final d in p.days) d.dayNumber], List.generate(p.totalDays, (i) => i + 1));
    }
  });

  test('Bible has 1189 chapters', () {
    expect(_allChapters().length, 1189);
  });

  test('whole-Bible plans read every chapter exactly once', () {
    for (final id in ['bible_year', 'bible_chrono', 'bible_mixed', 'bible_2years']) {
      final refs = _refs(BiblePlanCatalog.byId(id)!);
      expect(refs.length, 1189, reason: id);
      expect(refs.toSet(), _allChapters(), reason: id);
    }
  });

  test('plan sizes', () {
    int days(String id) => BiblePlanCatalog.byId(id)!.totalDays;
    int chapters(String id) => BiblePlanCatalog.byId(id)!.totalChapters;
    expect(days('bible_year'), 365);
    expect(days('advent'), 24);
    expect(_refs(BiblePlanCatalog.byId('advent')!), [for (var i = 1; i <= 24; i++) 'Lukas $i']);
    expect(chapters('nt_260'), 260);
    expect(chapters('gospels'), 89);
    expect(chapters('paul'), 87);
    expect(chapters('ot_year'), 929);
    expect(chapters('prophets'), 250);
    expect(chapters('wisdom'), 243);
    expect(chapters('easter'), 18);
  });

  test('every plan has title and description in all languages', () {
    for (final p in BiblePlanCatalog.plans) {
      expect(bpText(p.titleKey), isNot(p.titleKey));
      expect(bpText(p.descriptionKey), isNot(p.descriptionKey));
    }
  });

  test('key verse: curated first, else verse 1', () {
    final john3 = BiblePlanCatalog.byId('john')!.days[2].chapters;
    final k = BibleKeyVerses.forReading(john3)!;
    expect((k.book, k.chapter, k.verse, k.curated), ('Johannes', 3, 16, true));
    final ps = BiblePlanCatalog.byId('psalms')!.days[1].chapters; // Psalm 2
    expect(BibleKeyVerses.forReading(ps)!.curated, isFalse);
  });

  test('Advent starts on 1 December inside the season, else today', () {
    final advent = BiblePlanCatalog.byId('advent')!;
    expect(BibleReadingPlanService.startForTest(advent, DateTime(2026, 12, 18)), DateTime(2026, 12, 1));
    expect(BibleReadingPlanService.startForTest(advent, DateTime(2026, 12, 26)), DateTime(2026, 12, 26));
    final john = BiblePlanCatalog.byId('john')!;
    expect(BibleReadingPlanService.startForTest(john, DateTime(2026, 12, 18)), DateTime(2026, 12, 18));
  });

  group('progress', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await UserPreferencesService.instance.init();
    });

    test('old "Bibel in 365 Tagen" progress carries over', () async {
      SharedPreferences.setMockInitialValues({
        'bible_plan_has_started': true,
        'bible_plan_start_date': DateTime(2026, 1, 1).toIso8601String(),
        'bible_plan_checked_readings': '{"1":[0,1,2,3]}',
      });
      await UserPreferencesService.instance.init();
      final s = BibleReadingPlanService.instance;
      expect(s.activePlanId(), 'bible_year');
      final plan = BiblePlanCatalog.byId('bible_year')!;
      expect(BibleReadingPlanService.isDayDone(plan, s.checked('bible_year'), 1), isTrue);
    });

    test('progress is kept per plan when switching', () async {
      final s = BibleReadingPlanService.instance;
      expect(s.activePlanId(), isNull);
      await s.activate('john');
      await s.toggle('john', 1, 0);
      await s.activate('mark');
      expect(s.activePlanId(), 'mark');
      expect(s.checked('mark'), isEmpty);
      await s.activate('john');
      expect(s.checked('john')[1], {0});
      await s.activate('john', restart: true);
      expect(s.checked('john'), isEmpty);
    });
  });

  test('reminders: skip done today, stop at plan end, show reading', () {
    final plan = BiblePlanCatalog.byId('advent')!;
    final now = DateTime(2026, 12, 18, 6);
    final r = BiblePlanReminderService.plan(
      plan: plan, todayDay: 18, todayDone: false, hour: 7, minute: 30, now: now,
    );
    expect(r.length, 7); // days 18…24
    expect(r.first.at, DateTime(2026, 12, 18, 7, 30));
    expect(r.first.body, contains('Lukas 18'));
    expect(r.first.body, contains('18'));
    final done = BiblePlanReminderService.plan(
      plan: plan, todayDay: 18, todayDone: true, hour: 7, minute: 30, now: now,
    );
    expect(done.first.at, DateTime(2026, 12, 19, 7, 30));
    final late = BiblePlanReminderService.plan(
      plan: plan, todayDay: 18, todayDone: false, hour: 5, minute: 0, now: now,
    );
    expect(late.first.at.day, 19); // 05:00 today already passed
    expect(r.every((x) => BiblePlanReminderService.isPlanId(x.id)), isTrue);
  });

  test('verse text: footnotes, Strong numbers and markup removed', () {
    expect(
      BibleTextService.cleanText('Denn so [sehr]<f>\u2009[27]</f> hat Gott die Welt geliebt , dass'),
      'Denn so sehr hat Gott die Welt geliebt, dass',
    );
    expect(BibleTextService.cleanText('For<S>1063</S> God<S>2316</S> so'), 'For God so');
    expect(BibleTextService.cleanText('<i>Ein Psalm Davids.</i> Der Herr'), 'Ein Psalm Davids. Der Herr');
  });

  test('only public-domain translations, German default Luther 1912', () {
    expect(BibleTextService.options['de']!.first.id, 'LUT');
    const copyrighted = {'S00', 'SCH', 'HFA', 'NeU', 'MB', 'ESV', 'NLT', 'NKJV', 'NIV', 'NIV2011',
      'NRT', 'RV1960', 'NTV', 'LBLA', 'BW', 'UBG18', 'turkish', 'modernhebrew', 'schlachter'};
    for (final list in BibleTextService.options.values) {
      for (final t in list) {
        expect(copyrighted.contains(t.id), isFalse, reason: t.id);
      }
    }
    for (final list in BibleTextService.options.values) {
      expect(list.map((t) => t.id).toSet().length, list.length);
    }
  });

  test('chapter loading always finishes (never waits for itself)', () async {
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
    // With or without network: the load has to finish (text or error),
    // never hang.
    Object? outcome;
    try {
      outcome = await BibleTextService.instance.chapter('Lukas', 1).timeout(const Duration(seconds: 25));
    } catch (e) {
      outcome = e;
    }
    expect(outcome, isNot(isA<TimeoutException>()));
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('a finished plan is over: no more reminders or "read today"', () async {
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
    final service = BibleReadingPlanService.instance;
    final BiblePlan plan = BiblePlanCatalog.plans.firstWhere((p) => p.fixedStart == null && p.totalDays < 60);
    await service.activate(plan.id);
    expect(service.isOver(plan), isFalse);
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getKeys().firstWhere((k) => DateTime.tryParse('${prefs.get(k)}') != null);
    final now = DateTime.now();
    await prefs.setString(key, DateTime(now.year, now.month, now.day - plan.totalDays + 1).toIso8601String());
    expect(service.isOver(plan), isFalse, reason: 'last day');
    await prefs.setString(key, DateTime(now.year, now.month, now.day - plan.totalDays).toIso8601String());
    expect(service.isOver(plan), isTrue);
  });
}
