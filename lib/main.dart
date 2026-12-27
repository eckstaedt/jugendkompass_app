import 'package:jugendkompass_app/data/services/year_stats_service.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'dart:async';
import 'package:jugendkompass_app/data/services/audio_service.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:jugendkompass_app/app.dart';
import 'package:jugendkompass_app/core/config/env_config.dart';
import 'package:jugendkompass_app/core/services/image_cache_service.dart';
import 'package:jugendkompass_app/data/services/supabase_service.dart';
import 'package:jugendkompass_app/data/services/favorites_service.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/data/services/web_audio_controller.dart';
import 'package:jugendkompass_app/data/services/read_history_service.dart';
import 'package:jugendkompass_app/core/services/home_widget_service.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/home_widget_service_stub.dart';
import 'package:jugendkompass_app/core/services/local_verse_notification_service.dart';
import 'package:jugendkompass_app/core/services/analytics_service.dart';
import 'package:jugendkompass_app/core/services/android_auto_service.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/core/services/carplay_service.dart';
import 'package:jugendkompass_app/core/services/device_registration_service.dart';

// Mobile-only imports
import 'package:firebase_core/firebase_core.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/firebase_core_stub.dart';
import 'package:firebase_messaging/firebase_messaging.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/firebase_messaging_stub.dart';
import 'package:jugendkompass_app/firebase_options.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/firebase_options_stub.dart';
import 'package:jugendkompass_app/core/services/fcm_service.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/fcm_service_stub.dart';
import 'package:just_audio_background/just_audio_background.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/just_audio_background_stub.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize date formatting for German locale
  // All locales: the Bible plan shows dates in the app language.
  await initializeDateFormatting();

  // Load environment variables
  await EnvConfig.load();

  // Initialize image caching
  ImageCacheConfig.configure();

  // Initialize Supabase
  await SupabaseService.initialize();

  // Sign in anonymously if not already signed in (required for poll voting)
  try {
    final supabase = SupabaseService.instance.client;
    if (supabase.auth.currentUser == null) {
      // Without internet the app must still start: it goes on in the background.
      await supabase.auth.signInAnonymously().timeout(const Duration(seconds: 3));
      debugPrint('[Auth] Signed in anonymously');
    } else {
      debugPrint('[Auth] User already signed in: ${supabase.auth.currentUser?.id}');
    }
  } catch (e) {
    debugPrint('[Auth] Anonymous sign-in failed: $e');
    // Non-blocking - app continues without auth (polls will be view-only)
  }

  // Initialize Firebase (not configured for web yet)
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 5));

      // Register background message handler
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    } catch (e) {
      debugPrint('[Firebase] start failed: $e'); // no pushes this time
    }
  }

  // Initialize User Preferences Service
  await UserPreferencesService.instance.init();
  // Before the first use: the Bible plan reminders below carry texts.
  AppTranslations.setLanguage(AppLanguage.availableLanguages.firstWhere(
    (l) => l.locale.languageCode == UserPreferencesService.instance.getLanguage(),
    orElse: () => AppLanguage.de,
  ));

  // Initialize Favorites Service
  await FavoritesService.instance.initialize();

  // Initialize Read History Service
  await ReadHistoryService.instance.init();

  // Offline gespeicherte Audios + zuletzt gehörtes Audio („Weiterhören“)
  await OfflineAudioService.instance.init();
  unawaited(OfflineArticleService.instance.init());
  await AudioService.instance.loadLastAudio();

  // Initialize Home Widget Service (iOS only, no-op on web)
  await HomeWidgetService.initialize();

  // Initialize local verse notification service (mobile only)
  await LocalVerseNotificationService.instance.init();
  if (!kIsWeb) {
    DeviceRegistrationService.instance.storeToken = FCMService().storeTokenAgain;
    DeviceRegistrationService.instance.startSync();
  }

  // Initialize FCM for push notifications (mobile only)
  // Only set up listeners, don't request permission yet
  if (!kIsWeb) {
    // Needs the network (token): must not hold up the start.
    unawaited(FCMService().initWithoutPermissionRequest());
  }

  // Bible reading plan: reschedule the local daily reminders (next 30 days).
  unawaited(BiblePlanReminderService.instance.reschedule());

  // Track app analytics (install on first launch, app open on every launch)
  unawaited(AnalyticsService.instance
      .trackInstallIfNeeded()
      .then((_) => AnalyticsService.instance.trackAppOpen()));

  // Initialize just_audio_background (mobile only) — this powers the native lock screen
  // controls (play/pause, skip ±10s, artwork, title) on iOS and Android.
  if (!kIsWeb) {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.jugendkompass.audio',
      androidNotificationChannelName: 'Audio Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      notificationColor: const Color(0xFF2B6CB0),
      // Android Auto: Darstellung des Menüs, Sprachsuche
      androidBrowsableRootExtras: AndroidAutoService.rootExtras,
    );
  }

  // Initialize Web Audio Controller for browser media controls (web only)
  if (kIsWeb) {
    await WebAudioController().init();
  }

  // Ein Container für App, CarPlay und Android Auto (beide laufen auch ohne Fenster/Widgets)
  final container = ProviderContainer();
  // Counts for the next yearly recaps, only on this device
  YearStatsService.instance.start();
  CarPlayService.init(container);
  AndroidAutoService.init(container);

  runApp(UncontrolledProviderScope(container: container, child: const App()));
}
