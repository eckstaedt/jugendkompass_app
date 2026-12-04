import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/domain/providers/feedback_card_provider.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/repositories/feedback_repository.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Öffnet das Feedback-Formular als Bottom Sheet.
Future<void> showFeedbackSheet(
  BuildContext context, {
  FeedbackSource source = FeedbackSource.settings,
  FeedbackRepository? repository,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FeedbackSheet(
      source: source,
      repository: repository ?? FeedbackRepository(),
    ),
  );
  if (sent == true && context.mounted) {
    _snoozeCard(context);
    SnackBarUtils.showSuccess(context, context.tr('feedback_thanks'));
  }
}

/// Feedback-Karte in den Einstellungen für 4 Wochen ausblenden.
void _snoozeCard(BuildContext context) {
  try {
    ProviderScope.containerOf(context, listen: false).read(feedbackCardProvider.notifier).snooze();
  } catch (_) {
    // ohne ProviderScope (z. B. in Tests) nichts zu tun
  }
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet({required this.source, required this.repository});

  final FeedbackSource source;
  final FeedbackRepository repository;

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _message = TextEditingController();
  final _contact = TextEditingController();
  int? _rating;
  bool _sending = false;
  bool _failed = false;

  bool get _canSend => !_sending && (_rating != null || _message.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _message.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _message.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _failed = false;
    });
    try {
      await widget.repository.submit(
        rating: _rating,
        message: _message.text,
        contact: _contact.text,
        source: widget.source,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[Feedback] Senden fehlgeschlagen: $e');
      if (mounted) {
        setState(() {
          _sending = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final textPrimary = DesignTokens.getTextPrimary(brightness);
    final textSecondary = DesignTokens.getTextSecondary(brightness);
    final fieldFill = brightness == Brightness.dark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.04);

    InputDecoration decoration(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: AppFonts.uiStyle(fontSize: 15, color: textSecondary),
          filled: true,
          fillColor: fieldFill,
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
            borderSide: const BorderSide(color: DesignTokens.primaryRed, width: 1.5),
          ),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: DesignTokens.getCardBackground(brightness),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(DesignTokens.radiusLargeCards)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: textSecondary.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  context.tr('feedback_title'),
                  style: AppFonts.uiStyle(fontSize: 22, fontWeight: FontWeight.w700, color: textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr('feedback_subtitle'),
                  style: AppFonts.uiStyle(fontSize: 15, height: 1.4, color: textSecondary),
                ),
                const SizedBox(height: 18),
                Text(
                  context.tr('feedback_rating_label'),
                  style: AppFonts.uiStyle(fontSize: 14, fontWeight: FontWeight.w600, color: textPrimary),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final value = i + 1;
                    final active = (_rating ?? 0) >= value;
                    return IconButton(
                      tooltip: '$value',
                      iconSize: 38,
                      onPressed: _sending ? null : () => setState(() => _rating = value),
                      icon: Icon(
                        active ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: active ? const Color(0xFFFFB400) : textSecondary.withValues(alpha: 0.6),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _message,
                  enabled: !_sending,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 4000,
                  textCapitalization: TextCapitalization.sentences,
                  style: AppFonts.uiStyle(fontSize: 15, color: textPrimary),
                  decoration: decoration(context.tr('feedback_message_hint')),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _contact,
                  enabled: !_sending,
                  maxLength: 200,
                  keyboardType: TextInputType.emailAddress,
                  style: AppFonts.uiStyle(fontSize: 15, color: textPrimary),
                  decoration: decoration(context.tr('feedback_contact_hint')),
                ),
                if (_failed) ...[
                  const SizedBox(height: 10),
                  Text(
                    context.tr('feedback_error'),
                    style: AppFonts.uiStyle(
                      fontSize: 14,
                      color: brightness == Brightness.dark
                          ? DesignTokens.primaryRedOnDark
                          : DesignTokens.primaryRed,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _canSend ? _send : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: DesignTokens.primaryRed,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                    ),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                        )
                      : Text(
                          context.tr('feedback_send'),
                          style: AppFonts.uiStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fragt jeden Nutzer einmal per Popup nach Feedback (wegklickbar).
///
/// Erscheint frühestens [delay] nach dem Start, nur nach abgeschlossenem Onboarding,
/// nur im Vordergrund und nie gleichzeitig mit einer Ankündigung (AnnouncementOverlay).
class FeedbackPrompt {
  FeedbackPrompt._();

  static const prefsKey = 'feedback_prompt_v1_shown';
  static const delay = Duration(seconds: 30);

  /// Wird vom AnnouncementOverlay gesetzt, solange eine Ankündigung sichtbar ist.
  static final announcementVisible = ValueNotifier<bool>(false);

  static bool _scheduled = false;

  @visibleForTesting
  static void resetForTest() => _scheduled = false;

  static void schedule(GlobalKey<NavigatorState> navigatorKey) {
    if (_scheduled) return;
    _scheduled = true;
    Timer(delay, () => _tryShow(navigatorKey, attempt: 0));
  }

  static Future<void> _tryShow(GlobalKey<NavigatorState> navigatorKey, {required int attempt}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(prefsKey) == true) return;
    if (!UserPreferencesService.instance.hasCompletedOnboarding()) return;

    final context = navigatorKey.currentContext;
    final inForeground = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (context == null || !inForeground || announcementVisible.value) {
      // Später erneut versuchen (max. ~10 Minuten in dieser Sitzung)
      if (attempt < 40) {
        Timer(const Duration(seconds: 15), () => _tryShow(navigatorKey, attempt: attempt + 1));
      }
      return;
    }

    await prefs.setBool(prefsKey, true);
    if (!context.mounted) return;
    final wantsFeedback = await showDialog<bool>(
      context: context,
      builder: (context) => const _FeedbackPromptDialog(),
    );
    final ctx = navigatorKey.currentContext;
    // Popup beantwortet → Karte in den Einstellungen nicht gleich hinterher zeigen
    if (ctx != null && ctx.mounted) _snoozeCard(ctx);
    if (wantsFeedback == true && ctx != null && ctx.mounted) {
      await showFeedbackSheet(ctx, source: FeedbackSource.prompt);
    }
  }
}

class _FeedbackPromptDialog extends StatelessWidget {
  const _FeedbackPromptDialog();

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Dialog(
      backgroundColor: DesignTokens.getCardBackground(brightness),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards)),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: DesignTokens.primaryRed.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.chat_bubble_rounded, color: DesignTokens.primaryRed, size: 28),
                ),
                const SizedBox(height: 16),
                Text(
                  context.tr('feedback_prompt_title'),
                  textAlign: TextAlign.center,
                  style: AppFonts.uiStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: DesignTokens.getTextPrimary(brightness),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('feedback_prompt_text'),
                  textAlign: TextAlign.center,
                  style: AppFonts.uiStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: DesignTokens.getTextSecondary(brightness),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: DesignTokens.primaryRed,
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                    ),
                  ),
                  child: Text(context.tr('feedback_prompt_yes')),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    context.tr('feedback_prompt_no'),
                    style: TextStyle(color: DesignTokens.getTextSecondary(brightness)),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              icon: Icon(Icons.close_rounded, color: DesignTokens.getTextSecondary(brightness)),
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ),
        ],
      ),
    );
  }
}
