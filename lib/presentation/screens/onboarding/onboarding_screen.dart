import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/profile_provider.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import '../../../data/services/user_preferences_service.dart';
import '../../navigation/bottom_nav_screen.dart';

// Conditional import for Firebase Messaging
import 'package:firebase_messaging/firebase_messaging.dart'
    if (dart.library.html) 'package:jugendkompass_app/stubs/firebase_messaging_stub.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final TextEditingController _nameController = TextEditingController();
  bool _isValid = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    // Ensure the global navbar is hidden while onboarding is shown.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(navBarVisibleProvider.notifier).state = false;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _onNameChanged(String value) {
    setState(() {
      _isValid = UserNameNotifier.isValid(value);
    });
  }

  Future<void> _onSubmit() async {
    if (!_isValid || _submitting) return;
    setState(() => _submitting = true);

    final name = _nameController.text.trim();

    // Save name to local storage
    await ref.read(userNameProvider.notifier).update(name);
    await UserPreferencesService.instance.setOnboardingComplete();

    if (!mounted) return;

    // Show notification permission info dialog and request permission
    if (!kIsWeb) {
      await _showNotificationPermissionDialog();
    }

    if (!mounted) return;

    // Navigate to main app
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => const BottomNavScreen(),
      ),
    );
  }

  Future<void> _showNotificationPermissionDialog() async {
    final translate = ref.read(stringTranslatorProvider);
    final allowed = await showAppConfirm(
      context,
      barrierDismissible: false,
      icon: Icons.notifications_active_rounded,
      title: translate('Benachrichtigungen'),
      message: translate('Damit du täglich deinen Bibelvers und Infos über neue Beiträge erhältst, benötigen wir deine Erlaubnis für Benachrichtigungen.'),
      confirmLabel: translate('Erlauben'),
      cancelLabel: translate('Überspringen'),
    );
    if (allowed) {
      await _requestNotificationPermission();
    } else {
      // A clear no: Android 12 and older allow notifications by default.
      await UserPreferencesService.instance.setNotificationsEnabled(false);
    }
  }

  /// Waits only for the system question. Token and registration go on in the
  /// background: on a bad connection they take a while.
  Future<void> _requestNotificationPermission() async {
    final notifications = ref.read(notificationsProvider.notifier);
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      final granted = settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!granted) {
        await UserPreferencesService.instance.setNotificationsEnabled(false);
        return;
      }
      await UserPreferencesService.instance.setNotificationsEnabled(true);
      unawaited(notifications.update(true));
    } catch (e) {
      debugPrint('Notification permission request error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final translate = ref.watch(stringTranslatorProvider);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: DesignTokens.getCardBackground(brightness),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
                    boxShadow: [DesignTokens.shadowLargeCard],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // App Logo
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: DesignTokens.primaryRed.withOpacity(0.4),
                              blurRadius: 35,
                              offset: const Offset(0, 20),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Image.asset(
                            'assets/images/logo_new.png',
                            width: 80,
                            height: 80,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      SizedBox(height: DesignTokens.spacingMedium),

                      // Headline
                      Text(
                        translate('Der Jugendkompass'),
                        textAlign: TextAlign.center,
                        style: AppFonts.uiStyle(
                          textStyle: theme.textTheme.titleLarge?.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: DesignTokens.getTextPrimary(brightness),
                              ) ??
                              TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: DesignTokens.getTextPrimary(brightness),
                              ),
                        ),
                      ),
                      SizedBox(height: 24),

                      // Subtitle
                      Text(
                        translate('Dein täglicher Begleiter für dein Glaubensleben.'),
                        textAlign: TextAlign.center,
                        style: AppFonts.uiStyle(
                          textStyle: theme.textTheme.bodyMedium?.copyWith(
                                color: DesignTokens.getTextSecondary(brightness),
                              ) ??
                              TextStyle(color: DesignTokens.getTextSecondary(brightness)),
                        ),
                      ),
                      SizedBox(height: DesignTokens.spacingLarge),

                      // Name Input Field
                      SizedBox(
                        height: 50,
                        child: TextField(
                          controller: _nameController,
                          onChanged: _onNameChanged,
                          onSubmitted: (_) => _onSubmit(),
                          textAlign: TextAlign.center,
                          style: AppFonts.uiStyle(
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          decoration: InputDecoration(
                            hintText: translate('Wie heißt du?'),
                            hintStyle: AppFonts.uiStyle(
                              textStyle: TextStyle(
                                color: DesignTokens.getTextSecondary(brightness),
                                fontSize: 16,
                              ),
                            ),
                            filled: true,
                            fillColor: brightness == Brightness.dark
                                ? Colors.white.withValues(alpha: 0.08)
                                : DesignTokens.inputBackground,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
                              borderSide: BorderSide(
                                color: brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.15)
                                    : Colors.transparent,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
                              borderSide: BorderSide(
                                color: brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.15)
                                    : Colors.transparent,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
                              borderSide: BorderSide(
                                color: DesignTokens.primaryRed,
                                width: 1.5,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          ),
                        ),
                      ),
                      SizedBox(height: DesignTokens.spacingMedium),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        // no red glow behind the button
                        child: FilledButton(
                          onPressed: _isValid && !_submitting ? _onSubmit : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: DesignTokens.primaryRed,
                            foregroundColor: Colors.white,
                            minimumSize: Size(double.infinity, 56),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                            ),
                            disabledBackgroundColor: DesignTokens.primaryRed.withValues(alpha: 0.5),
                            disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                          ),
                          child: Text(
                            translate('Los geht\'s'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


