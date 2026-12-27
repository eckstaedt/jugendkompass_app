import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/deep_link_service.dart';
import 'package:jugendkompass_app/core/services/force_update_service.dart';
import 'package:jugendkompass_app/data/models/app_announcement_model.dart';
import 'package:jugendkompass_app/data/repositories/announcement_repository.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/feedback/feedback_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

/// Wraps the whole app (inside `MaterialApp.builder`) and shows the currently
/// active remote announcement (Supabase table `app_announcements`) as a
/// full-screen overlay on app start and whenever the app returns to the
/// foreground – or right away when a push of it is tapped ([present]).
///
/// Two variants: the normal window (button leads to the announcement's
/// target), and – when the app is older than the announcement's minimum
/// version – the update window (button opens the store).
class AnnouncementOverlay extends ConsumerStatefulWidget {
  const AnnouncementOverlay({
    super.key,
    required this.child,
    this.repository,
    this.navigatorKey,
  });

  final Widget child;

  /// Injectable for tests; defaults to the Supabase-backed repository.
  final AnnouncementRepository? repository;

  /// The app's navigator, used to open the announcement's target.
  final GlobalKey<NavigatorState>? navigatorKey;

  static final ValueNotifier<({String id, bool update})?> _requests =
      ValueNotifier(null);

  /// Shows announcement [id] now (tapped push). [update] = show the update
  /// window even if the version check would not.
  static void present(String id, {bool update = false}) =>
      _requests.value = (id: id, update: update);

  static bool Function()? _onBack;

  /// Android back button while an announcement is open. It lies above the
  /// Navigator, so the app asks here first (`_AppState.didPopRoute`).
  /// False = nothing open, the Navigator handles it.
  static bool handleBack() => _onBack?.call() ?? false;

  @override
  ConsumerState<AnnouncementOverlay> createState() =>
      _AnnouncementOverlayState();
}

class _AnnouncementOverlayState extends ConsumerState<AnnouncementOverlay>
    with WidgetsBindingObserver {
  late final AnnouncementRepository _repository =
      widget.repository ?? AnnouncementRepository();
  AppAnnouncement? _announcement;
  bool _outdated = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AnnouncementOverlay._requests.addListener(_onRequest);
    AnnouncementOverlay._onBack = _handleBack;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AnnouncementOverlay._requests.value != null) {
        _onRequest();
      } else {
        _check();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AnnouncementOverlay._requests.removeListener(_onRequest);
    if (AnnouncementOverlay._onBack == _handleBack) AnnouncementOverlay._onBack = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  bool _handleBack() {
    final a = _announcement;
    if (a == null) return false;
    if (a.dismissible) {
      unawaited(_dismiss());
    } else {
      SystemNavigator.pop(); // cannot be closed: leave the app, as usual
    }
    return true;
  }

  /// On newer Android versions the system only asks the app when told so.
  void _catchBack(bool open) => SystemNavigator.setFrameworkHandlesBack(
      open || (widget.navigatorKey?.currentState?.canPop() ?? false));

  /// Closed since the app started: not again on every return to the app.
  final _closed = <String>{};

  Future<void> _check() async {
    if (_checking || _announcement != null) return;
    _checking = true;
    try {
      final language = ref.read(languageProvider).locale.languageCode;
      final a = await _repository.fetchAnnouncementToShow(language);
      if (!mounted || a == null || _closed.contains(a.id)) return;
      await _show(a, update: false);
    } finally {
      _checking = false;
    }
  }

  Future<void> _onRequest() async {
    final request = AnnouncementOverlay._requests.value;
    if (request == null) return;
    AnnouncementOverlay._requests.value = null;
    final language = ref.read(languageProvider).locale.languageCode;
    final a = await _repository.fetchById(request.id, language);
    if (!mounted || a == null) return;
    await _show(a, update: request.update);
  }

  Future<void> _show(AppAnnouncement a, {required bool update}) async {
    final version = await AnnouncementRepository.installedVersion();
    if (!mounted) return;
    if (a.imageUrl != null && !a.imageUrl!.startsWith('asset:')) {
      // Warm the cache so the image appears together with the text.
      try {
        await precacheImage(NetworkImage(a.imageUrl!), context);
      } catch (_) {}
      if (!mounted) return;
    }
    setState(() {
      _announcement = a;
      _outdated = update || a.isOutdatedFor(version);
    });
    _catchBack(true);
    FeedbackPrompt.announcementVisible.value = true;
  }

  Future<void> _dismiss() async {
    final a = _announcement;
    if (a == null) return;
    _closed.add(a.id);
    setState(() => _announcement = null);
    _catchBack(false);
    FeedbackPrompt.announcementVisible.value = false;
    if (a.showOnce) await _repository.markDismissed(a.id);
  }

  /// Main button: update, or open the target.
  Future<void> _primary() async {
    final a = _announcement;
    if (a == null) return;
    if (_outdated) {
      await ForceUpdateService.instance.startUpdate();
      if (a.dismissible) await _dismiss();
      return;
    }
    if (a.dismissible) await _dismiss();
    if (a.actionType == 'url') {
      final uri = Uri.tryParse(a.actionId ?? '');
      if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
      return;
    }
    final navContext = widget.navigatorKey?.currentContext;
    if (navContext == null || !navContext.mounted) return;
    await DeepLinkService.instance.handleNotificationTap(
      context: navContext,
      ref: ref,
      data: {'contentType': a.actionType, 'contentId': ?a.actionId},
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _announcement;
    final language = ref.watch(languageProvider).locale.languageCode;
    String? primaryLabel;
    var primaryAction = false;
    if (a != null) {
      if (_outdated) {
        primaryLabel = context.tr('announcement_update_button');
        primaryAction = true;
      } else if (a.hasAction && (a.dismissible || a.actionType == 'url')) {
        primaryLabel =
            a.localizedButtonLabel(language) ?? context.tr('announcement_open');
        primaryAction = true;
      } else if (a.dismissible) {
        primaryLabel = context.tr('announcement_ok');
      }
    }
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: a == null
                ? const SizedBox.shrink()
                : _AnnouncementView(
                    key: ValueKey('${a.id}-$_outdated'),
                    announcement: a,
                    title: _outdated
                        ? a.localizedOutdatedTitle(language) ??
                            context.tr('announcement_update_title')
                        : a.localizedTitle(language),
                    message: _outdated
                        ? a.localizedOutdatedMessage(language) ??
                            context.tr('announcement_update_message')
                        : a.localizedMessage(language),
                    primaryLabel: primaryLabel,
                    onPrimary: primaryLabel == null
                        ? null
                        : (primaryAction ? _primary : _dismiss),
                    secondaryLabel: primaryAction && a.dismissible
                        ? context.tr('announcement_later')
                        : null,
                    onClose: a.dismissible ? _dismiss : null,
                  ),
          ),
        ),
      ],
    );
  }
}

