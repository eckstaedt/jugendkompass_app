import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';

/// Registers and unregisters the device in Supabase for server-pushed
/// notifications.
///
/// The backend only stores the device_id. Push notifications are sent from
/// the server — NOT locally.
///
/// Supabase table: `device_tokens`
///   • id          (uuid, PK, auto)
///   • device_id   (text, unique)
///   • platform    (text – "ios" / "android" / "web")
///   • created_at  (timestamptz, default now())
///   • verse_notifications  (bool, default true)
///   • content_notifications (bool, default true)
///   • notification_hour (int, default 7)
///   • notification_minute (int, default 0)
class DeviceRegistrationService {
  static final DeviceRegistrationService _instance =
      DeviceRegistrationService._internal();
  static DeviceRegistrationService get instance => _instance;
  DeviceRegistrationService._internal();

  static const _table = 'device_tokens';

  /// Changes made offline: a full sync is still owed to the server …
  static const _dirtyKey = 'device_settings_unsynced';

  /// … and these device ids still have to be removed there (survives a reset,
  /// see AppResetService – otherwise the phone would keep getting pushes).
  static const pendingUnregisterKey = 'device_unregister_pending';

  /// Stores the push token (set by FCMService; the row may be new after a sync).
  Future<void> Function()? storeToken;

  AppLifecycleListener? _lifecycle;
  bool _syncing = false;

  /// Catches up on settings that could not be sent (offline): now and every
  /// time the app comes back to the foreground.
  void startSync() {
    _lifecycle ??= AppLifecycleListener(onResume: syncPending);
    unawaited(syncPending());
  }

  Future<void> _markDirty() => UserPreferencesService.instance.setBool(_dirtyKey, true);

