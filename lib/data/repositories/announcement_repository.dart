import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jugendkompass_app/core/constants/supabase_constants.dart';
import 'package:jugendkompass_app/data/models/app_announcement_model.dart';
import 'package:jugendkompass_app/data/services/content_localizer.dart';
import 'package:jugendkompass_app/data/services/supabase_service.dart';

/// Loads the currently active in-app announcement and remembers which ones the
/// user has dismissed on this device.
class AnnouncementRepository {
  static const _dismissedKey = 'dismissed_announcements';

  /// Installed app version ("2.3.19"), cached.
  static Future<String>? _version;
  static Future<String> installedVersion() => _version ??= PackageInfo.fromPlatform()
      .then((info) => info.version)
      .catchError((Object _) => '0.0.0');

  @visibleForTesting
  static void resetVersionCache() => _version = null;

  /// Returns the announcement to show right now, or null.
  ///
  /// Title and message come in [language]: the automatic translation
  /// (entity_translations, type 'announcement') replaces the German text; a
  /// manual entry in the `translations` column still wins over it.
  /// Announcements with a minimum version this app does not reach are
  /// returned too (the overlay shows the update window), unless the admin
  /// switched the update window off.
  Future<AppAnnouncement?> fetchAnnouncementToShow(String language) async {
    try {
      final rows = await _load(language);
      final dismissed = await _dismissedIds();
      final version = await installedVersion();
      final now = DateTime.now();
      for (final row in rows) {
        final a = AppAnnouncement.fromJson(row);
        if (!a.isActiveAt(now)) continue;
        if (a.isOutdatedFor(version) && !a.outdatedEnabled) continue;
        if (a.showOnce && dismissed.contains(a.id)) continue;
        return a;
      }
    } catch (e) {
      // Never block the app because of an announcement.
      debugPrint('[Announcement] fetch failed: $e');
    }
    return null;
  }

  /// One announcement by id (tapped push), ignoring time window and
  /// "show once"; null if it is gone or switched off.
  Future<AppAnnouncement?> fetchById(String id, String language) async {
    try {
      final rows = await _load(language, id: id);
      return rows.isEmpty ? null : AppAnnouncement.fromJson(rows.first);
    } catch (e) {
      debugPrint('[Announcement] fetch $id failed: $e');
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _load(String language, {String? id}) async {
    final client = SupabaseService.instance.client;
    List<dynamic> response;
    try {
      response = await client.rpc(
        'get_app_announcements',
        params: id == null ? const {} : {'p_id': id},
      ) as List<dynamic>;
    } catch (e) {
      // Server without the function yet: read the table directly.
      debugPrint('[Announcement] rpc failed, reading table: $e');
      final nowIso = DateTime.now().toUtc().toIso8601String();
      var query = client
          .from(SupabaseConstants.appAnnouncementsTable)
          .select()
          .eq('is_active', true);
      if (id != null) {
        query = query.eq('id', id);
      } else {
        query = query.lte('starts_at', nowIso).gt('ends_at', nowIso);
      }
      response = await query.order('starts_at', ascending: false).limit(5);
    }
    final rows = response
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
    await ContentLocalizer.forClient(client).localizeEntityRows(
      rows,
      language,
      entityType: 'announcement',
      fields: const {
        'title': 'title',
        'message': 'message',
        'button_label': 'button_label',
        'outdated_title': 'outdated_title',
        'outdated_message': 'outdated_message',
      },
    );
    return rows;
  }

  Future<void> markDismissed(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_dismissedKey) ?? <String>[];
    if (!ids.contains(id)) {
      ids.add(id);
      // Keep the list small.
      if (ids.length > 50) ids.removeRange(0, ids.length - 50);
      await prefs.setStringList(_dismissedKey, ids);
    }
  }

  Future<Set<String>> _dismissedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_dismissedKey) ?? const <String>[]).toSet();
  }
}
