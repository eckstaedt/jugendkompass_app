import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:path_provider/path_provider.dart';

/// One verse of a chapter.
class BibleVerse {
  final int number;
  final String text;
  const BibleVerse(this.number, this.text);
}

/// Bible text from getbible.net (free, public-domain translations).
///
/// German: Schlachter 1951. Chapters are cached in memory and on disk, so a
/// chapter is downloaded only once.
class BibleTextService {
  BibleTextService._();
  static final BibleTextService instance = BibleTextService._();

  /// Translation per app language.
  static const Map<String, ({String id, String label})> translations = {
    'de': (id: 'schlachter', label: 'Schlachter 1951'),
    'en': (id: 'web', label: 'World English Bible'),
    'ru': (id: 'synodal', label: 'Синодальный перевод'),
    'es': (id: 'valera', label: 'Reina-Valera 1909'),
    'pl': (id: 'polugdanska', label: 'Uwspółcześniona Biblia gdańska'),
    'tr': (id: 'turkish', label: 'Kutsal Kitap'),
    'he': (id: 'modernhebrew', label: 'עברית מודרנית'),
  };

  static ({String id, String label}) get current =>
      translations[AppTranslations.currentLanguage.locale.languageCode] ?? translations['de']!;

  final Map<String, List<BibleVerse>> _memory = {};
  final Map<String, Future<List<BibleVerse>>> _loading = {};

  /// Verses of [book] [chapter] in the current language.
  Future<List<BibleVerse>> chapter(String book, int chapter) {
    final tr = current.id;
    final nr = BiblePlanCatalog.bookNumber(book);
    final key = '$tr/$nr/$chapter';
    final cached = _memory[key];
    if (cached != null) return Future.value(cached);
    return _loading[key] ??= _load(tr, nr, chapter, key).whenComplete(() => _loading.remove(key));
  }

  Future<List<BibleVerse>> _load(String tr, int nr, int chapter, String key) async {
    if (nr <= 0) throw ArgumentError('Unknown book');
    File? file;
    if (!kIsWeb) {
      try {
        final dir = await getApplicationSupportDirectory();
        file = File('${dir.path}/bible/$tr-$nr-$chapter.json');
        if (await file.exists()) {
          final verses = _parse(await file.readAsString());
          if (verses.isNotEmpty) return _memory[key] = verses;
        }
      } catch (_) {}
    }

    final res = await http
        .get(Uri.parse('https://api.getbible.net/v2/$tr/$nr/$chapter.json'))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw HttpException('Bibeltext ${res.statusCode}');
    final body = utf8.decode(res.bodyBytes);
    final verses = _parse(body);
    if (verses.isEmpty) throw const FormatException('Leeres Kapitel');
    try {
      await file?.parent.create(recursive: true);
      await file?.writeAsString(body);
    } catch (_) {}
    return _memory[key] = verses;
  }

  static List<BibleVerse> _parse(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    return [
      for (final v in (data['verses'] as List? ?? const []))
        BibleVerse(
          (v['verse'] as num).toInt(),
          (v['text'] as String? ?? '').replaceAll(RegExp(r'\s+'), ' ').trim(),
        ),
    ];
  }
}
