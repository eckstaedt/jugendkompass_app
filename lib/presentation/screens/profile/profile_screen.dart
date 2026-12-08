import 'package:package_info_plus/package_info_plus.dart';
import 'package:jugendkompass_app/presentation/widgets/common/page_header.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/services/device_registration_service.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:jugendkompass_app/domain/providers/profile_provider.dart';
import 'package:jugendkompass_app/domain/providers/theme_provider.dart';
import 'package:jugendkompass_app/domain/providers/favorites_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/data/services/favorites_service.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/local_verse_notification_service.dart';

import 'package:jugendkompass_app/data/services/collection_service.dart';
import '../onboarding/onboarding_screen.dart';
import 'collection_screen.dart';
import 'device_guide_screen.dart';
import 'package:jugendkompass_app/presentation/widgets/feedback/feedback_sheet.dart';
import 'package:jugendkompass_app/domain/providers/feedback_card_provider.dart';
import 'package:jugendkompass_app/presentation/screens/search/search_screen.dart';
import 'package:jugendkompass_app/presentation/screens/shop/subscription_form_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notificationsEnabled = ref.watch(notificationsProvider);
    final notificationTime = ref.watch(notificationTimeProvider);
    final verseEnabled = ref.watch(verseNotificationsProvider);
    final newContentEnabled = ref.watch(newContentNotificationsProvider);
    final themeMode = ref.watch(themeModeProvider);
    final currentLanguage = ref.watch(languageProvider);
    final currentTimezone = ref.watch(timezoneProvider);
    final translate = ref.watch(stringTranslatorProvider);
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final textSecondary = DesignTokens.getTextSecondary(brightness);

    final collectionCount = ref.watch(collectionProvider).length;
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final showWidgetGuide = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

    void open(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.paddingHorizontal,
            0,
            DesignTokens.paddingHorizontal,
            DesignTokens.spacingMedium,
          ),
          children: [
            PageHeader(
              title: translate('Einstellungen'),
              padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
            ),

            // App-weite Suche
            InkWell(
              borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
              onTap: () => open(const SearchScreen()),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: DesignTokens.getGlassBackground(brightness, 0.22),
                  borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                  border: DesignTokens.cardBorder(brightness),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, size: 20, color: textSecondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        translate('Suche in der ganzen App...'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: textSecondary, fontSize: 15),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Feedback-Karte (alle 4 Wochen, wegklickbar) ─────────────
            const _FeedbackCard(),

            // ── Meine Inhalte ─────────────────────────────────────────
            _SettingsGroup(
              title: translate('MEINE INHALTE'),
              children: [
                _SettingsTile(
                  icon: Icons.bookmark_rounded,
                  title: translate('Deine Sammlung'),
                  value: '$collectionCount',
                  onTap: () => open(const CollectionScreen()),
                ),
                _SettingsTile(
                  icon: Icons.storefront_rounded,
                  title: translate('Shop'),
                  subtitle: translate('Erstes Heft kostenlos'),
                  onTap: () => open(const SubscriptionFormScreen()),
                ),
              ],
            ),

            // ── Benachrichtigungen (nicht im Web) ───────────────────────
            if (!kIsWeb)
              _SettingsGroup(
                title: translate('BENACHRICHTIGUNGEN'),
                children: [
                  _SettingsTile(
                    icon: notificationsEnabled
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_off_rounded,
                    title: translate('Push-Benachrichtigungen'),
                    trailing: Switch.adaptive(
                      value: notificationsEnabled,
                      activeTrackColor: DesignTokens.primaryRed,
                      onChanged: (value) =>
                          ref.read(notificationsProvider.notifier).update(value),
                    ),
                  ),
                  if (notificationsEnabled) ...[
                    _SettingsTile(
                      icon: Icons.auto_stories_rounded,
                      title: translate('Vers des Tages'),
                      subtitle: verseEnabled
                          ? context.tr('at_time', {
                              'time': '${notificationTime.hour.toString().padLeft(2, '0')}:00',
                            })
                          : null,
                      onTap: verseEnabled
                          ? () => _pickVerseHour(context, ref, translate)
                          : null,
                      trailing: Switch.adaptive(
                        value: verseEnabled,
                        activeTrackColor: DesignTokens.primaryRed,
                        onChanged: (value) =>
                            ref.read(verseNotificationsProvider.notifier).update(value),
                      ),
                    ),
                    _SettingsTile(
                      icon: Icons.article_rounded,
                      title: translate('Neue Beiträge'),
                      trailing: Switch.adaptive(
                        value: newContentEnabled,
                        activeTrackColor: DesignTokens.primaryRed,
                        onChanged: (value) {
                          ref.read(newContentNotificationsProvider.notifier).update(value);
                          DeviceRegistrationService.instance
                              .updatePreferences(contentNotifications: value);
                        },
                      ),
                    ),
                  ],
                ],
              ),

            // ── Allgemein ─────────────────────────────────────────────
            _SettingsGroup(
              title: context.tr('settings_general'),
              children: [
                _SettingsTile(
                  icon: Icons.person_rounded,
                  title: translate('Name'),
                  value: ref.watch(userNameProvider) ?? translate('Nicht festgelegt'),
                  onTap: () => _showNameEditDialog(context, ref, translate),
                ),
                _SettingsTile(
                  icon: Icons.language_rounded,
                  title: translate('Sprache'),
                  value: currentLanguage.displayName,
                  onTap: () => _showLanguageDialog(context, ref, translate),
                ),
                _SettingsTile(
                  icon: Icons.schedule_rounded,
                  title: translate('Zeitzone'),
                  value: LocalVerseNotificationService.localizedDisplay(
                    currentTimezone,
                    AppTranslations.currentLanguage.locale.languageCode,
                  ),
                  onTap: () => _showTimezoneDialog(context, ref, translate),
                ),
                _SettingsTile(
                  icon: themeMode == ThemeMode.dark
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  title: translate('Dark Mode'),
                  trailing: Switch.adaptive(
                    value: themeMode == ThemeMode.dark,
                    activeTrackColor: DesignTokens.primaryRed,
                    // Beim Umschalten explizit hell/dunkel setzen (nicht System)
                    onChanged: (value) => ref
                        .read(themeModeProvider.notifier)
                        .setThemeMode(value ? ThemeMode.dark : ThemeMode.light),
                  ),
                ),
              ],
            ),

            // ── Extras: Widget, CarPlay (iOS) / Android Auto ────────────
            if (showWidgetGuide)
              _SettingsGroup(
                title: context.tr('settings_extras'),
                children: [
                  _SettingsTile(
                    icon: Icons.widgets_rounded,
                    title: context.tr('guide_widget_title'),
                    subtitle: context.tr('settings_widget_subtitle'),
                    onTap: () => open(const DeviceGuideScreen(guide: DeviceGuide.widget)),
                  ),
                  // CarPlay-Anleitung erst zeigen, wenn Apple das CarPlay-Entitlement erteilt hat
                  if (isIOS && kShowCarPlayGuide)
                    _SettingsTile(
                      icon: Icons.directions_car_rounded,
                      title: 'Apple CarPlay',
                      subtitle: context.tr('settings_carplay_subtitle'),
                      onTap: () => open(const DeviceGuideScreen(guide: DeviceGuide.carPlay)),
                    ),
                  if (!isIOS && !kIsWeb)
                    _SettingsTile(
                      icon: Icons.directions_car_rounded,
                      title: 'Android Auto',
                      subtitle: context.tr('settings_carplay_subtitle'),
                      onTap: () => open(const DeviceGuideScreen(guide: DeviceGuide.androidAuto)),
                    ),
                ],
              ),

            // ── Daten löschen ──────────────────────────────────────────
            _SettingsGroup(
              footer: translate('Löscht alle deine lokalen Daten und setzt die App zurück.'),
              children: [
                _SettingsTile(
                  icon: Icons.delete_forever_rounded,
                  title: translate('Daten löschen'),
                  titleColor: brightness == Brightness.dark
                      ? DesignTokens.primaryRedOnDark
                      : DesignTokens.primaryRed,
                  showChevron: false,
                  onTap: () => _showDeleteDataDialog(context, ref, translate),
                ),
              ],
            ),

            const SizedBox(height: DesignTokens.spacingMedium),
            Center(
              child: FutureBuilder<PackageInfo>(
                future: PackageInfo.fromPlatform(),
                builder: (context, snap) => Text(
                  snap.hasData
                      ? 'Version ${snap.data!.version} (${snap.data!.buildNumber})'
                          '${_gitRef.length > 1 ? ' · $_gitRef' : ''}'
                      : '',
                  style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
                ),
              ),
            ),
            SizedBox(
              height: ref.watch(currentAudioProvider) != null
                  ? DesignTokens.overlayPaddingWithMiniPlayer
                  : DesignTokens.overlayPaddingBase,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickVerseHour(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final notificationTime = ref.read(notificationTimeProvider);
    final selectedHour = await showDialog<int>(
      context: context,
      builder: (context) => _HourPickerDialog(
        initialHour: notificationTime.hour,
        title: translate('Vers des Tages — Uhrzeit wählen'),
        cancelText: translate('Abbrechen'),
        confirmText: translate('Speichern'),
      ),
    );
    if (selectedHour == null) return;
    await ref.read(notificationTimeProvider.notifier).update(selectedHour, 0);
    if (context.mounted) {
      SnackBarUtils.show(
        context,
        context.tr('verse_at_time', {'time': '${selectedHour.toString().padLeft(2, '0')}:00'}),
      );
    }
  }

  Future<void> _showTimezoneDialog(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final currentTimezone = ref.read(timezoneProvider);

    final selected = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(translate('Zeitzone wählen')),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: LocalVerseNotificationService.commonTimezones.map((tz) {
              return RadioListTile<String>(
                title: Text(LocalVerseNotificationService.localizedDisplay(tz.id, AppTranslations.currentLanguage.locale.languageCode)),
                value: tz.id,
                groupValue: currentTimezone,
                activeColor: DesignTokens.primaryRed,
                onChanged: (value) => Navigator.pop(context, value),
              );
            }).toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(translate('Abbrechen')),
          ),
        ],
      ),
    );

    if (selected != null && selected != currentTimezone && context.mounted) {
      await ref.read(timezoneProvider.notifier).update(selected);
      if (context.mounted) {
        SnackBarUtils.show(
          context,
          LocalVerseNotificationService.localizedDisplay(selected, AppTranslations.currentLanguage.locale.languageCode),
        );
      }
    }
  }

  Future<void> _showLanguageDialog(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final currentLanguage = ref.read(languageProvider);

    final selectedLanguage = await showDialog<AppLanguage>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(translate('Sprache auswählen')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: AppLanguage.availableLanguages.map((language) {
            // Get disclaimer text in the respective language
            final Translations languageTranslations = Translations(language);
            final disclaimer = language != AppLanguage.de
                ? languageTranslations.get('language_disclaimer')
                : null;

            return RadioListTile<AppLanguage>(
              title: Text(language.displayName),
              subtitle: disclaimer != null
                  ? Text(
                      disclaimer,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    )
                  : null,
              value: language,
              groupValue: currentLanguage,
              activeColor: DesignTokens.primaryRed,
              onChanged: (value) {
                Navigator.pop(context, value);
              },
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(translate('Abbrechen')),
          ),
        ],
      ),
    );

    if (selectedLanguage != null && selectedLanguage != currentLanguage) {
      if (!context.mounted) return;
      await ref.read(languageProvider.notifier).setLanguage(selectedLanguage);
    }
  }

  Future<void> _showNameEditDialog(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final currentName = ref.watch(userNameProvider) ?? '';
    final controller = TextEditingController(text: currentName);

    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(translate('Name ändern')),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: translate('Dein Name'),
            border: const OutlineInputBorder(),
          ),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          // Yes/No always side by side (AlertDialog stacks them when narrow)
          Row(children: [
            Expanded(child: TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(translate('Abbrechen')),
          )),
            const SizedBox(width: 12),
            Expanded(child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DesignTokens.primaryRed,
            ),
            onPressed: () {
              final name = controller.text.trim();
              if (name.length >= 2) {
                Navigator.pop(context, name);
              }
            },
            child: Text(translate('Speichern')),
          )),
          ]),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty && context.mounted) {
      await UserPreferencesService.instance.setUserName(newName);
      ref.read(userNameProvider.notifier).state = newName;
      unawaited(DeviceRegistrationService.instance.updateUserName(newName));
      if (context.mounted) {
        SnackBarUtils.showSuccess(context, translate('Name gespeichert'));
      }
    }
  }

  Future<void> _showDeleteDataDialog(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(translate('Daten löschen?')),
        content: Text(
          translate('Möchtest du wirklich alle deine Daten löschen? Diese Aktion kann nicht rückgängig gemacht werden.\n\nFolgende Daten werden gelöscht:\n• Dein Name und Einstellungen\n• Alle Favoriten\n• Bibelleseplan-Fortschritt\n• Dark Mode Einstellung'),
        ),
        actions: [
          // Yes/No always side by side (AlertDialog stacks them when narrow)
          Row(children: [
            Expanded(child: TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(translate('Abbrechen')),
          )),
            const SizedBox(width: 12),
            Expanded(child: TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(translate('Löschen')),
          )),
          ]),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await _deleteAllData(context, ref, translate);
    }
  }

  Future<void> _deleteAllData(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(
          child: CircularProgressIndicator(),
        ),
      );

      // Clear local data
      await UserPreferencesService.instance.clearAll();
      await FavoritesService.instance.clearAllFavorites();
      await CollectionService.instance.clearAllItems();

      // Delete Supabase data if authenticated
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId != null) {
        try {
          await ref.read(profileRepositoryProvider).deleteUserData(userId);
        } catch (e) {
          // Log error but continue with local deletion
          debugPrint('Failed to delete Supabase data: $e');
        }
      }

      // Reset providers
      ref.invalidate(userNameProvider);
      ref.invalidate(favoritesProvider);
      ref.invalidate(collectionProvider);
      ref.invalidate(notificationsProvider);
      ref.invalidate(themeModeProvider);

      if (!context.mounted) return;

      // Close loading dialog
      Navigator.pop(context);

      // Navigate back to onboarding
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => OnboardingScreen()),
        (route) => false,
      );

      // Show success message
      final successMessage = translate('Alle Daten wurden gelöscht');
      Future.delayed(const Duration(milliseconds: 500), () {
        if (context.mounted) {
          SnackBarUtils.showSuccess(context, successMessage);
        }
      });
    } catch (e) {
      if (!context.mounted) return;

      // Close loading dialog if open
      Navigator.pop(context);

      final errorMessage = '${translate('Fehler beim Löschen')}: $e';
      SnackBarUtils.showError(context, errorMessage);
    }
  }
}

