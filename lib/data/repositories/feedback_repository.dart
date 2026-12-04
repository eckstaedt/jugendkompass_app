import 'package:flutter/foundation.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/device_registration_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Woher das Feedback kommt: Einstellungen oder das einmalige Popup.
enum FeedbackSource { settings, prompt }

/// Schreibt Feedback in `app_feedback` (die App darf nur einfügen, lesen nur Admins).
class FeedbackRepository {
  FeedbackRepository([SupabaseClient? client]) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _supabase => _client ?? Supabase.instance.client;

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

    await _supabase.from('app_feedback').insert({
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
    });
  }
}
