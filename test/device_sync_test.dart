import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/services/device_registration_service.dart';
import 'package:jugendkompass_app/data/repositories/edition_repository.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supabase is not initialised here: every call fails like offline.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final prefs = UserPreferencesService.instance;
  final service = DeviceRegistrationService.instance;
  const key = DeviceRegistrationService.pendingUnregisterKey;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await prefs.init();
  });

  test('a setting changed offline is remembered and stays until it was sent', () async {
    await prefs.setNotificationsEnabled(true);
    await service.updatePreferences(notificationHour: 9);
    expect(prefs.getBool('device_settings_unsynced'), isTrue);
    await service.syncPending();
    expect(prefs.getBool('device_settings_unsynced'), isTrue);
  });

  test('switching push off offline keeps the device id, once', () async {
    final id = service.deviceId;
    await service.unregister();
    await service.unregister();
    expect(prefs.getStringList(key), [id]);
    await service.syncPending();
    expect(prefs.getStringList(key), [id], reason: 'still offline');
  });

  test('switched on again: the device is not removed any more', () async {
    service.deviceId;
    await service.unregister();
    await prefs.setNotificationsEnabled(true);
    await service.syncPending();
    expect(prefs.getStringList(key), isEmpty);
  });

  test('edition audios follow the order of the articles', () {
    final rows = [
      {'id': 'c'},
      {'id': 'x'},
      {'id': 'a'},
      {'id': 'b'},
    ];
    expect(EditionRepository.sortByIds(rows, ['a', 'b', 'a', 'c']).map((r) => r['id']), ['a', 'b', 'c', 'x']);
  });
}
