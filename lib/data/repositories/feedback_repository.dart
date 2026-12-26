import 'package:uuid/uuid.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/data/models/feedback_thread.dart';
import 'package:flutter/foundation.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/device_registration_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Woher das Feedback kommt: Einstellungen oder das einmalige Popup.
enum FeedbackSource { settings, prompt }

/// Schreibt Feedback in `app_feedback`. Lesen kann die App nur die eigenen Feedbacks samt
/// Antworten, über Server-Funktionen und mit einem geheimen Schlüssel ([_key]), den nur
/// dieses Gerät kennt. „Daten löschen“ löscht auch den Schlüssel.
class FeedbackRepository {
  FeedbackRepository([SupabaseClient? client]) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

  static const _keyPref = 'feedback_client_key';

  /// Hat dieses Gerät schon Feedback gesendet oder die Liste geöffnet?
  bool get hasKey => UserPreferencesService.instance.getString(_keyPref) != null;

  Future<String> _key() async {
    final saved = UserPreferencesService.instance.getString(_keyPref);
    if (saved != null) return saved;
    final key = const Uuid().v4();
    await UserPreferencesService.instance.setString(_keyPref, key);
    return key;
  }

  /// Eigene Feedbacks mit Antworten, neueste zuerst.
  Future<List<FeedbackThread>> loadThreads() async {
    final dynamic data;
    try {
      data = await _supabase.rpc('get_my_feedback', params: {
        'p_key': await _key(),
        'p_device_id': DeviceRegistrationService.instance.deviceId,
      });
    } on PostgrestException catch (e) {
      // Server kennt die Funktion noch nicht (Migration fehlt): leere Liste statt Fehler.
      if (e.code == 'PGRST202' || e.code == '42883') return const [];
      rethrow;
    }
    return [
      for (final row in data as List? ?? const [])
        FeedbackThread.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  Future<void> sendMessage(String feedbackId, String text) async => _supabase.rpc(
        'send_feedback_message',
        params: {'p_key': await _key(), 'p_feedback_id': feedbackId, 'p_message': text.trim()},
      );

  Future<void> markSeen(String feedbackId) async => _supabase.rpc(
        'mark_feedback_seen',
        params: {'p_key': await _key(), 'p_feedback_id': feedbackId},
      );

  Future<void> submit({
    int? rating,
    String? message,
    String? contact,
    required FeedbackSource source,
  }) async {
    final text = message?.trim();
    final contactText = contact?.trim();

    String? appVersion;
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {}

    String? deviceId;
    try {
      deviceId = DeviceRegistrationService.instance.deviceId;
    } catch (_) {}

    final row = <String, dynamic>{
      'rating': rating,
      'message': (text == null || text.isEmpty) ? null : text,
      'contact': (contactText == null || contactText.isEmpty) ? null : contactText,
      'source': source.name,
      'device_id': deviceId,
      'platform': kIsWeb
          ? 'web'
          : defaultTargetPlatform == TargetPlatform.iOS
              ? 'ios'
              : defaultTargetPlatform == TargetPlatform.android
                  ? 'android'
                  : 'other',
      'app_version': appVersion,
      'language': AppTranslations.currentLanguage.locale.languageCode,
    };
    try {
      await _supabase.from('app_feedback').insert({...row, 'client_key': await _key()});
    } on PostgrestException catch (e) {
      // Server kennt die Spalte noch nicht: Feedback trotzdem annehmen.
      if (e.code != 'PGRST204' && e.code != '42703') rethrow;
      await _supabase.from('app_feedback').insert(row);
    }
  }
}
