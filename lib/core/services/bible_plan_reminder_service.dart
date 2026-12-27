import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:timezone/timezone.dart' as tz;

/// Daily reminder for the Bible reading plan as LOCAL notifications.
///
/// The next [_daysAhead] days are scheduled with that day's reading
/// ("Tag 3 von 24: Lukas 3"); today is skipped once it is read. Rescheduled
/// on app start, plan change, ticking off and settings change, so it needs no
/// server. Tapping opens the plan (payload `bible_plan|today`, handled by
/// FCMService → DeepLinkService).
class BiblePlanReminderService {
  BiblePlanReminderService._();
  static final BiblePlanReminderService instance = BiblePlanReminderService._();

  /// Notification ids 7100…7129 belong to the plan (kept by the legacy cleanup).
  static const int firstId = 7100;
  static const int _daysAhead = 30;
  static bool isPlanId(int id) => id >= firstId && id < firstId + _daysAhead;

  static const payload = 'bible_plan|today';

  static const _keyEnabled = 'bible_plan_notifications_enabled';
  static const _keyHour = 'bible_plan_notification_hour';
  static const _keyMinute = 'bible_plan_notification_minute';

  final _plugin = FlutterLocalNotificationsPlugin();
  UserPreferencesService get _prefs => UserPreferencesService.instance;

  bool get enabled => _prefs.getBool(_keyEnabled) ?? true;
  int get hour => _prefs.getInt(_keyHour) ?? 7;
  int get minute => _prefs.getInt(_keyMinute) ?? 0;

  Future<void> setEnabled(bool value) async {
    await _prefs.setBool(_keyEnabled, value);
    await reschedule();
  }

  Future<void> setTime(int hour, int minute) async {
    await _prefs.setInt(_keyHour, hour);
    await _prefs.setInt(_keyMinute, minute);
    await reschedule();
  }

  /// Asks for notification permission (iOS/Android 13+). true = allowed.
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
      }
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? false;
      }
    } catch (e) {
      debugPrint('[BiblePlanReminder] permission failed: $e');
    }
    return false;
  }

  /// The reminders to schedule from [now] (pure, for tests).
  static List<({int id, DateTime at, String title, String body})> plan({
    required BiblePlan plan,
    required int todayDay,
    required bool todayDone,
    required int hour,
    required int minute,
    required DateTime now,
  }) {
    final result = <({int id, DateTime at, String title, String body})>[];
    for (var i = 0; i < _daysAhead; i++) {
      final day = todayDay + i;
      if (day > plan.totalDays) break;
      if (i == 0 && todayDone) continue;
      final at = DateTime(now.year, now.month, now.day + i, hour, minute);
      if (!at.isAfter(now)) continue;
      final reading = plan.days[day - 1].chapters.map((c) => c.label).join(', ');
      result.add((
        id: firstId + i,
        at: at,
        title: plan.title,
        body: bpText('bp_push_body', {'day': day, 'total': plan.totalDays, 'reading': reading}),
      ));
    }
    return result;
  }

  Future<void> cancelAll() async {
    for (var i = 0; i < _daysAhead; i++) {
      await _plugin.cancel(firstId + i);
    }
  }

  /// Replaces all scheduled plan reminders with the current state.
  Future<void> reschedule() async {
    if (kIsWeb) return;
    try {
      await cancelAll();
      final service = BibleReadingPlanService.instance;
      final p = BiblePlanCatalog.byId(service.activePlanId());
      if (p == null || !enabled || service.isOver(p)) return;
      final today = service.todayDay(p);
      final items = plan(
        plan: p,
        todayDay: today,
        todayDone: BibleReadingPlanService.isDayDone(p, service.checked(p.id), today),
        hour: hour,
        minute: minute,
        now: DateTime.now(),
      );
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'bible_plan',
          'Bibelleseplan',
          channelDescription: 'Tägliche Erinnerung an deinen Bibelleseplan',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      );
      for (final r in items) {
        await _plugin.zonedSchedule(
          r.id,
          r.title,
          r.body,
          // Absolute instant (local wall time converted once) – no tz database needed.
          tz.TZDateTime.from(r.at.toUtc(), tz.UTC),
          details,
          payload: payload,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
      debugPrint('[BiblePlanReminder] scheduled ${items.length} reminders (${p.id})');
    } catch (e) {
      debugPrint('[BiblePlanReminder] scheduling failed: $e');
    }
  }
}
