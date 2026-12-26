import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/localization/bible_books.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/data/models/bible_reading_plan_model.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';

/// Chapters [from]…[to] of one book in a custom plan.
class CustomPlanPart {
  final String book;
  final int from;
  final int to;

  const CustomPlanPart(this.book, this.from, this.to);

  CustomPlanPart.whole(this.book)
      : from = 1,
        to = BiblePlanCatalog.chaptersOf(book);

  int get count => to - from + 1;
  bool get isWhole => from == 1 && to == BiblePlanCatalog.chaptersOf(book);

  /// "Römer" / "Römer 1–8" in the app language.
  String get label {
    final name = BibleBooks.localize(book);
    if (isWhole) return name;
    return from == to ? '$name $from' : '$name $from–$to';
  }
}

/// A reading plan the user put together.
class CustomBiblePlan {
  static const idPrefix = 'custom_';

  /// Longest plan / most chapters a day that can be chosen.
  static const maxTotalDays = 1095;
  static const maxChaptersPerDay = 25;
  static const maxNameLength = 40;

  final String id;

  /// Empty = named after its books.
  final String name;
  final List<CustomPlanPart> parts;

  /// null = [defaultDays].
  final int? days;

  /// true = the books run side by side, false = one after the other.
  final bool mixed;

  const CustomBiblePlan({
    required this.id,
    required this.name,
    required this.parts,
    this.days,
    this.mixed = false,
  });

  static String newId() => '$idPrefix${DateTime.now().microsecondsSinceEpoch}';

  int get totalChapters => parts.fold(0, (sum, p) => sum + p.count);

  /// Standard length: a chapter a day, faster for long selections (about 2 a
  /// day), at most a year.
  static int defaultDays(int chapters) =>
      chapters <= 90 ? math.max(1, chapters) : math.min(365, math.max(90, (chapters / 2).ceil()));

  static int minDays(int chapters) => math.max(1, (chapters / maxChaptersPerDay).ceil());

  /// Every day has at least one chapter.
  static int maxDays(int chapters) => math.max(1, math.min(maxTotalDays, chapters));

  int get effectiveDays {
    final n = totalChapters;
    return (days ?? defaultDays(n)).clamp(minDays(n), maxDays(n));
  }

  String get title {
    if (name.trim().isNotEmpty) return name.trim();
    if (parts.length <= 2) return parts.map((p) => p.label).join(', ');
    return bpText('bp_custom_default_name');
  }

  String get description => parts.map((p) => p.label).join(', ');

  List<BibleReadingChapter> get chapters {
    final all = [
      for (var p = 0; p < parts.length; p++)
        for (var c = parts[p].from; c <= parts[p].to; c++)
          (
            position: (c - parts[p].from + 0.5) / parts[p].count,
            part: p,
            chapter: BibleReadingChapter(book: parts[p].book, chapter: c),
          ),
    ];
    if (mixed) {
      // Every book spans the whole plan; each keeps its chapter order.
      all.sort((a, b) {
        final byPosition = a.position.compareTo(b.position);
        return byPosition != 0 ? byPosition : a.part.compareTo(b.part);
      });
    }
    return [for (final e in all) e.chapter];
  }

  BiblePlan toPlan() => BiblePlan(
        id: id,
        group: BiblePlanGroup.custom,
        icon: Icons.edit_rounded,
        customTitle: () => title,
        customDescription: () => description,
        build: () => BiblePlanCatalog.spread(chapters, effectiveDays),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'parts': [
          for (final p in parts) [p.book, p.from, p.to],
        ],
        if (days != null) 'days': days,
        'mixed': mixed,
      };

  /// null if the stored data is unusable.
  static CustomBiblePlan? fromJson(Object? json) {
    try {
      final map = json as Map<String, dynamic>;
      final id = map['id'] as String;
      final parts = <CustomPlanPart>[];
      for (final raw in map['parts'] as List) {
        final [String book, int from, int to] = raw as List;
        final last = BiblePlanCatalog.chaptersOf(book);
        if (from < 1 || to < from || to > last) continue;
        parts.add(CustomPlanPart(book, from, to));
      }
      if (!id.startsWith(idPrefix) || parts.isEmpty) return null;
      return CustomBiblePlan(
        id: id,
        name: map['name'] as String? ?? '',
        parts: parts,
        days: map['days'] as int?,
        mixed: map['mixed'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }
}

/// The user's own plans (SharedPreferences, newest first).
class CustomBiblePlanService {
  static final CustomBiblePlanService instance = CustomBiblePlanService._();
  CustomBiblePlanService._();

  static const _key = 'bible_plan_custom_plans';

  UserPreferencesService get _prefs => UserPreferencesService.instance;

  String? _raw;
  List<CustomBiblePlan> _specs = const [];
  List<BiblePlan> _plans = const [];

  void _sync() {
    final raw = _prefs.getString(_key);
    if (raw == _raw) return;
    var specs = <CustomBiblePlan>[];
    if (raw != null) {
      try {
        specs = (jsonDecode(raw) as List).map(CustomBiblePlan.fromJson).nonNulls.toList();
      } catch (_) {}
    }
    _raw = raw;
    _specs = specs;
    _plans = [for (final s in specs) s.toPlan()];
  }

  List<BiblePlan> get plans {
    _sync();
    return _plans;
  }

  BiblePlan? byId(String id) => plans.where((p) => p.id == id).firstOrNull;

  CustomBiblePlan? specOf(String id) {
    _sync();
    return _specs.where((s) => s.id == id).firstOrNull;
  }

  /// Adds [spec] or replaces the plan with the same id.
  Future<void> save(CustomBiblePlan spec) {
    _sync();
    final list = [..._specs];
    final i = list.indexWhere((s) => s.id == spec.id);
    i < 0 ? list.insert(0, spec) : list[i] = spec;
    return _write(list);
  }

  Future<void> delete(String id) {
    _sync();
    return _write(_specs.where((s) => s.id != id).toList());
  }

  Future<void> _write(List<CustomBiblePlan> list) =>
      _prefs.setString(_key, jsonEncode([for (final s in list) s.toJson()]));
}
