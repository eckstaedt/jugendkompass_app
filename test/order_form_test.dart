import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/like_provider.dart';
import 'package:jugendkompass_app/presentation/screens/shop/subscription_form_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
  });

  testWidgets('order form checks fields that are scrolled away and shows the first error', (tester) async {
    tester.view.physicalSize = const Size(320, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: SubscriptionFormScreen())));
    await tester.pump();

    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    final button = find.byWidgetPredicate((w) => w is ButtonStyleButton);
    await tester.tap(button.last);
    await tester.pumpAndSettle();

    final form = tester.state<FormState>(find.byType(Form));
    expect(form.validateGranularly().length, greaterThanOrEqualTo(6), reason: 'all empty required fields');
    expect(scroll.position.pixels, lessThan(scroll.position.maxScrollExtent / 2), reason: 'jumped to the first error');
  });

  test('a failed like request is an error, not "0 likes"', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    const key = (id: 'x', type: 'post');
    c.listen(likeProvider(key), (_, _) {});
    await expectLater(c.read(likeProvider(key).future), throwsA(anything));
  });
}
