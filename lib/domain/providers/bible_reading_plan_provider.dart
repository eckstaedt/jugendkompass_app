import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';

/// Active plan and its checked chapters.
class BiblePlanState {
  final BiblePlan? plan;
  final Map<int, Set<int>> checked;
  const BiblePlanState(this.plan, this.checked);

  bool get isOver => plan != null && BibleReadingPlanService.instance.isOver(plan!);
  int get todayDay => plan == null ? 1 : BibleReadingPlanService.instance.todayDay(plan!);

  bool isChecked(int day, int index) => checked[day]?.contains(index) ?? false;

  bool isDayDone(int day) =>
      plan != null && BibleReadingPlanService.isDayDone(plan!, checked, day);

  int get completedDays =>
      plan == null ? 0 : BibleReadingPlanService.completedDays(plan!, checked);

  bool get isPlanDone => plan != null && completedDays >= plan!.totalDays;
}

/// What a tick changed (for the celebration).
enum BiblePlanTick { none, dayDone, planDone }

class BiblePlanController extends StateNotifier<BiblePlanState> {
  BiblePlanController() : super(_load());

  static final _service = BibleReadingPlanService.instance;

  static BiblePlanState _load() {
    final plan = BiblePlanCatalog.byId(_service.activePlanId());
    return BiblePlanState(plan, plan == null ? const {} : _service.checked(plan.id));
  }

  void _reload() {
    state = _load();
    unawaited(BiblePlanReminderService.instance.reschedule());
  }

  /// A new day began: "today" moves on.
  void refreshDay() => _reload();

  Future<void> activate(String planId, {bool restart = false}) async {
    await _service.activate(planId, restart: restart);
    _reload();
  }

  Future<void> deactivate() async {
    await _service.deactivate();
    _reload();
  }

  /// Saves an own plan (new or changed) without starting it.
  Future<void> saveCustom(CustomBiblePlan spec) async {
    await _service.saveCustom(spec);
    _reload();
  }

  Future<void> deleteCustom(String planId) async {
    await _service.deleteCustom(planId);
    _reload();
  }

  /// Ticks a chapter on/off.
  Future<BiblePlanTick> toggle(int day, int index) async {
    final plan = state.plan;
    if (plan == null) return BiblePlanTick.none;
    final wasDone = state.isDayDone(day);
    await _service.toggle(plan.id, day, index);
    return _afterChange(wasDone, day);
  }

  /// Ticks all chapters of [day] on (or off).
  Future<BiblePlanTick> setDay(int day, bool done) async {
    final plan = state.plan;
    if (plan == null) return BiblePlanTick.none;
    final wasDone = state.isDayDone(day);
    await _service.setDay(plan.id, day, plan.days[day - 1].chapters.length, done);
    return _afterChange(wasDone, day);
  }

  BiblePlanTick _afterChange(bool wasDone, int day) {
    _reload();
    if (wasDone || !state.isDayDone(day)) return BiblePlanTick.none;
    return state.isPlanDone ? BiblePlanTick.planDone : BiblePlanTick.dayDone;
  }
}

final biblePlanProvider =
    StateNotifierProvider<BiblePlanController, BiblePlanState>((ref) {
  final controller = BiblePlanController();
  ref.listen(currentDayProvider, (_, _) => controller.refreshDay());
  return controller;
});

/// Progress (0…1) of any plan, active or not – for the picker.
double biblePlanProgress(BiblePlan plan) {
  final service = BibleReadingPlanService.instance;
  if (service.startDate(plan.id) == null) return 0;
  return BibleReadingPlanService.completedDays(plan, service.checked(plan.id)) / plan.totalDays;
}

bool biblePlanEverStarted(BiblePlan plan) =>
    BibleReadingPlanService.instance.startDate(plan.id) != null;

/// Saved favourite verses (newest first), stored in the app's collection
/// ("Gespeichert") as type `verse`.
final bibleFavoriteVersesProvider = Provider<List<CollectionItem>>((ref) {
  return ref
      .watch(collectionProvider)
      .where((i) => i.type == CollectionItemType.verse)
      .toList()
    ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
});

/// Bumped when the reader picks another Bible translation (widgets that show
/// Bible text watch it together with the language).
final bibleTranslationRevisionProvider = StateProvider<int>((ref) => 0);

const _kShowFavoritesKey = 'bible_plan_show_favorites';

/// Favourite-verse features (heart at the key verse, list, tap to save);
/// off by default, switch on in the plan settings.
final bibleShowFavoritesProvider = StateProvider<bool>((ref) {
  try {
    return UserPreferencesService.instance.getBool(_kShowFavoritesKey) ?? false;
  } catch (_) {
    return false;
  }
});

Future<void> setBibleShowFavorites(WidgetRef ref, bool value) async {
  ref.read(bibleShowFavoritesProvider.notifier).state = value;
  await UserPreferencesService.instance.setBool(_kShowFavoritesKey, value);
}
