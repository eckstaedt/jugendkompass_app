import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../../data/models/profile_model.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/services/user_preferences_service.dart';
import '../../core/services/device_registration_service.dart';
import '../../core/services/fcm_service.dart';
import '../../core/services/phone_settings.dart';
import 'supabase_provider.dart';

/// Profile repository provider
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final supabase = ref.watch(supabaseProvider);
  return ProfileRepository(supabase);
});

/// Current user profile provider
final currentUserProfileProvider = FutureProvider<ProfileModel?>((ref) async {
  final repository = ref.watch(profileRepositoryProvider);
  final userId = Supabase.instance.client.auth.currentUser?.id;

  if (userId == null) return null;

  return repository.getProfile(userId);
});

/// User name provider (from local storage)
final userNameProvider = StateNotifierProvider<UserNameNotifier, String?>((ref) {
  return UserNameNotifier();
});

/// The only place that changes the name: screen, storage and server together.
class UserNameNotifier extends StateNotifier<String?> {
  UserNameNotifier() : super(_stored());

  static const minLength = 2;
  static bool isValid(String name) => name.trim().length >= minLength;

  static String? _stored() {
    final name = UserPreferencesService.instance.getUserName()?.trim() ?? '';
    return name.isEmpty ? null : name;
  }

  Future<void> update(String name) async {
    state = name.trim();
    await UserPreferencesService.instance.setUserName(name.trim());
    unawaited(DeviceRegistrationService.instance.updateUserName(name.trim()));
  }
}

/// Notifications enabled provider
final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, bool>((ref) {
  return NotificationsNotifier();
});

class NotificationsNotifier extends StateNotifier<bool> {
  late final AppLifecycleListener _lifecycle;

  /// The user went to the phone settings to allow notifications.
  bool _waitingForPermission = false;

  NotificationsNotifier() : super(false) {
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    _loadNotificationSettings();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back from the phone settings: switch on what the user wanted, and never
  /// show "on" when the phone blocks notifications.
  Future<void> _onResume() async {
    if (_waitingForPermission) {
      _waitingForPermission = false;
      if (await _checkPermissionStatus()) {
        if (mounted) await update(true);
        return;
      }
    }
    await _loadNotificationSettings();
  }

  /// Opens this app's page in the phone settings.
  Future<void> openPhoneSettings() async {
    _waitingForPermission = true;
    await PhoneSettings.openNotifications();
  }

  Future<void> _loadNotificationSettings() async {
    // Check actual system permission, not just local preference
    final hasPermission = await _checkPermissionStatus();
    final localEnabled = UserPreferencesService.instance.getNotificationsEnabled();

    if (!mounted) return;
    // State is true only if both permission is granted AND user enabled it
    state = hasPermission && localEnabled;
  }

  Future<bool> _checkPermissionStatus() async {
    try {
      final settings = await FirebaseMessaging.instance.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
             settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      return false;
    }
  }

  /// False when the phone does not allow notifications for this app.
  Future<bool> update(bool enabled) async {
    debugPrint('[NotificationsNotifier] update called with enabled: $enabled');

    if (enabled) {
      // Request permission when enabling
      try {
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        );

        final granted = settings.authorizationStatus == AuthorizationStatus.authorized ||
                       settings.authorizationStatus == AuthorizationStatus.provisional;

        debugPrint('[NotificationsNotifier] Permission granted: $granted');

        if (!granted) {
          // Permission denied, keep state as false
          state = false;
          return false;
        }

        // Before the token is stored: it is only sent while this is on.
        await UserPreferencesService.instance.setNotificationsEnabled(true);

        // Permission granted, initialize FCM if needed
        try {
          await FCMService().init();
        } catch (e) {
          debugPrint('[NotificationsNotifier] FCMService init error (ignored): $e');
          // Don't return - continue even if FCM init fails
        }

      } catch (e) {
        // Permission request failed
        debugPrint('[NotificationsNotifier] Permission request failed: $e');
        state = false;
        return true;
      }
    }

    state = enabled;
    debugPrint('[NotificationsNotifier] State set to: $enabled');
    await UserPreferencesService.instance.setNotificationsEnabled(enabled);

    try {
      if (!enabled) {
        // Unregister device from server (stops all server notifications)
        await DeviceRegistrationService.instance.unregister();
      } else {
        // Re-register on server with current settings
        final prefs = UserPreferencesService.instance;
        await DeviceRegistrationService.instance.register(
          verseNotifications: prefs.getVerseNotificationsEnabled(),
          contentNotifications: prefs.getNewContentNotificationsEnabled(),
          notificationHour: prefs.getNotificationHour(),
          notificationMinute: prefs.getNotificationMinute(),
          timezone: prefs.getTimezone(),
          language: prefs.getLanguage(),
        );
        // Switching off deleted this device on the server incl. its token.
        unawaited(FCMService().storeTokenAgain());
      }
    } catch (e) {
      debugPrint('[NotificationsNotifier] Server registration error: $e');
      // Silently handle errors — the toggle state is already saved
    }
    return true;
  }
}

