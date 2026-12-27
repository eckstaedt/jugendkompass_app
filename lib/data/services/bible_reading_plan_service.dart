import 'dart:convert';

import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';

/// Local progress of the Bible reading plans (SharedPreferences, no account).
///
/// One plan is active at a time; start date and checked chapters are kept per
/// plan, so switching back continues where you left off. The former single
/// "Bibel in 365 Tagen" plan is the plan `bible_year` and keeps its old keys,
/// so existing progress carries over.
class BibleReadingPlanService {
  static final BibleReadingPlanService instance = BibleReadingPlanService._internal();
  BibleReadingPlanService._internal();

  UserPreferencesService get _prefs => UserPreferencesService.instance;

  static const _keyActive = 'bible_plan_active_id';
  // Keys of the former single plan (= bible_year)
  static const _legacyStart = 'bible_plan_start_date';
  static const _legacyChecked = 'bible_plan_checked_readings';
  static const _legacyStarted = 'bible_plan_has_started';

  String _startKey(String planId) =>
      planId == 'bible_year' ? _legacyStart : 'bible_plan_${planId}_start';
  String _checkedKey(String planId) =>
      planId == 'bible_year' ? _legacyChecked : 'bible_plan_${planId}_checked';

  /// Id of the active plan, or null (then the plan picker is shown).
  String? activePlanId() {
    final id = _prefs.getString(_keyActive);
    if (id != null && id.isNotEmpty) return BiblePlanCatalog.byId(id)?.id;
    if (id == null && (_prefs.getBool(_legacyStarted) ?? false)) return 'bible_year';
    return null;
  }

  /// Makes [planId] the active plan. Starts it today if it never ran
  /// (or [restart]); otherwise it continues with its saved progress.
  Future<void> activate(String planId, {bool restart = false}) async {
    final plan = BiblePlanCatalog.byId(planId);
    if (plan == null) return;
    if (restart || startDate(planId) == null) {
      await _prefs.setString(_startKey(planId), _startFor(plan).toIso8601String());
      await _prefs.setString(_checkedKey(planId), '{}');
    }
    await _prefs.setString(_keyActive, planId);
    if (planId == 'bible_year') await _prefs.setBool(_legacyStarted, true);
  }

  /// Leaves the active plan (progress stays saved).
  Future<void> deactivate() async {
    await _prefs.setString(_keyActive, '');
    await _prefs.setBool(_legacyStarted, false);
  }

  /// Saves an own plan. When an existing one changes, chapters already read
  /// stay ticked on their new days.
  Future<void> saveCustom(CustomBiblePlan spec) async {
    final old = CustomBiblePlanService.instance.byId(spec.id);
    final read = <(String, int)>{};
    if (old != null) {
      final ticks = checked(spec.id);
      for (final d in old.days) {
        for (final i in ticks[d.dayNumber] ?? const <int>{}) {
          if (i < d.chapters.length) read.add((d.chapters[i].book, d.chapters[i].chapter));
        }
      }
    }
    await CustomBiblePlanService.instance.save(spec);
    if (old == null) return;
    await _save(spec.id, {
      for (final d in CustomBiblePlanService.instance.byId(spec.id)!.days)
        d.dayNumber: {
          for (var i = 0; i < d.chapters.length; i++)
            if (read.contains((d.chapters[i].book, d.chapters[i].chapter))) i,
        },
    });
  }

  /// Deletes an own plan with its progress.
  Future<void> deleteCustom(String planId) async {
    if (activePlanId() == planId) await deactivate();
    await CustomBiblePlanService.instance.delete(planId);
    await _prefs.remove(_startKey(planId));
    await _prefs.remove(_checkedKey(planId));
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// Today, or the plan's calendar start (Advent: Dec 1) when today lies
  /// inside its span, so that day number = date.
  static DateTime _startFor(BiblePlan plan, {DateTime? today}) {
    final t = today ?? _today();
    final fixed = plan.fixedStart;
    if (fixed == null) return t;
    final start = DateTime(t.year, fixed.month, fixed.day);
    final end = start.add(Duration(days: plan.totalDays - 1));
    return !t.isBefore(start) && !t.isAfter(end) ? start : t;
  }

  /// Exposed for tests.
  static DateTime startForTest(BiblePlan plan, DateTime today) => _startFor(plan, today: today);

  DateTime? startDate(String planId) {
    final raw = _prefs.getString(_startKey(planId));
    return raw == null ? null : DateTime.tryParse(raw);
  }

  /// Whole calendar days. In UTC: with local times the day of the clock change
  /// has only 23 hours and everything after it would be one day behind.
  static int daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
      .difference(DateTime.utc(from.year, from.month, from.day))
      .inDays;

  /// Day number of today in [plan] (1…totalDays, clamped).
  int todayDay(BiblePlan plan) {
    final start = startDate(plan.id) ?? _today();
    final n = daysBetween(start, _today()) + 1;
    return n.clamp(1, plan.totalDays);
  }

  /// The last day of [plan] has passed ([todayDay] then stays on that day).
  bool isOver(BiblePlan plan) {
    final start = startDate(plan.id);
    return start != null && daysBetween(start, _today()) >= plan.totalDays;
  }

  /// Calendar date of [day] in [plan].
  DateTime dateOf(BiblePlan plan, int day) {
    final start = startDate(plan.id) ?? _today();
    return DateTime(start.year, start.month, start.day + day - 1);
  }

  /// Checked chapter indices per day.
  Map<int, Set<int>> checked(String planId) {
    final raw = _prefs.getString(_checkedKey(planId));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(int.parse(k), (v as List).map((e) => e as int).toSet()),
      );
    } catch (_) {
      return {};
    }
  }

  Future<Map<int, Set<int>>> toggle(String planId, int day, int index) async {
    final data = checked(planId);
    final set = {...?data[day]};
    if (!set.remove(index)) set.add(index);
    data[day] = set;
    await _save(planId, data);
    return data;
  }

  /// Checks (or unchecks) all chapters of [day].
  Future<Map<int, Set<int>>> setDay(String planId, int day, int count, bool done) async {
    final data = checked(planId);
    data[day] = done ? {for (var i = 0; i < count; i++) i} : <int>{};
    await _save(planId, data);
    return data;
  }

  Future<void> _save(String planId, Map<int, Set<int>> data) => _prefs.setString(
        _checkedKey(planId),
        jsonEncode(data.map((k, v) => MapEntry('$k', v.toList()..sort()))),
      );

  /// Number of fully read days.
  static int completedDays(BiblePlan plan, Map<int, Set<int>> checked) => plan.days
      .where((d) => (checked[d.dayNumber]?.length ?? 0) >= d.chapters.length)
      .length;

  static bool isDayDone(BiblePlan plan, Map<int, Set<int>> checked, int day) =>
      (checked[day]?.length ?? 0) >= plan.days[day - 1].chapters.length;
}