/// Dialog for selecting an hour (0-23) for verse notifications.
class _HourPickerDialog extends StatefulWidget {
  final int initialHour;
  final String title;
  final String cancelText;
  final String confirmText;

  const _HourPickerDialog({
    required this.initialHour,
    required this.title,
    required this.cancelText,
    required this.confirmText,
  });

  @override
  State<_HourPickerDialog> createState() => _HourPickerDialogState();
}

class _HourPickerDialogState extends State<_HourPickerDialog> {
  late int _selectedHour;
  late FixedExtentScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _selectedHour = widget.initialHour;
    _scrollController = FixedExtentScrollController(initialItem: _selectedHour);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;

    return AlertDialog(
      backgroundColor: DesignTokens.getCardBackground(brightness),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      ),
      title: Text(
        widget.title,
        style: AppFonts.uiStyle(
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
      ),
      content: SizedBox(
        height: 200,
        width: 100,
        child: ListWheelScrollView.useDelegate(
          controller: _scrollController,
          itemExtent: 50,
          perspective: 0.005,
          diameterRatio: 1.2,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: (index) {
            setState(() {
              _selectedHour = index;
            });
          },
          childDelegate: ListWheelChildBuilderDelegate(
            childCount: 24,
            builder: (context, index) {
              final isSelected = index == _selectedHour;
              return Center(
                child: Text(
                  '${index.toString().padLeft(2, '0')}:00',
                  style: AppFonts.uiStyle(
                    fontSize: isSelected ? 24 : 18,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                    color: isSelected
                        ? DesignTokens.primaryRed
                        : DesignTokens.getTextSecondary(brightness),
                  ),
                ),
              );
            },
          ),
        ),
      ),
      actions: [
        // Yes/No always side by side (AlertDialog stacks them when narrow)
        Row(children: [
          Expanded(child: TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            widget.cancelText,
            style: TextStyle(color: DesignTokens.getTextSecondary(brightness)),
          ),
        )),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(
          onPressed: () => Navigator.of(context).pop(_selectedHour),
          style: FilledButton.styleFrom(
            backgroundColor: DesignTokens.primaryRed,
          ),
          child: Text(widget.confirmText),
        )),
        ]),
      ],
    );
  }
}

