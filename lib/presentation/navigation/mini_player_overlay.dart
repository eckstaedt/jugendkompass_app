import 'package:flutter/material.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';

/// Route name used when pushing [FullPlayerScreen] so the observer can
/// identify it without importing the screen (avoids circular imports).
const kFullPlayerRouteName = '/full_player';

/// Route name used when pushing [VideoPlayerScreen].
const kVideoPlayerRouteName = '/video_player';

/// Route name used for the onboarding / name-input screen.
const kOnboardingRouteName = '/onboarding';

/// Route name used for [EditionDetailScreen] (inside an Ausgabe).
const kEditionDetailRouteName = '/edition_detail';

/// Route name used for the Bible reading plan (full screen, own bottom bar).
const kBiblePlanRouteName = '/bible_plan';

/// Route name of the feedback chat (text field at the bottom).
const kFeedbackChatRouteName = '/feedback_chat';

/// Route name of the yearly recap (full-screen story).
const kRecapRouteName = '/recap';

/// Route names where the navbar and mini bar should be hidden.
const _kHideNavRoutes = {
  kRecapRouteName,
  kFeedbackChatRouteName,
  kBiblePlanRouteName,
  kFullPlayerRouteName,
  kVideoPlayerRouteName,
  kOnboardingRouteName,
  kEditionDetailRouteName,
};

/// A [NavigatorObserver] that tracks whether [FullPlayerScreen] is currently
/// on top of the navigation stack.
class FullPlayerRouteObserver extends NavigatorObserver {
  final ValueNotifier<bool> fullPlayerActive = ValueNotifier(false);
  /// True whenever a route that should hide the navbar/mini-bar is on top
  /// OR when such a route is anywhere in the active stack (e.g. Chewie
  /// fullscreen pushed on top of VideoPlayerScreen).
  final ValueNotifier<bool> hideNavActive = ValueNotifier(false);
  // Called whenever any route is pushed (used to reset the bottom offset
  // for pushed detail screens where the bottom navbar is not visible).
  VoidCallback? onRoutePushed;
  VoidCallback? onRoutePopped;

  /// Keeps track of how many hide-nav routes are in the stack.
  int _hideNavDepth = 0;

  /// Hides the navbar: named full-screen routes and every bottom sheet
  /// (otherwise the navbar, drawn above the Navigator, covers the sheet).
  static bool _hides(Route<dynamic>? route) =>
      route != null && (_kHideNavRoutes.contains(route.settings.name) || route is ModalBottomSheetRoute);

  /// Hiding routes in the order they were opened.
  final List<Route<dynamic>> _hiding = [];

  /// Only editions hide the navbar: the mini player stays usable there.
  bool get editionOnTop =>
      _hiding.isNotEmpty && _hiding.every((r) => r.settings.name == kEditionDetailRouteName);

  void _pushHideNav(Route<dynamic>? route) {
    if (_hides(route)) {
      _hideNavDepth++;
      _hiding.add(route!);
    }
    hideNavActive.value = _hideNavDepth > 0;
  }

  void _popHideNav(Route<dynamic>? route) {
    if (_hides(route)) {
      _hideNavDepth = (_hideNavDepth - 1).clamp(0, 999);
      _hiding.remove(route);
    }
    hideNavActive.value = _hideNavDepth > 0;
  }

  /// Counts opened pages, so that a video below can pause. Not for sheets,
  /// menus and the player's own fullscreen page (no MaterialPageRoute).
  static final ValueNotifier<int> pagesOpened = ValueNotifier(0);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (route is MaterialPageRoute && previousRoute != null) pagesOpened.value++;
    if (route.settings.name == kFullPlayerRouteName) {
      fullPlayerActive.value = true;
    }
    _pushHideNav(route);
    // Notify so app.dart can reset the bottom offset.
    if (previousRoute != null) onRoutePushed?.call();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (route.settings.name == kFullPlayerRouteName) {
      fullPlayerActive.value = false;
    }
    _popHideNav(route);
    onRoutePopped?.call();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    if (route.settings.name == kFullPlayerRouteName) {
      fullPlayerActive.value = false;
    }
    _popHideNav(route);
    onRoutePopped?.call();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    if (oldRoute?.settings.name == kFullPlayerRouteName) {
      fullPlayerActive.value = false;
    }
    if (newRoute?.settings.name == kFullPlayerRouteName) {
      fullPlayerActive.value = true;
    }
    _popHideNav(oldRoute);
    _pushHideNav(newRoute);
  }
}

/// Global notifier for the currently playing audio.
/// Set this whenever audio starts anywhere in the app.
/// Setting to null hides the mini bar.
///
/// NOTE: The mini player is now embedded directly in [BottomNavScreen]'s
/// bottomNavigationBar column (above the nav pill). This notifier is kept
/// for backward compatibility so existing call-sites that set
/// [currentAudioNotifier.value] still work — but the visible bar is driven
/// by [currentAudioProvider] (Riverpod) instead.
final currentAudioNotifier = ValueNotifier<AudioModel?>(null);

/// Simple passthrough host. Kept so [app.dart] doesn't need changes.
class MiniPlayerOverlayHost extends StatelessWidget {
  const MiniPlayerOverlayHost({
    super.key,
    required this.child,
    required this.observer,
    required this.navigatorKey,
  });

  final Widget child;
  final FullPlayerRouteObserver observer;
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Widget build(BuildContext context) => child;
}
