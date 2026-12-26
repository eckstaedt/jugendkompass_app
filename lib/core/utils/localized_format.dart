import 'package:intl/intl.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';

/// Dates and counts in the app language.
class LocalizedFormat {
  LocalizedFormat._();

  static String get _lang => AppTranslations.currentLanguage.locale.languageCode;

  static String _fill(String key, Map<String, String> params) => params.entries
      .fold(AppTranslations.t(key), (text, p) => text.replaceAll('{${p.key}}', p.value));

  /// "1.2k Aufrufe"
  static String views(int count) => _fill('views_count', {
        'count': count >= 1000000
            ? '${(count / 1000000).toStringAsFixed(1)}M'
            : count >= 1000
                ? '${(count / 1000).toStringAsFixed(1)}k'
                : '$count',
      });

  /// "5 MIN LESEZEIT"
  static String readingTime(int minutes) =>
      _fill('reading_minutes', {'minutes': minutes < 1 ? '< 1' : '$minutes'});

  /// "26. Dezember 2026"
  static String longDate(DateTime date) => DateFormat.yMMMMd(_lang).format(date.toLocal());

  /// "26. Dez. 2026"
  static String mediumDate(DateTime date) => DateFormat.yMMMd(_lang).format(date.toLocal());

  /// "26. Dezember 2026, 18:05"
  static String longDateTime(DateTime date) =>
      '${longDate(date)}, ${DateFormat.Hm(_lang).format(date.toLocal())}';

  /// "Heute, 18:05"
  static String chatTime(DateTime date) =>
      '${relativeDay(date)}, ${DateFormat.Hm(_lang).format(date.toLocal())}';

  /// "Heute", "Gestern", "vor 3 Tagen", older: the date.
  static String relativeDay(DateTime date, {DateTime? now}) {
    final d = date.toLocal(), n = now ?? DateTime.now();
    final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    if (days <= 0) return AppTranslations.t('today');
    if (days == 1) return AppTranslations.t('yesterday');
    // Russian has its own form for 2 to 4 days: show the date there.
    if (days < 7 && !(_lang == 'ru' && days < 5)) return _fill('days_ago', {'days': '$days'});
    return mediumDate(d);
  }
}