  Future<void> syncPending() async {
    if (_syncing) return;
    _syncing = true;
    final prefs = UserPreferencesService.instance;
    try {
      for (final id in prefs.getStringList(pendingUnregisterKey)) {
        // Switched on again in the meantime: this device stays.
        if (!(id == prefs.getDeviceId() && prefs.getNotificationsEnabled())) await _unregister(id);
        await prefs.setStringList(pendingUnregisterKey,
            prefs.getStringList(pendingUnregisterKey).where((e) => e != id).toList());
      }
      if (prefs.getBool(_dirtyKey) != true) return;
      // First, so that a change made while sending marks it again.
      await prefs.setBool(_dirtyKey, false);
      if (!prefs.getNotificationsEnabled()) return;
      await register(
        verseNotifications: prefs.getVerseNotificationsEnabled(),
        contentNotifications: prefs.getNewContentNotificationsEnabled(),
        notificationHour: prefs.getNotificationHour(),
        notificationMinute: prefs.getNotificationMinute(),
        language: prefs.getLanguage(),
        timezone: prefs.getTimezone(),
      );
      await storeToken?.call();
    } catch (e) {
      debugPrint('[DeviceRegistration] sync error: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _unregister(String id) =>
      Supabase.instance.client.rpc('unregister_device', params: {'p_device_id': id});

  /// Returns the persisted device ID, generating a new UUID if none exists.
  String get deviceId {
    var id = UserPreferencesService.instance.getDeviceId();
    if (id == null) {
      id = const Uuid().v4();
      UserPreferencesService.instance.setDeviceId(id);
    }
    return id;
  }

  /// Determine the platform string.
  String get _platform {
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'ios';
    if (defaultTargetPlatform == TargetPlatform.android) return 'android';
    return 'web';
  }

  /// Register this device in Supabase so the server can push notifications.
  ///
  /// Uses upsert so calling it multiple times is safe.
  Future<void> register({
    bool verseNotifications = true,
    bool contentNotifications = true,
    int notificationHour = 7,
    int notificationMinute = 0,
    String? fcmToken,
    String? language,
    String? timezone,
  }) async {
    try {
      final supabase = Supabase.instance.client;
      final data = <String, dynamic>{
        'device_id': deviceId,
        'platform': _platform,
        'verse_notifications': verseNotifications,
        'content_notifications': contentNotifications,
        'notification_hour': notificationHour,
        'notification_minute': notificationMinute,
      };
      if (fcmToken != null) {
        data['fcm_token'] = fcmToken;
      }
      if (language != null) {
        data['language'] = language;
      }
      if (timezone != null) {
        data['timezone'] = timezone;
      }
      await supabase.from(_table).upsert(
        data,
        onConflict: 'device_id',
      );
      // For an existing row the upsert only refreshes token/language – write
      // the chosen settings explicitly.
      await _saveSettings({
        'verse_notifications': verseNotifications,
        'content_notifications': contentNotifications,
        'notification_hour': notificationHour,
        'notification_minute': notificationMinute,
        if (language != null) 'language': language,
        if (timezone != null) 'timezone': timezone,
        // The name was typed before the device was registered.
        'user_name': ?UserPreferencesService.instance.getUserName(),
      });
      debugPrint('[DeviceRegistration] registered: $deviceId');
    } catch (e) {
      debugPrint('[DeviceRegistration] register error: $e');
      await _markDirty();
    }
  }

  /// Writes settings of THIS device via a database function (the app may not
  /// update the table directly – see migration 20261111214000).
  Future<void> _saveSettings(Map<String, dynamic> settings) async {
    if (settings.isEmpty) return;
    await Supabase.instance.client.rpc('update_device_settings', params: {
      'p_device_id': deviceId,
      'p_settings': settings,
    });
  }

  /// Update the notification preferences for this device on the server.
  Future<void> updatePreferences({
    bool? verseNotifications,
    bool? contentNotifications,
    int? notificationHour,
    int? notificationMinute,
    String? language,
    String? timezone,
  }) async {
    try {
      final updates = <String, dynamic>{};
      if (verseNotifications != null) {
        updates['verse_notifications'] = verseNotifications;
      }
      if (contentNotifications != null) {
        updates['content_notifications'] = contentNotifications;
      }
      if (notificationHour != null) {
        updates['notification_hour'] = notificationHour;
      }
      if (notificationMinute != null) {
        updates['notification_minute'] = notificationMinute;
      }
      if (language != null) {
        updates['language'] = language;
      }
      if (timezone != null) {
        updates['timezone'] = timezone;
      }
      await _saveSettings(updates);
      debugPrint('[DeviceRegistration] updated prefs: $updates');
    } catch (e) {
      debugPrint('[DeviceRegistration] updatePreferences error: $e');
      await _markDirty();
    }
  }

  /// Update the language preference for this device.
  Future<void> updateLanguage(String language) async {
    try {
      await _saveSettings({'language': language});
      debugPrint('[DeviceRegistration] updated language: $language');
    } catch (e) {
      debugPrint('[DeviceRegistration] updateLanguage error: $e');
      await _markDirty();
    }
  }

  /// Update the display name for this device (used to personalize push
  /// notifications, e.g. the Bible reading plan reminders).
  Future<void> updateUserName(String userName) async {
    try {
      await _saveSettings({'user_name': userName});
      debugPrint('[DeviceRegistration] updated user_name: $userName');
    } catch (e) {
      debugPrint('[DeviceRegistration] updateUserName error: $e');
      await _markDirty();
    }
  }

  /// Marks whether the user has started the "Bibel in 365 Tagen" reading
  /// plan. Only devices with `bible_plan_started = true` are eligible for
  /// the daily reminder push (also gated by `bible_plan_notifications_enabled`).
  Future<void> updateBiblePlanStarted(bool started) async {
    try {
      await _saveSettings({'bible_plan_started': started});
      debugPrint('[DeviceRegistration] updated bible_plan_started: $started');
    } catch (e) {
      debugPrint('[DeviceRegistration] updateBiblePlanStarted error: $e');
    }
  }

  /// Update the "Bibelleseplan" push notification preference (on/off and/or
  /// preferred reminder hour), mirroring the Vers des Tages settings pattern.
  Future<void> updateBiblePlanNotifications({
    bool? enabled,
    int? hour,
  }) async {
    try {
      final updates = <String, dynamic>{};
      if (enabled != null) {
        updates['bible_plan_notifications_enabled'] = enabled;
      }
      if (hour != null) {
        updates['bible_plan_notification_hour'] = hour;
      }
      await _saveSettings(updates);
      debugPrint('[DeviceRegistration] updated bible plan notifications: $updates');
    } catch (e) {
      debugPrint('[DeviceRegistration] updateBiblePlanNotifications error: $e');
      await _markDirty();
    }
  }

  /// Unregister this device (when user disables ALL push notifications).
  Future<void> unregister() async {
    final id = deviceId;
    try {
      await _unregister(id);
      debugPrint('[DeviceRegistration] unregistered: $deviceId');
    } catch (e) {
      debugPrint('[DeviceRegistration] unregister error: $e');
      final prefs = UserPreferencesService.instance;
      final waiting = prefs.getStringList(pendingUnregisterKey);
      if (!waiting.contains(id)) await prefs.setStringList(pendingUnregisterKey, [...waiting, id]);
    }
  }
}
