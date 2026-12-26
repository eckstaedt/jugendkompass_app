import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_plan_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

CustomBiblePlan _plan(List<CustomPlanPart> parts, {int? days, bool mixed = false, String name = ''}) =>
    CustomBiblePlan(id: 'custom_1', name: name, parts: parts, days: days, mixed: mixed);

List<String> _refs(BiblePlan p) =>
    [for (final d in p.days) for (final c in d.chapters) '${c.book} ${c.chapter}'];

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
  });

  test('every selection and length reads each chapter once, no empty day', () {
    final all = [for (final b in BiblePlanCatalog.books) CustomPlanPart.whole(b.name)];
    for (final parts in [
      [CustomPlanPart.whole('Obadja')],
      [CustomPlanPart.whole('Philipper')],
      [const CustomPlanPart('Psalm', 23, 23)],
      [const CustomPlanPart('Psalm', 1, 41), CustomPlanPart.whole('Römer')],
      all.sublist(0, 12),
      all,
    ]) {
      for (final mixed in [false, true]) {
        for (final days in [null, 1, 7, 30, 365, 99999]) {
          final spec = _plan(parts, days: days, mixed: mixed);
          final plan = spec.toPlan();
          final expected = {
            for (final p in parts)
              for (var c = p.from; c <= p.to; c++) '${p.book} $c',
          };
          expect(_refs(plan).length, expected.length);
          expect(_refs(plan).toSet(), expected);
          expect(plan.days.every((d) => d.chapters.isNotEmpty), isTrue);
          expect(plan.totalDays, spec.effectiveDays);
        }
      }
    }
  });

  test('standard length', () {
    expect(CustomBiblePlan.defaultDays(1), 1);
    expect(CustomBiblePlan.defaultDays(21), 21);
    expect(CustomBiblePlan.defaultDays(90), 90);
    expect(CustomBiblePlan.defaultDays(100), 90);
    expect(CustomBiblePlan.defaultDays(300), 150);
    expect(CustomBiblePlan.defaultDays(1189), 365);
  });

  test('own order is kept, mixed alternates between books', () {
    final parts = [CustomPlanPart.whole('Römer'), CustomPlanPart.whole('Rut')];
    expect(_refs(_plan(parts).toPlan()).first, 'Römer 1');
    expect(_refs(_plan(parts).toPlan()).last, 'Rut 4');
    final mixed = _refs(_plan(parts, mixed: true).toPlan());
    expect(mixed.take(8).where((r) => r.startsWith('Rut')).length, 2);
    expect(mixed.where((r) => r.startsWith('Römer')), [for (var i = 1; i <= 16; i++) 'Römer $i']);
  });

  test('saved, reloaded and found by id; broken data is ignored', () async {
    final s = BibleReadingPlanService.instance;
    await s.saveCustom(_plan([const CustomPlanPart('Römer', 1, 8)], days: 4, name: 'Mit {n} Freunden'));
    await s.activate('custom_1');
    expect(s.activePlanId(), 'custom_1');
    final plan = BiblePlanCatalog.byId('custom_1')!;
    expect(plan.title, 'Mit {n} Freunden');
    expect(plan.description, 'Römer 1–8');
    expect(plan.totalDays, 4);

    SharedPreferences.setMockInitialValues({
      'bible_plan_custom_plans':
          '[{"id":"custom_9","parts":[["Unbekannt",1,2]]},5,{"id":"custom_8","parts":[["Rut",1,4],["Rut",0,99]]}]',
      'bible_plan_active_id': 'custom_9',
    });
    await UserPreferencesService.instance.init();
    expect(CustomBiblePlanService.instance.plans.map((p) => p.id), ['custom_8']);
    expect(s.activePlanId(), isNull);
  });

  test('editing keeps what was read, deleting removes everything', () async {
    final s = BibleReadingPlanService.instance;
    final parts = [const CustomPlanPart('Römer', 1, 8)];
    await s.saveCustom(_plan(parts, days: 8));
    await s.activate('custom_1');
    await s.toggle('custom_1', 1, 0);
    await s.toggle('custom_1', 2, 0);
    await s.saveCustom(_plan([CustomPlanPart.whole('Rut'), ...parts], days: 6));
    final plan = BiblePlanCatalog.byId('custom_1')!;
    final ticks = s.checked('custom_1');
    expect({
      for (final d in plan.days)
        for (final i in ticks[d.dayNumber]!) '${d.chapters[i].book} ${d.chapters[i].chapter}',
    }, {'Römer 1', 'Römer 2'});
    await s.deleteCustom('custom_1');
    expect(s.activePlanId(), isNull);
    expect(s.startDate('custom_1'), isNull);
    expect(BiblePlanCatalog.byId('custom_1'), isNull);
  });

  testWidgets('create a plan with two books in the app', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // No notification plugin in tests
    await UserPreferencesService.instance.setBool('bible_plan_notifications_enabled', false);
    var picked = 0;
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(builder: (_, r, _) {
            ref = r;
            return BiblePlanPicker(onPicked: () => picked++);
          }),
        ),
      ),
    ));
    await tester.tap(find.text(bpText('bp_custom_create')));
    await tester.pumpAndSettle();
    // Without a book there is no way on
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    Finder chip(String book) => find.textContaining(RegExp('^$book  '), findRichText: true);
    for (final book in ['Rut', 'Römer']) {
      await tester.scrollUntilVisible(chip(book), 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(chip(book));
      await tester.pumpAndSettle();
      await tester.tap(chip(book));
      await tester.pumpAndSettle();
    }
    expect(find.text(bpText('bp_custom_counts', {'b': 2, 'c': 20})), findsOneWidget);
    await tester.tap(find.text(bpText('bp_custom_next')));
    await tester.pumpAndSettle();
    expect(find.text(bpDays(20)), findsOneWidget);
    await tester.tap(find.text(bpText('bp_duration_7')));
    await tester.pumpAndSettle();
    expect(find.text(bpDays(7)), findsOneWidget);
    await tester.tap(find.text(bpText('bp_start')));
    await tester.pumpAndSettle();

    expect(picked, 1);
    final active = ref.read(biblePlanProvider).plan!;
    expect(active.title, 'Rut, Römer');
    expect(active.totalDays, 7);
    expect(active.totalChapters, 20);
    expect(tester.takeException(), isNull);
  });
}
