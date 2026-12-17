import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:path_provider/path_provider.dart';

/// One verse of a chapter.
class BibleVerse {
  final int number;
  final String text;
  const BibleVerse(this.number, this.text);
}

/// A Bible translation the reader can choose.
class BibleTranslation {
  /// Unique id, also the source's code (e.g. `S00`).
  final String id;
  final String name;

  /// true = bolls.life, false = getbible.net.
  final bool bolls;
  const BibleTranslation(this.id, this.name, {this.bolls = true});
}

/// Bible text, chapter by chapter, cached in memory and on disk (a chapter is
/// downloaded once per translation).
///
/// Sources: bolls.life (fast; Schlachter 2000 and other modern translations)
/// and getbible.net (Turkish, Hebrew).
class BibleTextService {
  BibleTextService._();
  static final BibleTextService instance = BibleTextService._();

  /// Translations per app language; the first one is the default.
  static const Map<String, List<BibleTranslation>> options = {
    'de': [
      BibleTranslation('S00', 'Schlachter 2000'),
      BibleTranslation('LUT', 'Luther 1912'),
      BibleTranslation('ELB', 'Elberfelder 1871'),
      BibleTranslation('MB', 'Menge-Bibel'),
      BibleTranslation('HFA', 'Hoffnung für Alle'),
      BibleTranslation('NeU', 'Neue evangelistische Übersetzung'),
      BibleTranslation('SCH', 'Schlachter 1951'),
    ],
    'en': [
      BibleTranslation('ESV', 'English Standard Version'),
      BibleTranslation('NLT', 'New Living Translation'),
      BibleTranslation('NKJV', 'New King James Version'),
      BibleTranslation('BSB', 'Berean Standard Bible'),
      BibleTranslation('KJV', 'King James Version'),
      BibleTranslation('WEB', 'World English Bible'),
    ],
    'ru': [
      BibleTranslation('SYNOD', 'Синодальный перевод'),
      BibleTranslation('NRT', 'Новый русский перевод'),
    ],
    'es': [
      BibleTranslation('RV1960', 'Reina-Valera 1960'),
      BibleTranslation('NTV', 'Nueva Traducción Viviente'),
      BibleTranslation('LBLA', 'La Biblia de las Américas'),
    ],
    'pl': [
      BibleTranslation('BW', 'Biblia warszawska'),
      BibleTranslation('UBG18', 'Uwspółcześniona Biblia gdańska'),
      BibleTranslation('BG', 'Biblia gdańska'),
    ],
    'tr': [BibleTranslation('turkish', 'Kutsal Kitap', bolls: false)],
    'he': [BibleTranslation('modernhebrew', 'עברית מודרנית', bolls: false)],
  };

  static String get _lang => AppTranslations.currentLanguage.locale.languageCode;
  static String _prefKey(String lang) => 'bible_translation_$lang';

  /// Translations for the current app language.
  static List<BibleTranslation> get available => options[_lang] ?? options['de']!;

  /// The chosen (or default) translation for the current app language.
  static BibleTranslation get current {
    final list = available;
    String? saved;
    try {
      saved = UserPreferencesService.instance.getString(_prefKey(_lang));
    } catch (_) {}
    return list.firstWhere((t) => t.id == saved, orElse: () => list.first);
  }

  static Future<void> select(String id) =>
      UserPreferencesService.instance.setString(_prefKey(_lang), id);

  final Map<String, List<BibleVerse>> _memory = {};
  final Map<String, Future<List<BibleVerse>>> _loading = {};

  /// Verses already in memory (no waiting), or null.
  List<BibleVerse>? cached(String book, int chapter) =>
      _memory['${current.id}/${BiblePlanCatalog.bookNumber(book)}/$chapter'];

  /// Verses of [book] [chapter] in the chosen translation.
  Future<List<BibleVerse>> chapter(String book, int chapter) {
    final tr = current;
    final nr = BiblePlanCatalog.bookNumber(book);
    final key = '${tr.id}/$nr/$chapter';
    final mem = _memory[key];
    if (mem != null) return Future.value(mem);
    return _loading[key] ??= _load(tr, nr, chapter, key).whenComplete(() => _loading.remove(key));
  }

  /// Loads chapters in the background (e.g. today's reading).
  void prefetch(Iterable<(String, int)> chapters) {
    for (final (book, ch) in chapters) {
      chapter(book, ch).catchError((Object _) => const <BibleVerse>[]);
    }
  }

  Future<List<BibleVerse>> _load(BibleTranslation tr, int nr, int chapter, String key) async {
    if (nr <= 0) throw ArgumentError('Unknown book');
    File? file;
    if (!kIsWeb) {
      try {
        final dir = await getApplicationSupportDirectory();
        file = File('${dir.path}/bible/${tr.id}-$nr-$chapter.json');
        if (await file.exists()) {
          final verses = _parse(await file.readAsString(), tr);
          if (verses.isNotEmpty) return _memory[key] = verses;
        }
      } catch (_) {}
    }

    final url = tr.bolls
        ? 'https://bolls.life/get-text/${tr.id}/$nr/$chapter/'
        : 'https://api.getbible.net/v2/${tr.id}/$nr/$chapter.json';
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) throw HttpException('Bibeltext ${res.statusCode}');
    final body = utf8.decode(res.bodyBytes);
    final verses = _parse(body, tr);
    if (verses.isEmpty) throw const FormatException('Leeres Kapitel');
    try {
      await file?.parent.create(recursive: true);
      await file?.writeAsString(body);
    } catch (_) {}
    return _memory[key] = verses;
  }

  static List<BibleVerse> _parse(String json, BibleTranslation tr) {
    final data = jsonDecode(json);
    final list = tr.bolls ? data as List : ((data as Map)['verses'] as List? ?? const []);
    return [
      for (final v in list)
        BibleVerse((v['verse'] as num).toInt(), cleanText(v['text'] as String? ?? '')),
    ];
  }

  /// Removes footnotes, Strong's numbers and markup from a verse.
  @visibleForTesting
  static String cleanText(String raw) => raw
      .replaceAll(RegExp(r'<(f|S|sup)>.*?</\1>', dotAll: true), '')
      .replaceAll(RegExp(r'<br\s*/?>'), ' ')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll(RegExp(r'[\[\]]'), '')
      .replaceAllMapped(RegExp(r'\s+([,.;:!?])'), (m) => m[1]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
