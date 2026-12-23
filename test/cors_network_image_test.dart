import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';

void main() {
  setUpAll(() => dotenv.testLoad(fileInput: 'SUPABASE_URL=https://api.jugendkompass.com\nSUPABASE_ANON_KEY=x'));
  // Detail screens (Kurznachricht, Impuls, Beitrag) pass width: double.infinity.
  // That used to throw while building (infinity.round()), which release builds
  // show as a grey box instead of the image.
  for (final (name, child) in [
    ('infinite width in a column', const Column(children: [
      CorsNetworkImage(imageUrl: 'https://example.org/a.jpg', width: double.infinity, height: 200),
    ])),
    ('infinite width inside a scroll view', const SingleChildScrollView(child: Column(children: [
      CorsNetworkImage(
          imageUrl: 'https://api.jugendkompass.com/storage/v1/object/public/impulses/a.jpg',
          width: double.infinity, height: 200),
    ]))),
    ('fixed width', const CorsNetworkImage(imageUrl: 'https://example.org/a.jpg', width: 120, height: 80)),
  ]) {
    testWidgets('builds without error: $name', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
      expect(tester.takeException(), isNull);
      expect(find.byType(CorsNetworkImage), findsOneWidget);
    });
  }
}
