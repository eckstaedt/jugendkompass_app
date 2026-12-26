import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/data/models/bible_reading_plan_model.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';

/// Group of plans in the picker ([custom] = put together by the user).
enum BiblePlanGroup { custom, wholeBible, newTestament, books, seasons }

/// One selectable Bible reading plan.
///
/// Texts are translation keys (see bible_plan_translations.dart):
/// `bp_<id>_title` and `bp_<id>_desc`.
class BiblePlan {
  final String id;
  final BiblePlanGroup group;
  final IconData icon;

  /// Plans tied to the calendar (Advent): starts on this month/day of the
  /// current year when started inside the plan's span, so day = date.
  final ({int month, int day})? fixedStart;

  /// Texts of the user's own plans (built-in plans use the keys below).
  final String Function()? customTitle;
  final String Function()? customDescription;

  final List<BibleReadingDay> Function() _build;
  List<BibleReadingDay>? _days;

  BiblePlan({
    required this.id,
    required this.group,
    required this.icon,
    required List<BibleReadingDay> Function() build,
    this.fixedStart,
    this.customTitle,
    this.customDescription,
  }) : _build = build;

  /// All days of the plan (built once).
  List<BibleReadingDay> get days => _days ??= _build();

  int get totalDays => days.length;

  int get totalChapters => days.fold(0, (sum, d) => sum + d.chapters.length);

  /// Average chapters per day, rounded (for "≈ 3 Kapitel pro Tag").
  int get chaptersPerDay => (totalChapters / totalDays).round().clamp(1, 99);

  String get titleKey => 'bp_${id}_title';
  String get descriptionKey => 'bp_${id}_desc';

  /// Title and description in the current app language.
  String get title => customTitle?.call() ?? bpText(titleKey);
  String get description => customDescription?.call() ?? bpText(descriptionKey);
}

/// Book of the Bible with its chapter count (German name = identifier).
class BibleBook {
  final String name;
  final int chapters;
  const BibleBook(this.name, this.chapters);
}

/// A run of chapters of one book.
typedef _Seg = (String book, int from, int to);

/// The 20 Bible reading plans of the app.
class BiblePlanCatalog {
  BiblePlanCatalog._();

  /// Canonical order (Protestant canon), 929 OT + 260 NT = 1189 chapters.
  static const List<BibleBook> books = [
    BibleBook('1. Mose', 50), BibleBook('2. Mose', 40), BibleBook('3. Mose', 27),
    BibleBook('4. Mose', 36), BibleBook('5. Mose', 34), BibleBook('Josua', 24),
    BibleBook('Richter', 21), BibleBook('Rut', 4), BibleBook('1. Samuel', 31),
    BibleBook('2. Samuel', 24), BibleBook('1. Könige', 22), BibleBook('2. Könige', 25),
    BibleBook('1. Chronik', 29), BibleBook('2. Chronik', 36), BibleBook('Esra', 10),
    BibleBook('Nehemia', 13), BibleBook('Ester', 10), BibleBook('Hiob', 42),
    BibleBook('Psalm', 150), BibleBook('Sprüche', 31), BibleBook('Prediger', 12),
    BibleBook('Hoheslied', 8), BibleBook('Jesaja', 66), BibleBook('Jeremia', 52),
    BibleBook('Klagelieder', 5), BibleBook('Hesekiel', 48), BibleBook('Daniel', 12),
    BibleBook('Hosea', 14), BibleBook('Joel', 3), BibleBook('Amos', 9),
    BibleBook('Obadja', 1), BibleBook('Jona', 4), BibleBook('Micha', 7),
    BibleBook('Nahum', 3), BibleBook('Habakuk', 3), BibleBook('Zefanja', 3),
    BibleBook('Haggai', 2), BibleBook('Sacharja', 14), BibleBook('Maleachi', 4),
    // Neues Testament
    BibleBook('Matthäus', 28), BibleBook('Markus', 16), BibleBook('Lukas', 24),
    BibleBook('Johannes', 21), BibleBook('Apostelgeschichte', 28), BibleBook('Römer', 16),
    BibleBook('1. Korinther', 16), BibleBook('2. Korinther', 13), BibleBook('Galater', 6),
    BibleBook('Epheser', 6), BibleBook('Philipper', 4), BibleBook('Kolosser', 4),
    BibleBook('1. Thessalonicher', 5), BibleBook('2. Thessalonicher', 3),
    BibleBook('1. Timotheus', 6), BibleBook('2. Timotheus', 4), BibleBook('Titus', 3),
    BibleBook('Philemon', 1), BibleBook('Hebräer', 13), BibleBook('Jakobus', 5),
    BibleBook('1. Petrus', 5), BibleBook('2. Petrus', 3), BibleBook('1. Johannes', 5),
    BibleBook('2. Johannes', 1), BibleBook('3. Johannes', 1), BibleBook('Judas', 1),
    BibleBook('Offenbarung', 22),
  ];

