import 'package:jugendkompass_app/presentation/screens/profile/feedback_screen.dart';
import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'dart:math' as math;
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show kOnboardingRouteName;
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:jugendkompass_app/core/services/app_reset_service.dart';
import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:jugendkompass_app/presentation/widgets/common/page_header.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/domain/providers/profile_provider.dart';
import 'package:jugendkompass_app/domain/providers/theme_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/local_verse_notification_service.dart';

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
            Material(
              color: DesignTokens.getGlassBackground(brightness, 0.22),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                side: DesignTokens.cardBorder(brightness).top,
              ),
              child: InkWell(
                onTap: () => open(const SearchScreen()),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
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
                      onChanged: (value) => _setPush(context, ref, value),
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
                        onChanged: (value) =>
                            ref.read(newContentNotificationsProvider.notifier).update(value),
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
                  // What is really shown: without an own choice the phone decides.
                  icon: brightness == Brightness.dark
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  title: translate('Dark Mode'),
                  trailing: Switch.adaptive(
                    value: brightness == Brightness.dark,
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

            // ── Feedback: schreiben, bisherige ansehen, Antworten lesen ──
            _SettingsGroup(
              title: context.tr('feedback_menu').toUpperCase(),
              children: [
                _SettingsTile(
                  icon: Icons.forum_rounded,
                  title: context.tr('feedback_menu'),
                  subtitle: context.tr(
                      ref.watch(feedbackReplyWaitingProvider) ? 'feedback_new_reply' : 'feedback_menu_subtitle'),
                  dot: ref.watch(feedbackReplyWaitingProvider),
                  onTap: () => open(const FeedbackScreen()),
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

  Future<void> _setPush(BuildContext context, WidgetRef ref, bool value) async {
    final notifier = ref.read(notificationsProvider.notifier);
    if (await notifier.update(value) || !context.mounted) return;
    // Denied earlier: the phone does not ask again, only its settings help.
    final open = await showAppConfirm(
      context,
      icon: Icons.notifications_off_rounded,
      title: context.tr('push_blocked_title'),
      message: context.tr('push_blocked_text'),
      confirmLabel: context.tr('push_blocked_open'),
      cancelLabel: context.tr('cancel'),
    );
    if (open) await notifier.openPhoneSettings();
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
      builder: (context) => AppDialog(
        icon: Icons.schedule_rounded,
        title: translate('Zeitzone wählen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final tz in LocalVerseNotificationService.commonTimezones)
              AppDialogOption(
                title: LocalVerseNotificationService.localizedDisplay(
                    tz.id, AppTranslations.currentLanguage.locale.languageCode),
                selected: tz.id == currentTimezone,
                onTap: () => Navigator.pop(context, tz.id),
              ),
          ],
        ),
        secondaryLabel: translate('Abbrechen'),
        onSecondary: () => Navigator.pop(context),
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
      builder: (context) => AppDialog(
        icon: Icons.language_rounded,
        title: translate('Sprache auswählen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final language in AppLanguage.availableLanguages)
              AppDialogOption(
                title: language.displayName,
                // Disclaimer in the respective language
                subtitle: language == AppLanguage.de
                    ? null
                    : Translations(language).get('language_disclaimer'),
                selected: language == currentLanguage,
                onTap: () => Navigator.pop(context, language),
              ),
          ],
        ),
        secondaryLabel: translate('Abbrechen'),
        onSecondary: () => Navigator.pop(context),
      ),
    );

    if (selectedLanguage != null && selectedLanguage != currentLanguage) {
      if (!context.mounted) return;
      await ref.read(languageProvider.notifier).setLanguage(selectedLanguage);
    }
  }

  Future<void> _showNameEditDialog(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(initial: ref.read(userNameProvider) ?? '', translate: translate),
    );
    if (newName == null || !context.mounted) return;
    await ref.read(userNameProvider.notifier).update(newName);
    AppToast.show(translate('Name gespeichert'));
  }

  Future<void> _showDeleteDataDialog(BuildContext context, WidgetRef ref, String Function(String) translate) async {
    final confirmed = await showAppConfirm(
      context,
      icon: Icons.delete_forever_rounded,
      title: translate('Daten löschen?'),
      message: context.tr('reset_confirm_text'),
      confirmLabel: translate('Löschen'),
      cancelLabel: translate('Abbrechen'),
    );
    if (confirmed && context.mounted) await _deleteAllData(context, translate);
  }

  Future<void> _deleteAllData(BuildContext context, String Function(String) translate) async {
    // This screen disappears on the way: take what is needed up front.
    final navigator = Navigator.of(context, rootNavigator: true);
    final container = ProviderScope.containerOf(context, listen: false);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
    );
    try {
      await AppResetService.reset(container);
      // Removes the loading window as well.
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: kOnboardingRouteName),
          builder: (_) => const OnboardingScreen(),
        ),
        (route) => false,
      );
      AppToast.show(translate('Alle Daten wurden gelöscht'));
    } catch (e) {
      debugPrint('[Profile] reset failed: $e');
      navigator.pop();
      AppToast.show(translate('Fehler beim Löschen'), kind: AppToastKind.error);
    }
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial, required this.translate});

  final String initial;
  final String Function(String) translate;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (UserNameNotifier.isValid(_controller.text)) Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return AppDialog(
      icon: Icons.person_rounded,
      title: widget.translate('Name ändern'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          hintText: widget.translate('Dein Name'),
          filled: true,
          fillColor: DesignTokens.getInputBackground(brightness),
        ),
      ),
      primaryLabel: widget.translate('Speichern'),
      onPrimary: UserNameNotifier.isValid(_controller.text) ? _save : null,
      secondaryLabel: widget.translate('Abbrechen'),
      onSecondary: () => Navigator.pop(context),
    );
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

    return AppDialog(
      icon: Icons.schedule_rounded,
      title: widget.title,
      content: SizedBox(
        height: 180,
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
      primaryLabel: widget.confirmText,
      onPrimary: () => Navigator.of(context).pop(_selectedHour),
      secondaryLabel: widget.cancelText,
      onSecondary: () => Navigator.of(context).pop(),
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
    this.dot = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final bool showChevron;

  /// Red dot: something new here.
  final bool dot;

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
          child: LayoutBuilder(builder: (context, box) => Row(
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
                    WholeWordText(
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
              if (dot)
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(color: DesignTokens.primaryRed, shape: BoxShape.circle),
                ),
              if (value != null)
                ConstrainedBox(
                  // Leaves the title enough room on small screens / with large text.
                  constraints: BoxConstraints(maxWidth: math.min(150, box.maxWidth * 0.42)),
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
          )),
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
