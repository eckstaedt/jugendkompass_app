import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/services/app_reset_service.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';
import 'package:jugendkompass_app/data/services/read_history_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/profile_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/domain/providers/theme_provider.dart';
import 'package:jugendkompass_app/presentation/screens/onboarding/onboarding_screen.dart';
import 'package:jugendkompass_app/presentation/screens/profile/profile_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('reset forgets everything, stored and in memory; a new name shows at once', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({
      'user_name': 'Anna',
      'onboarding_complete': true,
      'language': 'ru',
      'theme_mode': 'dark',
      'timezone': 'Europe/Moscow',
      'notifications_enabled': true,
      'device_id': '12345678-abcd',
      'last_audio_id': 'a1',
      'some_future_key': 'x',
      'analytics_install_tracked': true,
      'collection_items': <String>[
        '{"id":"v1","type":"verse","title":"t","saved_at":"2026-01-01T00:00:00.000"}',
      ],
    });
    await UserPreferencesService.instance.init();
    final c = ProviderContainer();
    addTearDown(c.dispose);

    const own = CustomBiblePlan(id: 'custom_1', name: 'Meiner', parts: [CustomPlanPart('Rut', 1, 4)]);
    final plan = c.read(biblePlanProvider.notifier);
    await plan.saveCustom(own);
    await plan.activate('custom_1');
    await plan.toggle(1, 0);
    await ReadHistoryService.instance.init();
    await ReadHistoryService.instance.markAsRead('p1', ReadContentType.post);
    c.read(readHistoryProvider);
    c.read(collectionProvider);
    expect(c.read(userNameProvider), 'Anna');
    expect(c.read(themeModeProvider), ThemeMode.dark);
    expect(c.read(biblePlanProvider).plan, isNotNull);
    expect(c.read(biblePlanProvider).checked, isNotEmpty);

    await AppResetService.reset(c);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().difference({'device_id'}),
        {
      'language', 'notifications_enabled', 'analytics_install_tracked',
      // Offline here: the old device still has to be signed off on the server.
      'device_unregister_pending',
    });
    expect(prefs.getString('language'), 'ru');
    expect(prefs.getBool('notifications_enabled'), isFalse);
    expect(prefs.getString('device_id'), isNot('12345678-abcd'));

    expect(c.read(userNameProvider), isNull);
    expect(c.read(themeModeProvider), ThemeMode.system);
    expect(c.read(timezoneProvider), 'Europe/Berlin');
    expect(c.read(biblePlanProvider).plan, isNull);
    expect(BibleReadingPlanService.instance.startDate('custom_1'), isNull);
    expect(CustomBiblePlanService.instance.byId('custom_1'), isNull);
    expect(ReadHistoryService.instance.isRead('p1', ReadContentType.post), isFalse);
    c.read(collectionProvider);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(collectionProvider), isEmpty);

    // What the start screen does with the typed name.
    await c.read(userNameProvider.notifier).update(' Ben ');
    expect(c.read(userNameProvider), 'Ben');
    expect(UserPreferencesService.instance.getUserName(), 'Ben');
  });

  testWidgets('changing the name in the settings', (tester) async {
    SharedPreferences.setMockInitialValues({'device_id': '12345678-x'});
    await UserPreferencesService.instance.init();
    PackageInfo.setMockInitialValues(
        appName: 'a', packageName: 'b', version: '1', buildNumber: '1', buildSignature: '');
    tester.view.physicalSize = const Size(1170, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: ProfileScreen())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name'));
    await tester.pumpAndSettle();
    // Too short: the button does nothing instead of closing.
    await tester.enterText(find.byType(TextField), 'P');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Philipp');
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Philipp'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('reset from the settings leads to an empty start screen', (tester) async {
    SharedPreferences.setMockInitialValues({'device_id': '12345678-x', 'user_name': 'Anna'});
    await UserPreferencesService.instance.init();
    PackageInfo.setMockInitialValues(
        appName: 'a', packageName: 'b', version: '1', buildNumber: '1', buildSignature: '');
    tester.view.physicalSize = const Size(1170, 4800);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: ProfileScreen())));
    await tester.pumpAndSettle();
    expect(find.text('Anna'), findsOneWidget);
    await tester.tap(find.text('Daten löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(ProfileScreen), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(UserPreferencesService.instance.getUserName(), isNull);
    expect(tester.takeException(), isNull);
  });
}