  static const int _ntStart = 39;

  /// 1-based book number (getbible.net numbering), or 0 if unknown.
  static int bookNumber(String book) => books.indexWhere((b) => b.name == book) + 1;

  static int chaptersOf(String book) =>
      books.firstWhere((b) => b.name == book, orElse: () => const BibleBook('', 0)).chapters;


  static final List<BiblePlan> plans = [
    // ── Die ganze Bibel ──
    BiblePlan(
      id: 'bible_year', // = the former "Bibel in 365 Tagen" (keeps its progress)
      group: BiblePlanGroup.wholeBible, icon: Icons.menu_book_rounded,
      build: () => spread(_all(), 365),
    ),
    BiblePlan(
      id: 'bible_chrono',
      group: BiblePlanGroup.wholeBible, icon: Icons.timeline_rounded,
      build: () => spread(_flatten(_chronological), 365),
    ),
    BiblePlan(
      id: 'bible_mixed',
      group: BiblePlanGroup.wholeBible, icon: Icons.shuffle_rounded,
      build: () => _mixed(365),
    ),
    BiblePlan(
      id: 'bible_2years',
      group: BiblePlanGroup.wholeBible, icon: Icons.hourglass_bottom_rounded,
      build: () => spread(_all(), 730),
    ),
    BiblePlan(
      id: 'ot_year',
      group: BiblePlanGroup.wholeBible, icon: Icons.landscape_rounded,
      build: () => spread(_range(0, _ntStart), 365),
    ),
    // ── Neues Testament ──
    BiblePlan(
      id: 'nt_260',
      group: BiblePlanGroup.newTestament, icon: Icons.auto_stories_rounded,
      build: () => spread(_range(_ntStart, books.length), 260),
    ),
    BiblePlan(
      id: 'nt_90',
      group: BiblePlanGroup.newTestament, icon: Icons.bolt_rounded,
      build: () => spread(_range(_ntStart, books.length), 90),
    ),
    BiblePlan(
      id: 'gospels',
      group: BiblePlanGroup.newTestament, icon: Icons.favorite_rounded,
      build: () => spread(_books(['Matthäus', 'Markus', 'Lukas', 'Johannes']), 89),
    ),
    BiblePlan(
      id: 'paul',
      group: BiblePlanGroup.newTestament, icon: Icons.mail_rounded,
      build: () => spread(
        _books(['Römer', '1. Korinther', '2. Korinther', 'Galater', 'Epheser', 'Philipper',
            'Kolosser', '1. Thessalonicher', '2. Thessalonicher', '1. Timotheus',
            '2. Timotheus', 'Titus', 'Philemon']),
        87,
      ),
    ),
    BiblePlan(
      id: 'acts',
      group: BiblePlanGroup.newTestament, icon: Icons.local_fire_department_rounded,
      build: () => spread(_books(['Apostelgeschichte']), 28),
    ),
    // ── Einzelne Bücher ──
    BiblePlan(
      id: 'john',
      group: BiblePlanGroup.books, icon: Icons.wb_sunny_rounded,
      build: () => spread(_books(['Johannes']), 21),
    ),
    BiblePlan(
      id: 'mark',
      group: BiblePlanGroup.books, icon: Icons.directions_run_rounded,
      build: () => spread(_books(['Markus']), 16),
    ),
    BiblePlan(
      id: 'romans',
      group: BiblePlanGroup.books, icon: Icons.balance_rounded,
      build: () => spread(_books(['Römer']), 16),
    ),
    BiblePlan(
      id: 'genesis',
      group: BiblePlanGroup.books, icon: Icons.public_rounded,
      build: () => spread(_books(['1. Mose']), 50),
    ),
    BiblePlan(
      id: 'psalms',
      group: BiblePlanGroup.books, icon: Icons.music_note_rounded,
      build: () => spread(_books(['Psalm']), 150),
    ),
    BiblePlan(
      id: 'proverbs',
      group: BiblePlanGroup.books, icon: Icons.lightbulb_rounded,
      build: () => spread(_books(['Sprüche']), 31),
    ),
    BiblePlan(
      id: 'wisdom',
      group: BiblePlanGroup.books, icon: Icons.spa_rounded,
      build: () => spread(_books(['Hiob', 'Psalm', 'Sprüche', 'Prediger', 'Hoheslied']), 120),
    ),
    BiblePlan(
      id: 'prophets',
      group: BiblePlanGroup.books, icon: Icons.campaign_rounded,
      build: () => spread(_range(22, _ntStart), 125),
    ),
    // ── Feste & Zeiten ──
    BiblePlan(
      id: 'advent',
      group: BiblePlanGroup.seasons, icon: Icons.star_rounded,
      fixedStart: (month: 12, day: 1),
      build: () => spread(_books(['Lukas']), 24),
    ),
    BiblePlan(
      id: 'easter',
      group: BiblePlanGroup.seasons, icon: Icons.wb_twilight_rounded,
      build: () => spread(
        _flatten(const [
          ('Matthäus', 26, 28), ('Markus', 14, 16), ('Lukas', 22, 24), ('Johannes', 13, 21),
        ]),
        18,
      ),
    ),
  ];

