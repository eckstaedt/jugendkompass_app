import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/services/audio_service.dart';
import 'package:jugendkompass_app/presentation/screens/podcast/widgets/continue_listening_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final audio = AudioModel.fromJson({
    'id': 'a1',
    'url': 'https://example.com/a.mp3',
    'title': 'Berufen für ein heiliges Leben – ein sehr langer Titel zum Testen',
    'duration_seconds': 1420,
    'post': {'id': 'p1', 'title': 'x', 'edition_id': 'e1', 'categories': {'name': 'Glaube'}},
  });

  Widget app() => ProviderScope(
        child: MaterialApp(home: Scaffold(body: ListView(children: [ContinueListeningCard(audios: [audio])]))),
      );

  testWidgets('Weiterhören-Karte: versteckt ohne Verlauf', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AudioService.instance.lastAudioId.value = null;
    await tester.pumpWidget(app());
    expect(find.text('Zur Ausgabe'), findsNothing);
  });

  for (final w in [360.0, 393.0, 430.0]) {
    testWidgets('Weiterhören-Karte passt ohne Überlauf auf $w px', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(w * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      AudioService.instance.lastAudioId.value = 'a1';
      await tester.pumpWidget(app());
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Zur Ausgabe'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
