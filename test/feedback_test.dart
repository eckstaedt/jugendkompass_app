import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/repositories/feedback_repository.dart';
import 'package:jugendkompass_app/presentation/widgets/feedback/feedback_sheet.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';

class _FakeRepo extends FeedbackRepository {
  final calls = <Map<String, Object?>>[];
  bool fail = false;

  @override
  Future<void> submit({int? rating, String? message, String? contact, required FeedbackSource source}) async {
    if (fail) throw Exception('offline');
    calls.add({'rating': rating, 'message': message, 'contact': contact, 'source': source});
  }
}

void main() {
  Future<void> openSheet(WidgetTester tester, _FakeRepo repo) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFeedbackSheet(context, source: FeedbackSource.prompt, repository: repo),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  FilledButton sendButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Senden'));

  testWidgets('Senden erst mit Bewertung oder Text, schickt alle Angaben', (tester) async {
    final repo = _FakeRepo();
    await openSheet(tester, repo);

    expect(sendButton(tester).onPressed, isNull);

    await tester.tap(find.byTooltip('4'));
    await tester.pump();
    expect(sendButton(tester).onPressed, isNotNull);

    await tester.enterText(find.byType(TextField).first, '  Super App  ');
    await tester.enterText(find.byType(TextField).last, 'a@b.de');
    await tester.tap(find.text('Senden'));
    await tester.pumpAndSettle();

    expect(repo.calls, hasLength(1));
    expect(repo.calls.single['rating'], 4);
    expect(repo.calls.single['message'], '  Super App  ');
    expect(repo.calls.single['contact'], 'a@b.de');
    expect(repo.calls.single['source'], FeedbackSource.prompt);
    // Sheet ist zu, Dank wird angezeigt
    expect(AppToast.current.value?.message, 'Danke für dein Feedback!');
    await tester.pump(const Duration(seconds: 4)); // Meldung blendet sich aus
  });

  testWidgets('Fehler beim Senden: Sheet bleibt offen und zeigt Hinweis', (tester) async {
    final repo = _FakeRepo()..fail = true;
    await openSheet(tester, repo);
    await tester.enterText(find.byType(TextField).first, 'Hallo');
    await tester.pump();
    await tester.tap(find.text('Senden'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Senden hat nicht geklappt'), findsOneWidget);
    expect(find.text('Senden'), findsOneWidget);
  });
}