  /// Built-in or own plan.
  static BiblePlan? byId(String? id) {
    for (final p in plans) {
      if (p.id == id) return p;
    }
    if (id == null || !id.startsWith(CustomBiblePlan.idPrefix)) return null;
    return CustomBiblePlanService.instance.byId(id);
  }

  // ── Builders ──────────────────────────────────────────────────────────────

  static List<BibleReadingChapter> _range(int fromBook, int toBook) => [
        for (final b in books.sublist(fromBook, toBook))
          for (var c = 1; c <= b.chapters; c++) BibleReadingChapter(book: b.name, chapter: c),
      ];

  static List<BibleReadingChapter> _all() => _range(0, books.length);

  static List<BibleReadingChapter> _books(List<String> names) => [
        for (final n in names)
          for (var c = 1; c <= chaptersOf(n); c++) BibleReadingChapter(book: n, chapter: c),
      ];

  static List<BibleReadingChapter> _flatten(List<_Seg> segs) => [
        for (final (book, from, to) in segs)
          for (var c = from; c <= to; c++) BibleReadingChapter(book: book, chapter: c),
      ];

  /// Distributes [chapters] evenly over [days] (cumulative rounding: no gaps,
  /// no repeats, every day gets at least one chapter if there are enough).
  static List<BibleReadingDay> spread(List<BibleReadingChapter> chapters, int days) {
    final result = <BibleReadingDay>[];
    var previous = 0;
    for (var day = 1; day <= days; day++) {
      final boundary = (day * chapters.length / days).round();
      result.add(BibleReadingDay(dayNumber: day, chapters: chapters.sublist(previous, boundary)));
      previous = boundary;
    }
    return result;
  }

