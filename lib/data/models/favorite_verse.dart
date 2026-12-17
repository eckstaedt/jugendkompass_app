import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/localization/bible_books.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/services/bible_text_service.dart';

/// A favourite Bible verse, stored as [CollectionItem] of type `verse`
/// (so it also shows under "Gespeichert").
class FavoriteVerse {
  FavoriteVerse._();

  static String id(String book, int chapter, int verse) => '$book $chapter:$verse';

  static CollectionItem item(String book, int chapter, int verse, String text) => CollectionItem(
        id: id(book, chapter, verse),
        title: reference(book, chapter, verse),
        description: text,
        type: CollectionItemType.verse,
        savedAt: DateTime.now(),
        rawData: {
          'book': book,
          'chapter': chapter,
          'verse': verse,
          'translation': BibleTextService.current.label,
        },
      );

  /// "Johannes 3,16" (German) / "John 3:16".
  static String reference(String book, int chapter, int verse) {
    final sep = AppTranslations.currentLanguage == AppLanguage.de ? ',' : ':';
    return '${BibleBooks.localize(book)} $chapter$sep$verse';
  }

  static ({String book, int chapter, int verse})? parts(CollectionItem item) {
    final raw = item.rawData;
    if (raw == null || raw['book'] is! String) return null;
    return (
      book: raw['book'] as String,
      chapter: (raw['chapter'] as num).toInt(),
      verse: (raw['verse'] as num).toInt(),
    );
  }

  /// Reference in the current language (falls back to the stored title).
  static String label(CollectionItem item) {
    final p = parts(item);
    return p == null ? item.title : reference(p.book, p.chapter, p.verse);
  }
}
