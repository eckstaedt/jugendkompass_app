import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/force_update_service.dart';

/// Covers the whole app with a non-dismissable "please update" screen while
/// a newer store version exists. Checked at start and whenever the app comes
/// back to the foreground (at most every 15 minutes, always while blocked).
class ForceUpdateGate extends StatefulWidget {
  final Widget child;
  const ForceUpdateGate({super.key, required this.child});

  static bool _blocking = false;

  /// Android back button on the update screen leaves the app instead of
  /// closing pages behind it.
  static bool handleBack() {
    if (_blocking) SystemNavigator.pop();
    return _blocking;
  }

  @override
  State<ForceUpdateGate> createState() => _ForceUpdateGateState();
}

class _ForceUpdateGateState extends State<ForceUpdateGate> with WidgetsBindingObserver {
  bool _required = false;
  bool _autoStarted = false;
  DateTime? _lastCheck;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ForceUpdateGate._blocking = false;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final last = _lastCheck;
    if (_required || last == null || DateTime.now().difference(last).inMinutes >= 15) _check();
  }

  Future<void> _check() async {
    _lastCheck = DateTime.now();
    final required = await ForceUpdateService.instance.isUpdateRequired();
    if (!mounted) return;
    setState(() => _required = required);
    ForceUpdateGate._blocking = required;
    // Android: open Play's update dialog right away (once per app run).
    if (required && !_autoStarted) {
      _autoStarted = true;
      unawaited(ForceUpdateService.instance.startUpdate());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_required) const Positioned.fill(child: _UpdateScreen()),
      ],
    );
  }
}

class _UpdateScreen extends StatelessWidget {
  const _UpdateScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final t = _texts[AppTranslations.currentLanguage.locale.languageCode] ?? _texts['de']!;

    return PopScope(
      canPop: false,
      child: Material(
        color: DesignTokens.getAppBackground(theme.brightness),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              children: [
                const Spacer(flex: 3),
                Container(
                  width: 108,
                  height: 108,
                  decoration: BoxDecoration(
                    color: DesignTokens.primaryRed.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.system_update_rounded, size: 54, color: DesignTokens.primaryRed),
                ),
                const SizedBox(height: 28),
                WholeWordText(
                  t.title,
                  textAlign: TextAlign.center,
                  style: AppFonts.uiStyle(
                    textStyle: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t.body,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary,
                    height: 1.45,
                  ),
                ),
                const Spacer(flex: 4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: ForceUpdateService.instance.startUpdate,
                    style: FilledButton.styleFrom(
                      backgroundColor: DesignTokens.primaryRed,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                      ),
                    ),
                    child: Text(
                      t.button,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const Map<String, ({String title, String body, String button})> _texts = {
  'de': (
    title: 'Neue Version verfügbar',
    body: 'Bitte aktualisiere Jugendkompass, um die App weiter zu nutzen. Die neue Version bringt Verbesserungen und Fehlerbehebungen.',
    button: 'Jetzt aktualisieren',
  ),
  'en': (
    title: 'New version available',
    body: 'Please update Jugendkompass to keep using the app. The new version brings improvements and bug fixes.',
    button: 'Update now',
  ),
  'ru': (
    title: 'Доступна новая версия',
    body: 'Пожалуйста, обнови Jugendkompass, чтобы продолжить пользоваться приложением. В новой версии есть улучшения и исправления.',
    button: 'Обновить',
  ),
  'es': (
    title: 'Nueva versión disponible',
    body: 'Actualiza Jugendkompass para seguir usando la app. La nueva versión trae mejoras y correcciones.',
    button: 'Actualizar ahora',
  ),
  'pl': (
    title: 'Dostępna nowa wersja',
    body: 'Zaktualizuj Jugendkompass, aby dalej korzystać z aplikacji. Nowa wersja zawiera ulepszenia i poprawki.',
    button: 'Aktualizuj teraz',
  ),
  'tr': (
    title: 'Yeni sürüm mevcut',
    body: 'Uygulamayı kullanmaya devam etmek için lütfen Jugendkompass’ı güncelle. Yeni sürüm iyileştirmeler ve hata düzeltmeleri içerir.',
    button: 'Şimdi güncelle',
  ),
  'he': (
    title: 'גרסה חדשה זמינה',
    body: 'אנא עדכן את Jugendkompass כדי להמשיך להשתמש באפליקציה. הגרסה החדשה כוללת שיפורים ותיקוני באגים.',
    button: 'עדכן עכשיו',
  ),
};