  /// Every day a bit of Old Testament, Psalms/Proverbs and New Testament.
  static List<BibleReadingDay> _mixed(int days) {
    final ot = [
      for (final c in _range(0, _ntStart))
        if (c.book != 'Psalm' && c.book != 'Sprüche') c,
    ];
    final poetry = _books(['Psalm', 'Sprüche']);
    final nt = _range(_ntStart, books.length);
    final a = spread(ot, days), b = spread(poetry, days), c = spread(nt, days);
    return [
      for (var i = 0; i < days; i++)
        BibleReadingDay(
          dayNumber: i + 1,
          chapters: [...a[i].chapters, ...b[i].chapters, ...c[i].chapters],
        ),
    ];
  }

  /// The Bible in the order the events happened (common simplified order).
  static const List<_Seg> _chronological = [
    ('1. Mose', 1, 11), ('Hiob', 1, 42), ('1. Mose', 12, 50),
    ('2. Mose', 1, 40), ('3. Mose', 1, 27), ('4. Mose', 1, 36), ('5. Mose', 1, 34),
    ('Psalm', 90, 90),
    ('Josua', 1, 24), ('Richter', 1, 21), ('Rut', 1, 4),
    ('1. Samuel', 1, 31), ('2. Samuel', 1, 24), ('1. Chronik', 1, 29),
    ('Psalm', 1, 89), ('Psalm', 91, 150),
    ('1. Könige', 1, 11), ('2. Chronik', 1, 9),
    ('Sprüche', 1, 31), ('Prediger', 1, 12), ('Hoheslied', 1, 8),
    ('1. Könige', 12, 22), ('2. Könige', 1, 14),
    ('Jona', 1, 4), ('Amos', 1, 9), ('Hosea', 1, 14),
    ('2. Könige', 15, 17), ('Jesaja', 1, 66), ('Micha', 1, 7),
    ('2. Könige', 18, 25), ('2. Chronik', 10, 36),
    ('Joel', 1, 3), ('Nahum', 1, 3), ('Zefanja', 1, 3), ('Habakuk', 1, 3),
    ('Jeremia', 1, 52), ('Klagelieder', 1, 5), ('Obadja', 1, 1),
    ('Hesekiel', 1, 48), ('Daniel', 1, 12),
    ('Esra', 1, 6), ('Haggai', 1, 2), ('Sacharja', 1, 14), ('Ester', 1, 10),
    ('Esra', 7, 10), ('Nehemia', 1, 13), ('Maleachi', 1, 4),
    // Neues Testament
    ('Matthäus', 1, 28), ('Markus', 1, 16), ('Lukas', 1, 24), ('Johannes', 1, 21),
    ('Apostelgeschichte', 1, 14), ('Jakobus', 1, 5), ('Galater', 1, 6),
    ('Apostelgeschichte', 15, 18), ('1. Thessalonicher', 1, 5), ('2. Thessalonicher', 1, 3),
    ('Apostelgeschichte', 19, 19), ('1. Korinther', 1, 16), ('2. Korinther', 1, 13),
    ('Römer', 1, 16), ('Apostelgeschichte', 20, 28),
    ('Epheser', 1, 6), ('Philipper', 1, 4), ('Kolosser', 1, 4), ('Philemon', 1, 1),
    ('1. Timotheus', 1, 6), ('Titus', 1, 3), ('1. Petrus', 1, 5), ('2. Timotheus', 1, 4),
    ('2. Petrus', 1, 3), ('Hebräer', 1, 13), ('Judas', 1, 1),
    ('1. Johannes', 1, 5), ('2. Johannes', 1, 1), ('3. Johannes', 1, 1),
    ('Offenbarung', 1, 22),
  ];
}
