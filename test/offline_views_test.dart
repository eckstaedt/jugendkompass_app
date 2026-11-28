import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/presentation/widgets/common/offline_home_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final w in [360.0, 393.0]) {
    testWidgets('Offline-Karte der Startseite: Vers, Erneut versuchen, kein Überlauf ($w px)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(w * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var retried = 0;
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(home: Scaffold(body: ListView(children: [OfflineHomeCard(onRetry: () => retried++)]))),
      ));
      expect(find.text('Keine Verbindung'), findsOneWidget);
      expect(find.textContaining('Rufe mich an in der Not'), findsOneWidget);
      expect(find.text('Offline-Audios anhören'), findsNothing); // nichts gespeichert
      await tester.tap(find.text('Erneut versuchen'));
      expect(retried, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
