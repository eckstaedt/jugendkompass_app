import 'package:jugendkompass_app/data/models/bible_reading_plan_model.dart';

/// Key verse of a day's reading.
class BibleKeyVerse {
  final String book;
  final int chapter;
  final int verse;

  /// true = a well-known key verse of the chapter, false = simply the start
  /// of today's reading (chapter without curated key verse).
  final bool curated;

  const BibleKeyVerse(this.book, this.chapter, this.verse, {required this.curated});
}

/// Curated key verses per chapter ("Buch Kapitel" → Vers).
///
/// Only verses whose numbering is the same in the German and the other
/// translations (Psalm titles, Joel, Isaiah 9 … are left out on purpose).
class BibleKeyVerses {
  BibleKeyVerses._();

  /// The key verse for [chapters] (first curated one, else verse 1 of the
  /// first chapter).
  static BibleKeyVerse? forReading(List<BibleReadingChapter> chapters) {
    if (chapters.isEmpty) return null;
    for (final c in chapters) {
      final v = _verses['${c.book} ${c.chapter}'];
      if (v != null) return BibleKeyVerse(c.book, c.chapter, v, curated: true);
    }
    final first = chapters.first;
    return BibleKeyVerse(first.book, first.chapter, 1, curated: false);
  }

  static const Map<String, int> _verses = {
    // ── Altes Testament ──
    '1. Mose 1': 1, '1. Mose 2': 7, '1. Mose 3': 15, '1. Mose 6': 8, '1. Mose 8': 22,
    '1. Mose 9': 13, '1. Mose 12': 2, '1. Mose 15': 6, '1. Mose 18': 14, '1. Mose 22': 8,
    '1. Mose 28': 15, '1. Mose 39': 2, '1. Mose 50': 20,
    '2. Mose 3': 14, '2. Mose 14': 14, '2. Mose 15': 2, '2. Mose 20': 3, '2. Mose 33': 14,
    '2. Mose 34': 6,
    '3. Mose 19': 18, '4. Mose 6': 24, '4. Mose 23': 19, '5. Mose 6': 5, '5. Mose 30': 19,
    '5. Mose 31': 6,
    'Josua 1': 9, 'Josua 24': 15, 'Rut 1': 16, '1. Samuel 16': 7, '2. Samuel 22': 2,
    '1. Könige 18': 21, '1. Könige 19': 12, '1. Chronik 16': 34, '2. Chronik 7': 14,
    'Nehemia 8': 10, 'Ester 4': 14, 'Hiob 1': 21, 'Hiob 19': 25, 'Hiob 42': 2,
    'Psalm 23': 1, 'Psalm 27': 1, 'Psalm 37': 5, 'Psalm 90': 12, 'Psalm 91': 1,
    'Psalm 103': 2, 'Psalm 119': 105, 'Psalm 121': 2, 'Psalm 139': 23, 'Psalm 150': 6,
    'Sprüche 1': 7, 'Sprüche 3': 5, 'Sprüche 4': 23, 'Sprüche 9': 10, 'Sprüche 15': 1,
    'Sprüche 16': 3, 'Sprüche 17': 17, 'Sprüche 18': 10, 'Sprüche 22': 6, 'Sprüche 31': 30,
    'Prediger 3': 1, 'Prediger 12': 13,
    'Jesaja 6': 8, 'Jesaja 7': 14, 'Jesaja 26': 3, 'Jesaja 40': 31, 'Jesaja 41': 10,
    'Jesaja 43': 1, 'Jesaja 53': 5, 'Jesaja 55': 8,
    'Jeremia 29': 11, 'Jeremia 31': 3, 'Jeremia 33': 3, 'Klagelieder 3': 22,
    'Hesekiel 36': 26, 'Hosea 6': 6, 'Amos 5': 24, 'Jona 4': 2, 'Micha 6': 8, 'Nahum 1': 7,
    'Habakuk 3': 18, 'Zefanja 3': 17, 'Sacharja 4': 6, 'Maleachi 3': 10,

    // ── Neues Testament ──
    'Matthäus 1': 21, 'Matthäus 2': 2, 'Matthäus 3': 17, 'Matthäus 4': 4, 'Matthäus 5': 16,
    'Matthäus 6': 33, 'Matthäus 7': 7, 'Matthäus 8': 27, 'Matthäus 9': 37, 'Matthäus 10': 32,
    'Matthäus 11': 28, 'Matthäus 12': 50, 'Matthäus 13': 44, 'Matthäus 14': 31,
    'Matthäus 15': 28, 'Matthäus 16': 24, 'Matthäus 17': 20, 'Matthäus 18': 20,
    'Matthäus 19': 26, 'Matthäus 20': 28, 'Matthäus 21': 22, 'Matthäus 22': 37,
    'Matthäus 23': 12, 'Matthäus 24': 35, 'Matthäus 25': 40, 'Matthäus 26': 41,
    'Matthäus 27': 54, 'Matthäus 28': 20,
    'Markus 1': 17, 'Markus 2': 17, 'Markus 3': 35, 'Markus 4': 39, 'Markus 5': 36,
    'Markus 6': 50, 'Markus 7': 37, 'Markus 8': 36, 'Markus 9': 23, 'Markus 10': 45,
    'Markus 11': 24, 'Markus 12': 30, 'Markus 13': 31, 'Markus 14': 36, 'Markus 15': 39,
    'Markus 16': 6,
    'Lukas 1': 37, 'Lukas 2': 11, 'Lukas 3': 22, 'Lukas 4': 18, 'Lukas 5': 32, 'Lukas 6': 31,
    'Lukas 7': 50, 'Lukas 8': 50, 'Lukas 9': 23, 'Lukas 10': 27, 'Lukas 11': 9,
    'Lukas 12': 34, 'Lukas 13': 24, 'Lukas 14': 11, 'Lukas 15': 7, 'Lukas 16': 10,
    'Lukas 17': 21, 'Lukas 18': 27, 'Lukas 19': 10, 'Lukas 20': 38, 'Lukas 21': 33,
    'Lukas 22': 42, 'Lukas 23': 43, 'Lukas 24': 6,
    'Johannes 1': 14, 'Johannes 2': 5, 'Johannes 3': 16, 'Johannes 4': 14, 'Johannes 5': 24,
    'Johannes 6': 35, 'Johannes 7': 38, 'Johannes 8': 12, 'Johannes 9': 25,
    'Johannes 10': 11, 'Johannes 11': 25, 'Johannes 12': 24, 'Johannes 13': 34,
    'Johannes 14': 6, 'Johannes 15': 5, 'Johannes 16': 33, 'Johannes 17': 17,
    'Johannes 18': 37, 'Johannes 19': 30, 'Johannes 20': 29, 'Johannes 21': 17,
    'Apostelgeschichte 1': 8, 'Apostelgeschichte 2': 42, 'Apostelgeschichte 3': 6,
    'Apostelgeschichte 4': 12, 'Apostelgeschichte 5': 29, 'Apostelgeschichte 6': 7,
    'Apostelgeschichte 7': 56, 'Apostelgeschichte 8': 35, 'Apostelgeschichte 9': 15,
    'Apostelgeschichte 10': 34, 'Apostelgeschichte 11': 26, 'Apostelgeschichte 12': 5,
    'Apostelgeschichte 13': 38, 'Apostelgeschichte 14': 22, 'Apostelgeschichte 15': 11,
    'Apostelgeschichte 16': 31, 'Apostelgeschichte 17': 27, 'Apostelgeschichte 18': 9,
    'Apostelgeschichte 19': 20, 'Apostelgeschichte 20': 24, 'Apostelgeschichte 21': 13,
    'Apostelgeschichte 22': 16, 'Apostelgeschichte 23': 11, 'Apostelgeschichte 24': 16,
    'Apostelgeschichte 26': 18, 'Apostelgeschichte 27': 25, 'Apostelgeschichte 28': 31,
    'Römer 1': 16, 'Römer 2': 4, 'Römer 3': 23, 'Römer 4': 3, 'Römer 5': 8, 'Römer 6': 23,
    'Römer 7': 25, 'Römer 8': 28, 'Römer 9': 16, 'Römer 10': 9, 'Römer 11': 33,
    'Römer 12': 2, 'Römer 13': 10, 'Römer 14': 8, 'Römer 15': 13, 'Römer 16': 20,
    '1. Korinther 1': 18, '1. Korinther 2': 9, '1. Korinther 3': 16, '1. Korinther 4': 20,
    '1. Korinther 5': 7, '1. Korinther 6': 19, '1. Korinther 7': 23, '1. Korinther 8': 6,
    '1. Korinther 9': 24, '1. Korinther 10': 13, '1. Korinther 11': 26,
    '1. Korinther 12': 27, '1. Korinther 13': 13, '1. Korinther 14': 33,
    '1. Korinther 15': 57, '1. Korinther 16': 14,
    '2. Korinther 1': 4, '2. Korinther 2': 14, '2. Korinther 3': 17, '2. Korinther 4': 18,
    '2. Korinther 5': 17, '2. Korinther 6': 2, '2. Korinther 7': 10, '2. Korinther 8': 9,
    '2. Korinther 9': 7, '2. Korinther 10': 5, '2. Korinther 11': 30, '2. Korinther 12': 9,
    '2. Korinther 13': 11,
    'Galater 1': 10, 'Galater 2': 20, 'Galater 3': 28, 'Galater 4': 7, 'Galater 5': 22,
    'Galater 6': 9,
    'Epheser 1': 7, 'Epheser 2': 8, 'Epheser 3': 20, 'Epheser 4': 32, 'Epheser 5': 8,
    'Epheser 6': 10,
    'Philipper 1': 21, 'Philipper 2': 5, 'Philipper 3': 14, 'Philipper 4': 13,
    'Kolosser 1': 13, 'Kolosser 2': 6, 'Kolosser 3': 23, 'Kolosser 4': 2,
    '1. Thessalonicher 1': 3, '1. Thessalonicher 2': 13, '1. Thessalonicher 3': 12,
    '1. Thessalonicher 4': 17, '1. Thessalonicher 5': 16,
    '2. Thessalonicher 1': 3, '2. Thessalonicher 2': 15, '2. Thessalonicher 3': 3,
    '1. Timotheus 1': 15, '1. Timotheus 2': 5, '1. Timotheus 3': 16, '1. Timotheus 4': 12,
    '1. Timotheus 5': 8, '1. Timotheus 6': 12,
    '2. Timotheus 1': 7, '2. Timotheus 2': 15, '2. Timotheus 3': 16, '2. Timotheus 4': 7,
    'Titus 1': 2, 'Titus 2': 11, 'Titus 3': 5, 'Philemon 1': 6,
    'Hebräer 1': 3, 'Hebräer 2': 18, 'Hebräer 3': 15, 'Hebräer 4': 12, 'Hebräer 5': 9,
    'Hebräer 6': 19, 'Hebräer 7': 25, 'Hebräer 8': 12, 'Hebräer 9': 14, 'Hebräer 10': 23,
    'Hebräer 11': 1, 'Hebräer 12': 2, 'Hebräer 13': 8,
    'Jakobus 1': 5, 'Jakobus 2': 17, 'Jakobus 3': 17, 'Jakobus 4': 8, 'Jakobus 5': 16,
    '1. Petrus 1': 3, '1. Petrus 2': 9, '1. Petrus 3': 15, '1. Petrus 4': 10,
    '1. Petrus 5': 7, '2. Petrus 1': 19, '2. Petrus 2': 9, '2. Petrus 3': 9,
    '1. Johannes 1': 9, '1. Johannes 2': 17, '1. Johannes 3': 1, '1. Johannes 4': 16,
    '1. Johannes 5': 12, '2. Johannes 1': 6, '3. Johannes 1': 4, 'Judas 1': 24,
    'Offenbarung 1': 8, 'Offenbarung 2': 10, 'Offenbarung 3': 20, 'Offenbarung 4': 11,
    'Offenbarung 5': 12, 'Offenbarung 7': 17, 'Offenbarung 11': 15, 'Offenbarung 12': 11,
    'Offenbarung 15': 3, 'Offenbarung 19': 16, 'Offenbarung 21': 4, 'Offenbarung 22': 20,
  };
}
