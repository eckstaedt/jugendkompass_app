import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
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

  /// getbible.net id used when bolls.life can't be reached.
  final String? fallback;

  /// Different source id for the New Testament (books 40–66), e.g. Hebrew.
  final String? ntId;
  const BibleTranslation(this.id, this.name, {this.bolls = true, this.fallback, this.ntId});

  /// Source id for book number [nr].
  String sourceFor(int nr) => nr >= 40 && ntId != null ? ntId! : id;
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
  ///
  /// ONLY public-domain texts: modern translations (Schlachter 2000, Hoffnung
  /// für Alle, ESV, NIV, RV1960 …) are copyrighted and need the publisher's
  /// licence, also when an API serves them for free. Add one here only with a
  /// written licence (App Store guideline 5.2.1).
  static const Map<String, List<BibleTranslation>> options = {
    'de': [
      BibleTranslation('LUT', 'Luther 1912', fallback: 'elberfelder'),
      BibleTranslation('elberfelder1905', 'Elberfelder 1905', bolls: false),
      BibleTranslation('ELB', 'Elberfelder 1871', fallback: 'elberfelder'),
    ],
    'en': [
      BibleTranslation('WEB', 'World English Bible', fallback: 'web'),
      BibleTranslation('BSB', 'Berean Standard Bible'),
      BibleTranslation('KJV', 'King James Version', fallback: 'kjv'),
    ],
    'ru': [BibleTranslation('SYNOD', 'Синодальный перевод', fallback: 'synodal')],
    'es': [BibleTranslation('valera', 'Reina-Valera 1909', bolls: false)],
    'pl': [BibleTranslation('BG', 'Biblia gdańska 1881', fallback: 'polugdanska')],
    // No public-domain Turkish text available: German and English instead.
    'tr': [
      BibleTranslation('LUT', 'Luther 1912 (Deutsch)', fallback: 'elberfelder'),
      BibleTranslation('WEB', 'World English Bible (English)', fallback: 'web'),
    ],
    // Hebrew Old Testament (Westminster Leningrad Codex) + Delitzsch NT 1877.
    'he': [BibleTranslation('WLC', 'תנ״ך + דליטש 1877', ntId: 'DHNT')],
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

  @visibleForTesting
  void debugPut(String book, int chapter, List<BibleVerse> verses) =>
      _memory['${current.id}/${BiblePlanCatalog.bookNumber(book)}/$chapter'] = verses;

  /// Verses of [book] [chapter] in the chosen translation.
  Future<List<BibleVerse>> chapter(String book, int chapter) {
    final tr = current;
    final nr = BiblePlanCatalog.bookNumber(book);
    final key = '${tr.id}/$nr/$chapter';
    final mem = _memory[key];
    if (mem != null) return Future.value(mem);
    // Block body on purpose: `=> _loading.remove(key)` would return this very
    // future to whenComplete, which then waits for itself forever.
    return _loading[key] ??= _load(tr, nr, chapter, key).whenComplete(() {
      _loading.remove(key);
    });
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

    List<BibleVerse> verses;
    String body;
    try {
      body = await _get(tr.bolls
          ? 'https://bolls.life/get-text/${tr.sourceFor(nr)}/$nr/$chapter/'
          : 'https://api.getbible.net/v2/${tr.sourceFor(nr)}/$nr/$chapter.json');
      verses = _parse(body, tr);
      if (verses.isEmpty) throw const FormatException('Leeres Kapitel');
    } catch (e) {
      final fb = tr.fallback;
      if (fb == null) rethrow;
      // Second source (same or closest translation); kept in memory only.
      final alt = BibleTranslation(fb, tr.name, bolls: false);
      verses = _parse(await _get('https://api.getbible.net/v2/$fb/$nr/$chapter.json'), alt);
      if (verses.isEmpty) rethrow;
      return _memory[key] = verses;
    }
    try {
      await file?.parent.create(recursive: true);
      await file?.writeAsString(body);
    } catch (_) {}
    return _memory[key] = verses;
  }

  /// HTTP client that connects via IPv4 first: api.getbible.net announces
  /// IPv6 addresses that often don't answer, and a hanging IPv6 connect made
  /// the key verse take minutes.
  static final http.Client _client = _makeClient();

  static http.Client _makeClient() {
    if (kIsWeb) return http.Client();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    c.connectionFactory = (uri, proxyHost, proxyPort) async {
      final host = proxyHost ?? uri.host;
      final port = proxyPort ?? uri.port;
      final found = await InternetAddress.lookup(host);
      final addr = found.firstWhere(
        (a) => a.type == InternetAddressType.IPv4,
        orElse: () => found.first,
      );
      if (proxyHost == null && uri.scheme == 'https') {
        return SecureSocket.startConnect(addr, port);
      }
      return Socket.startConnect(addr, port);
    };
    return IOClient(c);
  }

  static Future<String> _get(String url) async {
    final res = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw HttpException('Bibeltext ${res.statusCode}');
    return utf8.decode(res.bodyBytes);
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
