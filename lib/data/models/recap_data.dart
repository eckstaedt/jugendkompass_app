import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';

enum RecapTime { morning, day, evening, night }

enum RecapType { reader, listener, viewer, explorer }

/// The year of one user, computed on the device from the read history. Nothing
/// of it is sent anywhere. The history exists since about May 2026 and holds
/// each content once, with the time it was opened first.
class RecapData {
  RecapData._({
    required this.items,
    required this.counts,
    required this.perMonth,
    required this.activeDays,
    required this.streak,
    required this.time,
    required this.type,
    required this.verses,
  });

  static const year = 2026;

  /// The card on the home screen disappears for everyone after this day.
  static final lastDay = DateTime(2027, 1, 31);

  static bool visibleOn(DateTime day) => !day.isAfter(lastDay);

  /// Everything opened in [year], oldest first.
  final List<ReadHistoryItem> items;
  final Map<ReadContentType, int> counts;

  /// Index 0 = January.
  final List<int> perMonth;
  final int activeDays;

  /// Most days in a row.
  final int streak;
  final RecapTime time;
  final RecapType type;
  final List<({String text, String reference})> verses;

  int get total => items.length;
  ReadHistoryItem? get first => items.firstOrNull;

  /// Month (1–12) of the first entry.
  int get sinceMonth => first?.readAt.toLocal().month ?? 1;

  int get topMonth {
    var best = 0;
    for (var i = 1; i < 12; i++) {
      if (perMonth[i] >= perMonth[best]) best = i; // equal: the later one
    }
    return best + 1;
  }

  /// Enough for statistics; below that they would only be embarrassing.
  bool get rich => total >= 5 && activeDays >= 2;

  static RecapTime timeOf(DateTime t) => switch (t.toLocal().hour) {
        >= 5 && < 11 => RecapTime.morning,
        >= 11 && < 17 => RecapTime.day,
        >= 17 && < 22 => RecapTime.evening,
        _ => RecapTime.night,
      };

  factory RecapData.from({
    required List<ReadHistoryItem> history,
    List<VerseModel> favoriteVerses = const [],
    List<CollectionItem> collection = const [],
  }) {
    final items = history.where((i) => i.readAt.toLocal().year == year).toList()
      ..sort((a, b) => a.readAt.compareTo(b.readAt));

    final counts = <ReadContentType, int>{};
    final times = {for (final t in RecapTime.values) t: 0};
    final perMonth = List.filled(12, 0);
    final days = <int>{};
    for (final i in items) {
      final at = i.readAt.toLocal();
      counts[i.type] = (counts[i.type] ?? 0) + 1;
      times[timeOf(at)] = times[timeOf(at)]! + 1;
      perMonth[at.month - 1]++;
      // UTC: local days are 23 or 25 hours long at the clock change.
      days.add(DateTime.utc(at.year, at.month, at.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay);
    }

    var streak = 0;
    for (final d in days) {
      if (days.contains(d - 1)) continue;
      var length = 1;
      while (days.contains(d + length)) {
        length++;
      }
      if (length > streak) streak = length;
    }

    final verses = <String, ({String text, String reference})>{};
    void addVerse(String text, String reference) {
      if (text.trim().isEmpty || reference.trim().isEmpty) return;
      verses[reference.trim()] = (text: text.trim(), reference: reference.trim());
    }

    for (final c in collection) {
      if (c.type == CollectionItemType.verse && c.savedAt.toLocal().year == year) {
        addVerse(c.description ?? '', c.title);
      }
    }
    for (final v in favoriteVerses) {
      if (v.date.year == year) addVerse(v.verse, v.reference);
    }

    return RecapData._(
      items: items,
      counts: counts,
      perMonth: perMonth,
      activeDays: days.length,
      streak: streak,
      time: times.entries.reduce((a, b) => b.value > a.value ? b : a).key,
      type: _typeOf(counts),
      verses: verses.values.toList().reversed.take(8).toList(),
    );
  }

  static RecapType _typeOf(Map<ReadContentType, int> counts) {
    int n(ReadContentType t) => counts[t] ?? 0;
    final shares = {
      RecapType.reader: n(ReadContentType.post) + n(ReadContentType.impulse) + n(ReadContentType.message),
      RecapType.listener: n(ReadContentType.audio),
      RecapType.viewer: n(ReadContentType.video),
    };
    final sum = shares.values.fold(0, (a, b) => a + b);
    final top = shares.entries.reduce((a, b) => b.value > a.value ? b : a);
    return sum == 0 || top.value * 2 < sum ? RecapType.explorer : top.key;
  }
}
