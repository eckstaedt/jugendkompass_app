import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/domain/providers/feedback_card_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<bool> dueAt(DateTime now) async {
    final n = FeedbackCardNotifier(clock: () => now);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final v = n.state;
    n.dispose();
    return v;
  }

  group('Feedback-Karte alle 4 Wochen', () {
    final t0 = DateTime(2026, 12, 4, 12);

    test('ohne Eintrag sichtbar', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await dueAt(t0), isTrue);
    });

    test('nach Wegklicken 4 Wochen weg, danach wieder da', () async {
      SharedPreferences.setMockInitialValues({});
      final n = FeedbackCardNotifier(clock: () => t0);
      await n.snooze();
      expect(n.state, isFalse);
      n.dispose();

      expect(await dueAt(t0.add(const Duration(days: 27, hours: 23))), isFalse);
      expect(await dueAt(t0.add(const Duration(days: 28))), isTrue);
    });
  });

  group('Meldungen', () {
    testWidgets('normal grün, rot = Fehler, Aktion bleibt erhalten', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        return TextButton(
          onPressed: () => SnackBarUtils.show(c, 'Entfernt',
              action: SnackBarAction(label: 'Rückgängig', onPressed: () {})),
          child: const Text('x'),
        );
      })));
      final ctx = tester.element(find.text('x'));

      SnackBarUtils.showSuccess(ctx, 'Gespeichert');
      expect(AppToast.current.value?.kind, AppToastKind.success);

      SnackBarUtils.show(ctx, 'Fehler', backgroundColor: Colors.red);
      expect(AppToast.current.value?.kind, AppToastKind.error);

      SnackBarUtils.show(ctx, 'Hinzugefügt', backgroundColor: Colors.green);
      expect(AppToast.current.value?.kind, AppToastKind.success);

      await tester.tap(find.text('x'));
      expect(AppToast.current.value?.actionLabel, 'Rückgängig');

      await tester.pump(const Duration(seconds: 5));
      expect(AppToast.current.value, isNull);
    });
  });
}