class _AnnouncementView extends StatelessWidget {
  const _AnnouncementView({
    super.key,
    required this.announcement,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onClose,
  });

  final AppAnnouncement announcement;
  final String title;
  final String message;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final imageUrl = announcement.imageUrl;

    // The image keeps its original aspect ratio (never cropped or
    // stretched); it is only scaled down to fit the width and at most ~45 %
    // of the screen height.
    Widget? image;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      image = imageUrl.startsWith('asset:')
          ? Image.asset(imageUrl.substring('asset:'.length), fit: BoxFit.contain)
          : Image.network(
              imageUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            );
    }
    final maxImageHeight = MediaQuery.sizeOf(context).height * 0.45;

    return Material(
      color: DesignTokens.getAppBackground(brightness),
      child: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 64, 24, 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (image != null)
                        ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: maxImageHeight),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                                DesignTokens.radiusMiddleContainers),
                            child: image,
                          ),
                        ),
                      if (image != null) const SizedBox(height: 32),
                      WholeWordText(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall!.copyWith(
                              fontWeight: FontWeight.w700,
                              color: DesignTokens.getTextPrimary(brightness),
                            ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              height: 1.5,
                              color: DesignTokens.getTextSecondary(brightness),
                            ),
                      ),
                      if (primaryLabel != null && onPrimary != null) ...[
                        const SizedBox(height: 32),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: onPrimary,
                            style: FilledButton.styleFrom(
                              backgroundColor: DesignTokens.primaryRed,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                    DesignTokens.radiusButtons),
                              ),
                            ),
                            child: Text(
                              primaryLabel!,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (secondaryLabel != null && onClose != null) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: onClose,
                          child: Text(
                            secondaryLabel!,
                            style: TextStyle(
                              fontSize: 15,
                              color: DesignTokens.getTextSecondary(brightness),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (onClose != null)
              PositionedDirectional(
                top: 8,
                end: 8,
                // No `tooltip`: this widget lives in MaterialApp.builder,
                // above the Navigator, so there is no Overlay for it.
                child: Semantics(
                  button: true,
                  label: context.tr('close'),
                  child: IconButton(
                    onPressed: onClose,
                    iconSize: 28,
                    icon: Icon(
                      Icons.close,
                      color: DesignTokens.getTextPrimary(brightness),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
