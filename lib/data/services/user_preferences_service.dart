import 'package:shared_preferences/shared_preferences.dart';

class UserPreferencesService {
  static final UserPreferencesService _instance =
      UserPreferencesService._internal();
  static UserPreferencesService get instance => _instance;

  UserPreferencesService._internal();

  SharedPreferences? _preferences;

  // Keys
  static const String _keyUserName = 'user_name';
  static const String _keyOnboardingComplete = 'onboarding_complete';
  static const String _keyDarkMode = 'dark_mode';
  static const String _keyThemeMode = 'theme_mode';
  static const String _keyNotifications = 'notifications_enabled';
  static const String _keyNotificationHour = 'notification_hour';
  static const String _keyNotificationMinute = 'notification_minute';
  static const String _keyReadingPlan = 'reading_plan_progress';
  static const String _keyLanguage = 'language';
  static const String _keyLastContentCheck = 'last_content_check';
  static const String _keyVerseNotifications = 'verse_notifications_enabled';
  static const String _keyNewContentNotifications = 'new_content_notifications_enabled';
  static const String _keyBiblePlanNotifications = 'bible_plan_notifications_enabled';
  static const String _keyBiblePlanNotificationHour = 'bible_plan_notification_hour';
  static const String _keyDeviceId = 'device_id';
  static const String _keyHasChosenTheme = 'has_chosen_theme';
  static const String _keyTimezone = 'timezone';

  /// Initialize SharedPreferences
  Future<void> init() async {
    _preferences = await SharedPreferences.getInstance();
  }

  SharedPreferences get _prefs {
    if (_preferences == null) {
      throw Exception(
        'UserPreferencesService not initialized. Call init() first.',
      );
    }
    return _preferences!;
  }

  // User Name
  String? getUserName() {
    return _prefs.getString(_keyUserName);
  }

  Future<void> setUserName(String name) async {
    await _prefs.setString(_keyUserName, name);
  }

  // Onboarding
  bool hasCompletedOnboarding() {
    return _prefs.getBool(_keyOnboardingComplete) ?? false;
  }

  Future<void> setOnboardingComplete() async {
    await _prefs.setBool(_keyOnboardingComplete, true);
  }

  // Dark Mode
  bool getDarkMode() {
    return _prefs.getBool(_keyDarkMode) ?? false;
  }

  Future<void> setDarkMode(bool enabled) async {
    await _prefs.setBool(_keyDarkMode, enabled);
  }

  // Theme Mode (light / dark / system)
  String getThemeMode() {
    return _prefs.getString(_keyThemeMode) ?? 'system';
  }

  Future<void> setThemeModeString(String mode) async {
    await _prefs.setString(_keyThemeMode, mode);
    // keep legacy bool in sync
    if (mode == 'dark') {
      await _prefs.setBool(_keyDarkMode, true);
    } else if (mode == 'light') {
      await _prefs.setBool(_keyDarkMode, false);
    }
  }

  // Has chosen theme (so the first-launch dialog is only shown once)
  bool getHasChosenTheme() {
    return _prefs.getBool(_keyHasChosenTheme) ?? false;
  }

  Future<void> setHasChosenTheme() async {
    await _prefs.setBool(_keyHasChosenTheme, true);
  }

  // Timezone (IANA id, e.g. 'Europe/Berlin')
  String getTimezone() {
    return _prefs.getString(_keyTimezone) ?? 'Europe/Berlin';
  }

  Future<void> setTimezone(String timezoneId) async {
    await _prefs.setString(_keyTimezone, timezoneId);
  }

  // Language
  String getLanguage() {
    return _prefs.getString(_keyLanguage) ?? 'de';
  }

  Future<void> setLanguage(String languageCode) async {
    await _prefs.setString(_keyLanguage, languageCode);
  }

  // Notifications
  bool getNotificationsEnabled() {
    return _prefs.getBool(_keyNotifications) ?? false;
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    await _prefs.setBool(_keyNotifications, enabled);
  }

  // Notification Time
  int getNotificationHour() {
    return _prefs.getInt(_keyNotificationHour) ?? 7; // Default 07:00
  }

  int getNotificationMinute() {
    return _prefs.getInt(_keyNotificationMinute) ?? 0;
  }

  Future<void> setNotificationTime(int hour, int minute) async {
    await _prefs.setInt(_keyNotificationHour, hour);
    await _prefs.setInt(_keyNotificationMinute, minute);
  }

  // Reading Plan Progress
  String? getReadingPlanProgress() {
    return _prefs.getString(_keyReadingPlan);
  }

  Future<void> saveReadingPlanProgress(String jsonData) async {
    await _prefs.setString(_keyReadingPlan, jsonData);
  }

  Future<void> clearReadingPlanProgress() async {
    await _prefs.remove(_keyReadingPlan);
  }

  // Last content check timestamp (ISO 8601)
  // Used by ContentPushService to detect new content since last poll.
  String? getLastContentCheck() {
    return _prefs.getString(_keyLastContentCheck);
  }

  Future<void> setLastContentCheck(String isoTimestamp) async {
    await _prefs.setString(_keyLastContentCheck, isoTimestamp);
  }

  // Verse Notifications (sub-toggle)
  bool getVerseNotificationsEnabled() {
    return _prefs.getBool(_keyVerseNotifications) ?? true;
  }

  Future<void> setVerseNotificationsEnabled(bool enabled) async {
    await _prefs.setBool(_keyVerseNotifications, enabled);
  }

  // New Content Notifications (sub-toggle)
  bool getNewContentNotificationsEnabled() {
    return _prefs.getBool(_keyNewContentNotifications) ?? true;
  }

  Future<void> setNewContentNotificationsEnabled(bool enabled) async {
    await _prefs.setBool(_keyNewContentNotifications, enabled);
  }

  // Bibelleseplan Notifications (sub-toggle)
  bool getBiblePlanNotificationsEnabled() {
    return _prefs.getBool(_keyBiblePlanNotifications) ?? true;
  }

  Future<void> setBiblePlanNotificationsEnabled(bool enabled) async {
    await _prefs.setBool(_keyBiblePlanNotifications, enabled);
  }

  // Bibelleseplan Notification Hour (default 06:00)
  int getBiblePlanNotificationHour() {
    return _prefs.getInt(_keyBiblePlanNotificationHour) ?? 6;
  }

  Future<void> setBiblePlanNotificationHour(int hour) async {
    await _prefs.setInt(_keyBiblePlanNotificationHour, hour);
  }

  // Device ID (for push notification registration)
  String? getDeviceId() {
    return _prefs.getString(_keyDeviceId);
  }

  Future<void> setDeviceId(String deviceId) async {
    await _prefs.setString(_keyDeviceId, deviceId);
  }

  // Generic getters for custom keys (for services like analytics)
  bool? getBool(String key) {
    return _prefs.getBool(key);
  }

  Future<void> setBool(String key, bool value) async {
    await _prefs.setBool(key, value);
  }

  String? getString(String key) {
    return _prefs.getString(key);
  }

  int? getInt(String key) => _prefs.getInt(key);

  Future<void> setInt(String key, int value) async {
    await _prefs.setInt(key, value);
  }

  Future<void> setString(String key, String value) async {
    await _prefs.setString(key, value);
  }

  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }

  // Clear all data
  List<String> getStringList(String key) => _prefs.getStringList(key) ?? const [];
  Future<void> setStringList(String key, List<String> value) async {
    await _prefs.setStringList(key, value);
  }

  Future<void> clearAll() async {
    await _prefs.clear();
  }
}
