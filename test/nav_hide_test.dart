import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/presentation/navigation/bottom_nav_screen.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart';

void main() {
  testWidgets('navbar hides while a bottom sheet (e.g. feedback) is open', (t) async {
    final observer = FullPlayerRouteObserver();
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(
      navigatorObservers: [observer],
      home: Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      }),
    ));
    expect(observer.hideNavActive.value, isFalse);
    showModalBottomSheet<void>(context: ctx, builder: (_) => const SizedBox(height: 200));
    await t.pumpAndSettle();
    expect(observer.hideNavActive.value, isTrue);
    Navigator.of(ctx).pop();
    await t.pumpAndSettle();
    expect(observer.hideNavActive.value, isFalse);
  });

  test('navbar sits a little lower, but never on the Android buttons', () {
    expect(BottomNavScreen.navBottomMargin(34), 26); // iPhone with home indicator
    expect(BottomNavScreen.navBottomMargin(24), 16); // Android gestures
    expect(BottomNavScreen.navBottomMargin(0), 14); // iPhone with home button
    expect(BottomNavScreen.navBottomMargin(48), greaterThanOrEqualTo(48)); // three buttons
  });
}
