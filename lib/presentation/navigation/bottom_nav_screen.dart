import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/presentation/screens/home/home_screen.dart';
import 'package:jugendkompass_app/presentation/screens/podcast/podcast_screen.dart';
import 'package:jugendkompass_app/presentation/screens/kiosk/kiosk_screen.dart';
import 'package:jugendkompass_app/presentation/screens/video/video_screen.dart';
import 'package:jugendkompass_app/presentation/screens/profile/profile_screen.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';

class BottomNavScreen extends ConsumerStatefulWidget {
  const BottomNavScreen({super.key});

  // Navbar height used by the global overlay in app.dart.
  // 60 (bar) + 4 (top margin) = 64, safe area bottom is added dynamically.
  static const double navBarHeight = 64;

  /// Gap between the navbar and the screen edge. The bar reaches a little into
  /// the safe area of the home indicator (iPhone: 34) or gesture line, but
  /// stays above Android's three buttons (48).
  static double navBottomMargin(double safeBottom) =>
      safeBottom >= 40 ? safeBottom + 3 : math.max(safeBottom - 8, 14);

  @override
  ConsumerState<BottomNavScreen> createState() => _BottomNavScreenState();
}

class _BottomNavScreenState extends ConsumerState<BottomNavScreen> {
  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final selectedIndex = ref.watch(bottomNavIndexProvider);

    // Tell the persistent mini player how far above the bottom to sit.
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final navBottomMargin = BottomNavScreen.navBottomMargin(safeBottom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(miniPlayerBottomOffsetProvider.notifier).state =
          BottomNavScreen.navBarHeight + navBottomMargin;
      // Show the global navbar overlay.
      ref.read(navBarVisibleProvider.notifier).state = true;
    });

    final screens = [
      HomeScreen(),
      KioskScreen(),
      PodcastScreen(),
      VideoScreen(),
      ProfileScreen(),
    ];

    // extendBody lets content scroll behind the floating navbar overlay.
    return Scaffold(
      extendBody: true,
      body: screens[selectedIndex],
    );
  }
}

