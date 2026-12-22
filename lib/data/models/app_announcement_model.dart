import 'package:jugendkompass_app/core/services/force_update_service.dart';

/// A remote-controlled, full-screen in-app announcement (table
/// `app_announcements`). Created/edited in the admin dashboard – no app update
/// needed.
///
/// Since 2.3.19 an announcement can lead somewhere ([actionType]/[actionId])
/// and can have a minimum app version: older versions then see the update
/// window ([outdatedTitle]/[outdatedMessage], or the app's default texts).
class AppAnnouncement {
  final String id;
  final String title;
  final String message;
  final String? imageUrl;
  final Map<String, dynamic> translations;
  final DateTime startsAt;
  final DateTime endsAt;
  final bool dismissible;
  final bool showOnce;

  /// none | bible_plan | post | video | edition | impulse | message | poll | url
  final String actionType;

  /// Record id for content actions, the link for `url`.
  final String? actionId;
  final String? buttonLabel;
  final String? minAppVersion;
  final bool outdatedEnabled;
  final String? outdatedTitle;
  final String? outdatedMessage;

  const AppAnnouncement({
    required this.id,
    required this.title,
    required this.message,
    required this.imageUrl,
    required this.translations,
    required this.startsAt,
    required this.endsAt,
    required this.dismissible,
    required this.showOnce,
    this.actionType = 'none',
    this.actionId,
    this.buttonLabel,
    this.minAppVersion,
    this.outdatedEnabled = true,
    this.outdatedTitle,
    this.outdatedMessage,
  });

  static String? _text(Object? v) {
    final s = (v as String?)?.trim();
    return s == null || s.isEmpty ? null : s;
  }

  factory AppAnnouncement.fromJson(Map<String, dynamic> json) {
    return AppAnnouncement(
      id: json['id'].toString(),
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
      imageUrl: _text(json['image_url']),
      translations: (json['translations'] as Map?)?.cast<String, dynamic>() ??
          const {},
      startsAt: DateTime.parse(json['starts_at'] as String),
      endsAt: DateTime.parse(json['ends_at'] as String),
      dismissible: json['dismissible'] as bool? ?? true,
      showOnce: json['show_once'] as bool? ?? true,
      actionType: _text(json['action_type']) ?? 'none',
      actionId: _text(json['action_id']),
      buttonLabel: _text(json['button_label']),
      minAppVersion: _text(json['min_app_version']),
      outdatedEnabled: json['outdated_enabled'] as bool? ?? true,
      outdatedTitle: _text(json['outdated_title']),
      outdatedMessage: _text(json['outdated_message']),
    );
  }

  bool isActiveAt(DateTime now) =>
      !now.isBefore(startsAt) && now.isBefore(endsAt);

  /// True when [installedVersion] (e.g. "2.3.19") is below [minAppVersion].
  bool isOutdatedFor(String installedVersion) {
    final min = minAppVersion;
    if (min == null) return false;
    return ForceUpdateService.compareVersions(installedVersion, min) < 0;
  }

  bool get hasAction => actionType != 'none' && actionType.isNotEmpty;

  String? _localizedOrNull(String field, String languageCode, String? fallback) {
    final entry = translations[languageCode];
    if (entry is Map) {
      final value = entry[field];
      if (value is String && value.trim().isNotEmpty) return value;
    }
    return fallback;
  }

  String _localized(String field, String languageCode, String fallback) =>
      _localizedOrNull(field, languageCode, fallback)!;

  String localizedTitle(String languageCode) =>
      _localized('title', languageCode, title);

  String localizedMessage(String languageCode) =>
      _localized('message', languageCode, message);

  String? localizedButtonLabel(String languageCode) =>
      _localizedOrNull('button_label', languageCode, buttonLabel);

  String? localizedOutdatedTitle(String languageCode) =>
      _localizedOrNull('outdated_title', languageCode, outdatedTitle);

  String? localizedOutdatedMessage(String languageCode) =>
      _localizedOrNull('outdated_message', languageCode, outdatedMessage);
}