/// Eine Gruppe in den Einstellungen: Überschrift, eine Karte mit Zeilen, optional Fußnote.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({this.title, this.footer, required this.children});

  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final textSecondary = DesignTokens.getTextSecondary(brightness);
    final divider = Divider(
      height: 1,
      thickness: 1,
      indent: 56,
      color: brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.06),
    );

    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(divider);
      rows.add(children[i]);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                title!.toUpperCase(),
                style: AppFonts.uiStyle(
                  fontSize: 12,
                  color: textSecondary,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ClipRRect(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
            child: Material(
              color: DesignTokens.getGlassBackground(brightness, 0.22),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                side: BorderSide(
                  color: brightness == Brightness.dark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.08),
                ),
              ),
              child: Column(children: rows),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                footer!,
                style: AppFonts.uiStyle(fontSize: 12, height: 1.35, color: textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kompakte Zeile: farbiges Symbol, Titel, optional Untertitel/Wert, rechts Schalter oder Pfeil.
class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final textSecondary = DesignTokens.getTextSecondary(brightness);

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: DesignTokens.primaryRed,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppFonts.uiStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: titleColor ?? DesignTokens.getTextPrimary(brightness),
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(
                          subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.uiStyle(fontSize: 13, color: textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
              if (value != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: AppFonts.uiStyle(fontSize: 15, color: textSecondary),
                    ),
                  ),
                ),
              if (trailing != null)
                trailing!
              else if (onTap != null && showChevron)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(Icons.chevron_right_rounded, size: 22, color: textSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Karte oben in den Einstellungen, die um Feedback bittet. Erscheint alle 4 Wochen,
/// X blendet sie für 4 Wochen aus (siehe [feedbackCardProvider]).
class _FeedbackCard extends ConsumerWidget {
  const _FeedbackCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(feedbackCardProvider);
    final brightness = Theme.of(context).brightness;

    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !visible
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      DesignTokens.primaryRed.withValues(alpha: brightness == Brightness.dark ? 0.32 : 0.12),
                      DesignTokens.primaryRed.withValues(alpha: brightness == Brightness.dark ? 0.16 : 0.04),
                    ],
                  ),
                  border: Border.all(color: DesignTokens.primaryRed.withValues(alpha: 0.25)),
                ),
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: const BoxDecoration(
                                  color: DesignTokens.primaryRed,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 28),
                                  child: Text(
                                    context.tr('feedback_prompt_title'),
                                    style: AppFonts.uiStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: DesignTokens.getTextPrimary(brightness),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            context.tr('feedback_prompt_text'),
                            style: AppFonts.uiStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: DesignTokens.getTextSecondary(brightness),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: () => showFeedbackSheet(context),
                            style: FilledButton.styleFrom(
                              backgroundColor: DesignTokens.primaryRed,
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                              ),
                            ),
                            child: Text(context.tr('feedback_prompt_yes')),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton(
                        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        icon: Icon(Icons.close_rounded, color: DesignTokens.getTextSecondary(brightness)),
                        onPressed: () => ref.read(feedbackCardProvider.notifier).snooze(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Branch@Commit des Builds (von Xcode Cloud gesetzt), um Testbuilds zuzuordnen.
const _gitRef = String.fromEnvironment('GIT_REF');

/// Die CarPlay-Technik ist schon in der App, in der Oberfläche wird sie aber erst erwähnt,
/// wenn Apple das Entitlement `com.apple.developer.carplay-audio` erteilt hat.
const bool kShowCarPlayGuide = true;
