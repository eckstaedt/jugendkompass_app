import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';

void main() {
  final verse = VerseModel.fromJson({
    'id': '1',
    'verse': 'Dann wird dein Licht hervorbrechen',
    'reference': 'Jesaja 58,8',
    'date': '2026-11-20',
    'image_url': 'https://x/de.jpg',
    'image_urls': {'en': 'https://x/en.jpg', 'ru': 'https://x/ru.jpg', 'pl': ''},
  });

  test('German uses the German image', () {
    expect(verse.imageUrlFor('de'), 'https://x/de.jpg');
  });

  test('other languages use their translated image', () {
    expect(verse.imageUrlFor('en'), 'https://x/en.jpg');
    expect(verse.imageUrlFor('ru'), 'https://x/ru.jpg');
  });

  test('never falls back to the German image for another language', () {
    expect(verse.imageUrlFor('pl'), isNull);
    expect(verse.imageUrlFor('es'), isNull);
  });

  test('copyWith keeps the translated images', () {
    final localized = verse.copyWith(verse: 'Then your light will break forth');
    expect(localized.imageUrlFor('en'), 'https://x/en.jpg');
  });

  test('missing image_urls column is fine', () {
    final old = VerseModel.fromJson({'id': '2', 'verse': 'v', 'reference': 'r', 'date': '2026-11-20'});
    expect(old.imageUrls, isEmpty);
    expect(old.imageUrlFor('en'), isNull);
  });
}
