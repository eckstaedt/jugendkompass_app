import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'package:jugendkompass_app/domain/providers/feedback_card_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:jugendkompass_app/presentation/widgets/feedback/feedback_sheet.dart';
import 'dart:ui';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_links/app_links.dart';
import 'package:jugendkompass_app/core/config/app_theme.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/presentation/navigation/bottom_nav_screen.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart'
    show FullPlayerRouteObserver, MiniPlayerOverlayHost;
import 'package:jugendkompass_app/presentation/screens/onboarding/onboarding_screen.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/theme_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/presentation/screens/podcast/widgets/mini_player_bar.dart';
import 'package:jugendkompass_app/core/services/fcm_service.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/fcm_service_stub.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/core/services/deep_link_service.dart';
import 'package:jugendkompass_app/core/services/url_parser_service.dart';
import 'package:jugendkompass_app/presentation/widgets/announcement/announcement_overlay.dart';
import 'package:jugendkompass_app/presentation/widgets/force_update_gate.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  final _routeObserver = FullPlayerRouteObserver();
  final _navigatorKey = GlobalKey<NavigatorState>();
  Map<String, dynamic>? _pendingNotificationData;
  bool _isAppReady = false;
  AppLinks? _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  /// Decided once at the start. Asking again on every rebuild (theme, language)
  /// would rebuild the whole app and jump back to the home tab.
  final bool _startWithOnboarding = !UserPreferencesService.instance.hasCompletedOnboarding();

  @override
  void initState() {
    super.initState();
    // Registered before MaterialApp, so it is asked before the Navigator.
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onAppReady());
    // Set up notification tap handler for deep linking
    FCMService().onNotificationTap = _handleNotificationTap;

    // Initialize deep link listening on mobile and process initial deep link
    // on web for browser fallback links.
    if (!kIsWeb) {
      _initDeepLinks();
    } else {
      final initialWebUri = Uri.base;
      final hasDeepLinkLikePath =
          initialWebUri.pathSegments.isNotEmpty && initialWebUri.path != '/';
      if (initialWebUri.hasQuery || hasDeepLinkLikePath) {
        _handleDeepLink(initialWebUri);
      }
    }
  }

  /// Initialize deep link listening for jugendkompass.com URLs (mobile only)
  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();

    // Handle link that launched the app (cold start)
    Uri? startLink;
    final started = DateTime.now();
    try {
      final initialLink = await _appLinks!.getInitialLink();
      startLink = initialLink;
      if (initialLink != null) {
        debugPrint('[App] Initial deep link: $initialLink');
        _handleDeepLink(initialLink);
      }
    } catch (e) {
      debugPrint('[App] Error getting initial link: $e');
    }

    // Handle links while app is running (warm start / already open)
    _linkSubscription = _appLinks!.uriLinkStream.listen(
      (uri) {
        debugPrint('[App] Deep link received: $uri');
        // The stream may repeat the start link right away; later it is a new tap.
        final repeated = uri == startLink && DateTime.now().difference(started).inSeconds < 3;
        startLink = null;
        if (repeated) return;
        _handleDeepLink(uri);
      },
      onError: (err) {
        debugPrint('[App] Deep link error: $err');
      },
    );
  }

  /// Handle incoming deep link URL
  Future<void> _handleDeepLink(Uri uri) async {
    // Parse URL into content data
    final data = UrlParserService.instance.parseUrl(uri.toString());

    if (data == null) {
      debugPrint('[App] Failed to parse deep link: $uri');
      return;
    }

    // Use existing navigation flow (same as FCM notifications)
    if (!_isAppReady) {
      debugPrint('[App] App not ready, storing pending deep link');
      _pendingNotificationData = data;
      return;
    }

    await _navigateToContent(data);
  }

  /// Android back button: windows above the Navigator first.
  @override
  Future<bool> didPopRoute() async =>
      ForceUpdateGate.handleBack() || AnnouncementOverlay.handleBack();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _linkSubscription?.cancel();
    super.dispose();
  }

  /// Handle notification tap and navigate to appropriate content.
  Future<void> _handleNotificationTap(Map<String, dynamic> data) async {
    debugPrint('[App] Notification tap received with data: $data');

    if (!_isAppReady) {
      // Store pending data to process after app is ready
      debugPrint('[App] App not ready yet, storing pending notification');
      _pendingNotificationData = data;
      return;
    }

    await _navigateToContent(data);
  }

  Future<void> _navigateToContent(Map<String, dynamic> data) async {
    // Try multiple times with increasing delays
    for (int attempt = 0; attempt < 5; attempt++) {
      await Future.delayed(Duration(milliseconds: 200 + (attempt * 200)));

      final navigatorState = _navigatorKey.currentState;
      final context = _navigatorKey.currentContext;

      if (navigatorState != null && context != null && context.mounted) {
        debugPrint('[App] Navigator ready on attempt ${attempt + 1}, handling deep link');
        try {
          await DeepLinkService.instance.handleNotificationTap(
            context: context,
            ref: ref,
            data: data,
          );
          debugPrint('[App] Deep link handling completed');
          return;
        } catch (e, stack) {
          debugPrint('[App] Error handling deep link: $e');
          debugPrint('[App] Stack trace: $stack');
          return;
        }
      } else {
        debugPrint('[App] Navigator not ready on attempt ${attempt + 1}');
      }
    }

    debugPrint('[App] Failed to navigate after all attempts');
  }

  void _onAppReady() {
    debugPrint('[App] App is ready');
    _isAppReady = true;

    // Einmal pro Gerät nach Feedback fragen (wegklickbar)
    FeedbackPrompt.schedule(_navigatorKey);

    // Process any pending notification
    if (_pendingNotificationData != null) {
      debugPrint('[App] Processing pending notification');
      final data = _pendingNotificationData!;
      _pendingNotificationData = null;
      _navigateToContent(data);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final language = ref.watch(languageProvider);
    // Bible plan reminders carry plan title and reading in the app language.
    ref.listen(languageProvider, (prev, next) {
      if (prev != next) unawaited(BiblePlanReminderService.instance.reschedule());
    });

    return MaterialApp(
      title: 'Jugendkompass',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      locale: language.locale,
      supportedLocales: AppLanguage.values.map((lang) => lang.locale).toList(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorKey: _navigatorKey,
      navigatorObservers: [_routeObserver],
      // builder wraps EVERY route including pushed ones, so the mini player
      // is always visible regardless of navigation depth.
      builder: (context, child) {
        return Directionality(
          textDirection: language.isRtl ? TextDirection.rtl : TextDirection.ltr,
          // Blocks the whole app while a newer store version exists.
          child: ForceUpdateGate(
            child: AnnouncementOverlay(
              navigatorKey: _navigatorKey,
              child: _MiniPlayerScaffold(
                routeObserver: _routeObserver,
                navigatorKey: _navigatorKey,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
      home: MiniPlayerOverlayHost(
        observer: _routeObserver,
        navigatorKey: _navigatorKey,
        child: _startWithOnboarding
            ? const OnboardingScreen()
            // New key per language: rebuilds the tabs, the open tab stays.
            : BottomNavScreen(key: ValueKey(language)),
      ),
      debugShowCheckedModeBanner: false,
    );
  }

}

// ─── Persistent mini-player wrapper ─────────────────────────────────────────
//
// Placed inside MaterialApp.builder so it wraps EVERY route (including
// pushed routes like PostDetailScreen).  It watches currentAudioProvider and
// shows / hides the MiniPlayerBar at the bottom of the screen without
// affecting the layout of the route underneath.

class _MiniPlayerScaffold extends ConsumerStatefulWidget {
  const _MiniPlayerScaffold({
    required this.child,
    required this.routeObserver,
    required this.navigatorKey,
  });

  final Widget child;
  final FullPlayerRouteObserver routeObserver;
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  ConsumerState<_MiniPlayerScaffold> createState() =>
      _MiniPlayerScaffoldState();
}

class _MiniPlayerScaffoldState extends ConsumerState<_MiniPlayerScaffold> {
  // Tracks how many routes have been pushed on top of the root home widget.
  // When > 0, BottomNavScreen is NOT visible, so we use safe-area-only offset.
  int _routeDepth = 0;

  @override
  void initState() {
    super.initState();
    widget.routeObserver.fullPlayerActive.addListener(_onFullPlayerChange);
    widget.routeObserver.hideNavActive.addListener(_onHideNavChange);
    widget.routeObserver.onRoutePushed = _onRoutePushed;
    widget.routeObserver.onRoutePopped = _onRoutePopped;
  }

  @override
  void dispose() {
    widget.routeObserver.fullPlayerActive.removeListener(_onFullPlayerChange);
    widget.routeObserver.hideNavActive.removeListener(_onHideNavChange);
    widget.routeObserver.onRoutePushed = null;
    widget.routeObserver.onRoutePopped = null;
    super.dispose();
  }

  void _onFullPlayerChange() {
    if (mounted) setState(() {});
  }

  void _onHideNavChange() {
    if (mounted) setState(() {});
  }

  void _onRoutePushed() {
    if (mounted) setState(() => _routeDepth++);
  }

  void _onRoutePopped() {
    if (mounted) setState(() => _routeDepth = (_routeDepth - 1).clamp(0, 999));
  }

  @override
  Widget build(BuildContext context) {
    final currentAudio = ref.watch(currentAudioProvider);
    final isFullPlayer = widget.routeObserver.fullPlayerActive.value;
    final hideNav = widget.routeObserver.hideNavActive.value;
    final editionOnTop = widget.routeObserver.editionOnTop;
    final navBarVisible = ref.watch(navBarVisibleProvider);
    final navBarOffset = ref.watch(miniPlayerBottomOffsetProvider);
    final showNav = navBarVisible && !hideNav;
    // Inside an edition the navbar is hidden, but its audio must stay controllable.
    final showBar = currentAudio != null && !isFullPlayer && (showNav || (navBarVisible && editionOnTop));
    final selectedIndex = ref.watch(bottomNavIndexProvider);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    // Same margin as the navbar, so the mini player always clears it.
    final navBottomMargin = BottomNavScreen.navBottomMargin(safeBottom);

    // Mini bar sits above the navbar when it is visible.
    final miniBarBottom = showNav
        ? (_routeDepth > 0
            ? navBottomMargin + BottomNavScreen.navBarHeight
            : navBarOffset)
        : safeBottom;

    return Stack(
      children: [
        widget.child,

        // ── Persistent navbar ───────────────────────────────────────────────
        if (showNav)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            // Material is required so InkWell/ripples work inside the overlay
            // Stack (MaterialApp.builder has no Material ancestor of its own).
            child: Material(
              type: MaterialType.transparency,
              child: _PersistentNavBar(
                selectedIndex: selectedIndex,
                onItemTapped: (i) {
                  // Pop back to root if we're on a pushed detail screen.
                  if (_routeDepth > 0) {
                    widget.navigatorKey.currentState
                        ?.popUntil((route) => route.isFirst);
                  }
                  ref.read(bottomNavIndexProvider.notifier).setIndex(i);
                },
              ),
            ),
          ),

        // ── Mini player bar (above the navbar) ─────────────────────────────
        if (showBar)
          Positioned(
            left: 0,
            right: 0,
            bottom: miniBarBottom,
            child: Material(
              type: MaterialType.transparency,
              child: MiniPlayerBar(
                audio: currentAudio,
                navigatorKey: widget.navigatorKey,
              ),
            ),
          ),

        // ── Meldungen („Gespeichert“ …) als Glas-Pille über Navbar/Mini-Player ──
        AppToastHost(
          bottom: showBar
              ? miniBarBottom + 72 + 10
              : showNav
                  ? navBottomMargin + 60 + 12
                  : safeBottom + 24,
        ),
      ],
    );
  }
}

// ─── Persistent navbar ────────────────────────────────────────────────────────
//
// Drawn by the MaterialApp.builder overlay so it appears on EVERY route.
// Hidden only when kFullPlayerRouteName or kVideoPlayerRouteName is active.

class _PersistentNavBar extends ConsumerWidget {
  const _PersistentNavBar({
    required this.selectedIndex,
    required this.onItemTapped,
  });

  final int selectedIndex;
  final ValueChanged<int> onItemTapped;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = Theme.of(context).brightness;
    final safeBottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      margin: EdgeInsets.fromLTRB(16, 4, 16, BottomNavScreen.navBottomMargin(safeBottom)),
      height: 60,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DesignTokens.radiusNavBar),
        child: BackdropFilter(
          // Slightly stronger blur than the default glass so the content
          // behind the bar reads as frosted glass, not as a solid panel.
          filter: ImageFilter.blur(
            sigmaX: DesignTokens.glassBlurSigma * 1.4,
            sigmaY: DesignTokens.glassBlurSigma * 1.4,
          ),
          child: Container(
            decoration: BoxDecoration(
              // Translucent glass with a soft top highlight ("liquid glass"
              // sheen); lighter than before so the background shows through.
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: brightness == Brightness.dark
                    ? [
                        Colors.white.withValues(alpha: 0.10),
                        Colors.white.withValues(alpha: 0.02),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.78),
                        Colors.white.withValues(alpha: 0.52),
                      ],
              ),
              borderRadius: BorderRadius.circular(DesignTokens.radiusNavBar),
              border: Border.all(
                color: brightness == Brightness.dark
                    ? Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.15)
                    : Colors.black.withValues(alpha: 0.10),
                width: 1.5,
              ),
              boxShadow: [
                DesignTokens.shadowGlass,
                if (brightness == Brightness.light)
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
              ],
            ),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _item(context, Icons.home_outlined, Icons.home, context.tr('nav_home'), 0),
                  _item(context, Icons.explore_outlined, Icons.explore,
                      context.tr('nav_kiosk'), 1),
                  _item(
                      context, Icons.mic_outlined, Icons.mic, context.tr('nav_podcast'), 2),
                  _item(context, Icons.video_library_outlined,
                      Icons.video_library, context.tr('nav_videos'), 3),
                  _item(context, Icons.menu, Icons.menu, context.tr('nav_menu'), 4,
                      badge: ref.watch(feedbackCardProvider) || ref.watch(feedbackReplyWaitingProvider)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, IconData icon, IconData selectedIcon,
      String label, int index, {bool badge = false}) {
    final isSelected = selectedIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => onItemTapped(index),
        borderRadius: BorderRadius.circular(16),
        splashColor: DesignTokens.primaryRed.withValues(alpha: 0.1),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    isSelected ? selectedIcon : icon,
                    color: isSelected
                        ? DesignTokens.primaryRed
                        : DesignTokens.getTextSecondary(Theme.of(context).brightness),
                    size: 26,
                    semanticLabel: badge ? '$label •' : null,
                  ),
                  if (badge)
                    Positioned(
                      top: -1,
                      right: -3,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: DesignTokens.primaryRed,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF1C1C1E)
                                : Colors.white,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 3),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: isSelected ? 5 : 0,
                height: isSelected ? 5 : 0,
                decoration: const BoxDecoration(
                  color: DesignTokens.primaryRed,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
