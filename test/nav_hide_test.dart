import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
