import 'package:jugendkompass_app/data/services/year_stats_service.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/core/services/device_registration_service.dart';
import 'package:jugendkompass_app/data/services/audio_service.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/data/services/read_history_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/favorite_verses_provider.dart';
import 'package:jugendkompass_app/domain/providers/favorites_provider.dart';
import 'package:jugendkompass_app/domain/providers/feedback_card_provider.dart';
import 'package:jugendkompass_app/domain/providers/podcast_provider.dart';
import 'package:jugendkompass_app/domain/providers/profile_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/domain/providers/story_provider.dart';
import 'package:jugendkompass_app/domain/providers/theme_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// "Daten löschen": puts the app back to how it was after installing.
///
/// Everything the app remembers lives in three places, and all three have to
/// go: SharedPreferences (cleared as a whole, so new keys are covered), files
/// (offline audios and articles) and what services/providers keep in memory. A new provider
/// or service that caches user data must be added to [_forgetInMemory].
///
/// Kept on purpose: the app language (the start screen has no language choice)
/// and the "install counted" flag (a reset is not a new install).
class AppResetService {
  AppResetService._();

  static const _keepInstallFlag = 'analytics_install_tracked';

  static Future<void> reset(ProviderContainer container) async {
    final prefs = UserPreferencesService.instance;
    final language = prefs.getLanguage();
    final installTracked = prefs.getBool(_keepInstallFlag);

    await _try('audio', () async {
      container.read(currentAudioProvider.notifier).state = null;
      await AudioService.instance.stop();
      AudioService.instance.clearQueue();
    });
    await _try('offline audios', OfflineAudioService.instance.removeAll);
    await _try('offline articles', OfflineArticleService.instance.removeAll);
    // Server (needs the old device id, so before clearing).
    await _try('profile', () async {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) await container.read(profileRepositoryProvider).deleteUserData(userId);
    });
    await _try('push', DeviceRegistrationService.instance.unregister);

    final unregisterLater = prefs.getStringList(DeviceRegistrationService.pendingUnregisterKey);

    await prefs.clearAll();
    if (unregisterLater.isNotEmpty) {
      await prefs.setStringList(DeviceRegistrationService.pendingUnregisterKey, unregisterLater);
    }
    await prefs.setLanguage(language);
    if (installTracked != null) await prefs.setBool(_keepInstallFlag, installTracked);
    // Explicitly off: the system permission survives, the consent does not.
    await prefs.setNotificationsEnabled(false);

    // No active plan any more: removes all scheduled reminders.
    await _try('reminders', BiblePlanReminderService.instance.reschedule);
    await _forgetInMemory(container);
  }

  static Future<void> _forgetInMemory(ProviderContainer c) async {
    await _try('read history', ReadHistoryService.instance.init);
    YearStatsService.instance.forget();
    await _try('last audio', AudioService.instance.loadLastAudio);
    for (final p in <ProviderOrFamily>[
      bottomNavIndexProvider,
      userNameProvider,
      notificationsProvider,
      notificationTimeProvider,
      verseNotificationsProvider,
      newContentNotificationsProvider,
      biblePlanNotificationsProvider,
      biblePlanNotificationHourProvider,
      timezoneProvider,
      currentUserProfileProvider,
      themeModeProvider,
      biblePlanProvider,
      bibleShowFavoritesProvider,
      bibleTranslationRevisionProvider,
      favoritesProvider,
      favoriteVersesProvider,
      collectionProvider,
      readHistoryProvider,
      storiesProvider,
      feedbackCardProvider,
      feedbackThreadsProvider,
      feedbackReplyWaitingProvider,
      audioQueueProvider,
      currentQueueIndexProvider,
      selectedPodcastCategoryProvider,
      podcastSearchQueryProvider,
    ]) {
      c.invalidate(p);
    }
  }

  /// One failing part (offline, plugin missing) must not stop the rest.
  static Future<void> _try(String what, Future<void> Function() action) async {
    try {
      await action().timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('[AppReset] $what: $e');
    }
  }
}