/// Provider for the notification time (hour, minute).
final notificationTimeProvider =
    StateNotifierProvider<NotificationTimeNotifier, ({int hour, int minute})>(
        (ref) {
  return NotificationTimeNotifier();
});

class NotificationTimeNotifier
    extends StateNotifier<({int hour, int minute})> {
  NotificationTimeNotifier()
      : super((
          hour: UserPreferencesService.instance.getNotificationHour(),
          minute: UserPreferencesService.instance.getNotificationMinute(),
        ));

  Future<void> update(int hour, int minute) async {
    state = (hour: hour, minute: minute);
    await UserPreferencesService.instance.setNotificationTime(hour, minute);
    // Always: the server must know it when the verse is switched on again.
    await DeviceRegistrationService.instance.updatePreferences(
      notificationHour: hour,
      notificationMinute: minute,
    );
  }
}

/// Verse notifications sub-toggle (only effective when main notifications are on)
final verseNotificationsProvider =
    StateNotifierProvider<VerseNotificationsNotifier, bool>((ref) {
  return VerseNotificationsNotifier();
});

class VerseNotificationsNotifier extends StateNotifier<bool> {
  VerseNotificationsNotifier() : super(true) {
    _load();
  }

  void _load() {
    state = UserPreferencesService.instance.getVerseNotificationsEnabled();
  }

  Future<void> update(bool enabled) async {
    state = enabled;
    await UserPreferencesService.instance.setVerseNotificationsEnabled(enabled);
    // Sync to server
    await DeviceRegistrationService.instance.updatePreferences(
      verseNotifications: enabled,
    );
  }
}

/// New content notifications sub-toggle
final newContentNotificationsProvider =
    StateNotifierProvider<NewContentNotificationsNotifier, bool>((ref) {
  return NewContentNotificationsNotifier();
});

class NewContentNotificationsNotifier extends StateNotifier<bool> {
  NewContentNotificationsNotifier() : super(true) {
    _load();
  }

  void _load() {
    state =
        UserPreferencesService.instance.getNewContentNotificationsEnabled();
  }

  Future<void> update(bool enabled) async {
    state = enabled;
    await UserPreferencesService.instance
        .setNewContentNotificationsEnabled(enabled);
    // Keep server in sync for content notifications
    await DeviceRegistrationService.instance
        .updatePreferences(contentNotifications: enabled);
  }
}

/// Bibelleseplan notifications sub-toggle (only effective when main
/// notifications are on). Mirrors [verseNotificationsProvider].
final biblePlanNotificationsProvider =
    StateNotifierProvider<BiblePlanNotificationsNotifier, bool>((ref) {
  return BiblePlanNotificationsNotifier();
});

class BiblePlanNotificationsNotifier extends StateNotifier<bool> {
  BiblePlanNotificationsNotifier() : super(true) {
    _load();
  }

  void _load() {
    state = UserPreferencesService.instance.getBiblePlanNotificationsEnabled();
  }

  Future<void> update(bool enabled) async {
    state = enabled;
    await UserPreferencesService.instance
        .setBiblePlanNotificationsEnabled(enabled);
    // Sync to server
    await DeviceRegistrationService.instance
        .updateBiblePlanNotifications(enabled: enabled);
  }
}

/// Preferred hour (0-23) for the daily Bibelleseplan reminder push.
final biblePlanNotificationHourProvider =
    StateNotifierProvider<BiblePlanNotificationHourNotifier, int>((ref) {
  return BiblePlanNotificationHourNotifier();
});

class BiblePlanNotificationHourNotifier extends StateNotifier<int> {
  BiblePlanNotificationHourNotifier()
      : super(UserPreferencesService.instance.getBiblePlanNotificationHour());

  Future<void> update(int hour) async {
    state = hour;
    await UserPreferencesService.instance.setBiblePlanNotificationHour(hour);
    final prefs = UserPreferencesService.instance;
    if (prefs.getBiblePlanNotificationsEnabled() && prefs.getNotificationsEnabled()) {
      await DeviceRegistrationService.instance
          .updateBiblePlanNotifications(hour: hour);
    }
  }
}

/// Timezone provider (IANA timezone id, e.g. 'Europe/Berlin')
final timezoneProvider =
    StateNotifierProvider<TimezoneNotifier, String>((ref) {
  return TimezoneNotifier();
});

class TimezoneNotifier extends StateNotifier<String> {
  TimezoneNotifier() : super('Europe/Berlin') {
    _load();
  }

  void _load() {
    state = UserPreferencesService.instance.getTimezone();
  }

  Future<void> update(String timezoneId) async {
    state = timezoneId;
    await UserPreferencesService.instance.setTimezone(timezoneId);
    // Always: the server must know it when the verse is switched on again.
    await DeviceRegistrationService.instance.updatePreferences(timezone: timezoneId);
  }
}
