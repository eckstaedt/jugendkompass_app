import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/models/impulse_model.dart';

void main() {
  final base = {
    'id': '1',
    'content_id': 'c1',
    'title': 'Impuls',
    'date': '2026-12-08',
    'impulse_text': '<p>Text</p>',
  };

  test('Impuls ohne Audio (alte Einträge)', () {
    final i = ImpulseModel.fromJson(base);
    expect(i.hasAudio, isFalse);
    expect(ImpulseModel.fromJson({...base, 'audio_url': '  '}).hasAudio, isFalse);
  });

  test('Impuls mit Audio', () {
    final i = ImpulseModel.fromJson({...base, 'audio_url': 'https://api.jugendkompass.com/x.mp3'});
    expect(i.hasAudio, isTrue);
    expect(i.toJson()['audio_url'], 'https://api.jugendkompass.com/x.mp3');
  });
}
