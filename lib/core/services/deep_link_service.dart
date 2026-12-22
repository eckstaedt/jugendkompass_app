import 'dart:async';

import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';
import 'package:jugendkompass_app/domain/providers/post_provider.dart';
import 'package:jugendkompass_app/domain/providers/verse_provider.dart';
import 'package:jugendkompass_app/domain/providers/video_provider.dart';
import 'package:jugendkompass_app/domain/providers/message_provider.dart';
import 'package:jugendkompass_app/domain/providers/edition_provider.dart';
import 'package:jugendkompass_app/domain/providers/impulse_provider.dart';
import 'package:jugendkompass_app/domain/providers/poll_provider.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/presentation/screens/post/post_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/media/video_player_screen.dart';
import 'package:jugendkompass_app/presentation/screens/content/content_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/message/message_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/kiosk/edition_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/impulse/impulse_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/poll/poll_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_reading_plan_screen.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart'
    show kVideoPlayerRouteName;
import 'package:google_fonts/google_fonts.dart';
import 'package:jugendkompass_app/presentation/widgets/announcement/announcement_overlay.dart';
import 'package:url_launcher/url_launcher.dart';

/// Service for handling deep links from push notifications.
///
/// Maps content types and IDs to appropriate screen navigation.

/// The Bible reading plan is shown again (since 2.3.13). Its reminders are
/// local notifications (BiblePlanReminderService); the old server cron job
/// send-bible-plan-notifications stays off.
const bool kBiblePlanEnabled = true;

class DeepLinkService {
  static final DeepLinkService instance = DeepLinkService._internal();
  DeepLinkService._internal();

  /// Navigate to content based on notification data payload.
  ///
  /// Expected data structure (format 1):
  /// ```
  /// {
  ///   "contentType": "post" | "video" | "verse" | "impulse" | "message",
  ///   "contentId": "uuid-string"
  /// }
  /// ```
  ///
  /// Alternative format (format 2):
  /// ```
  /// {
  ///   "type": "post" | "video" | "verse" | "impulse" | "message",
  ///   "content_id": "uuid-string",
  ///   "entity_id": "uuid-string"  // optional
  /// }
  /// ```
  Future<void> handleNotificationTap({
    required BuildContext context,
    required WidgetRef ref,
    required Map<String, dynamic> data,
  }) async {
    debugPrint('[DeepLink] handleNotificationTap called with data: $data');

    // Support both formats
    String? contentType = data['contentType'] as String? ?? data['type'] as String?;
    String? contentId = data['contentId'] as String? ?? data['content_id'] as String? ?? data['entity_id'] as String?;

    debugPrint('[DeepLink] contentType: $contentType, contentId: $contentId');

    if (contentType == null) {
      debugPrint('[DeepLink] Missing contentType in data: $data');
      return;
    }

    // Announcements (admin → Popups → Push): window of the announcement, a
    // link, or the update window for an app older than its minimum version.
    final announcementId = data['announcementId'] as String?;
    switch (contentType.toLowerCase()) {
      case 'announcement_update':
        if (announcementId != null) {
          AnnouncementOverlay.present(announcementId, update: true);
        }
        return;
      case 'announcement':
        final url = Uri.tryParse(data['url'] as String? ?? '');
        if (url != null && url.hasScheme) {
          unawaited(launchUrl(url, mode: LaunchMode.externalApplication));
        } else if (announcementId != null) {
          AnnouncementOverlay.present(announcementId);
        }
        return;
    }

    // The Bible reading plan reminder has no associated content_id — it
    // simply opens the plan screen at the current day.
    if (contentType.toLowerCase() == 'bible_plan') {
      if (!kBiblePlanEnabled) return;
      _navigateToBibleReadingPlan(context);
      return;
    }

    if (contentId == null) {
      debugPrint('[DeepLink] Missing contentId in data: $data');
      return;
    }

    debugPrint('[DeepLink] Navigating to $contentType with id: $contentId');

    try {
      switch (contentType.toLowerCase()) {
        case 'post':
          await _navigateToPost(context, ref, contentId);
          break;
        case 'video':
          await _navigateToVideo(context, ref, contentId);
          break;
        case 'verse':
          await _navigateToVerse(context, ref, contentId);
          break;
        case 'message':
          await _navigateToMessage(context, ref, contentId);
          break;
        case 'edition':
          await _navigateToEdition(context, ref, contentId);
          break;
        case 'impulse':
          await _navigateToImpulse(context, ref, contentId);
          break;
        case 'poll':
          await _navigateToPoll(context, ref, contentId);
          break;
        default:
          debugPrint('[DeepLink] Unknown contentType: $contentType');
          // Fallback to generic content screen
          _navigateToContent(context, contentId);
      }
    } catch (e) {
      debugPrint('[DeepLink] Error navigating to content: $e');
    }
  }

  /// Navigate straight to the Bible reading plan screen (used by the daily
  /// 06:30 reminder push notification). The screen itself shows the current
  /// day by default.
  void _navigateToBibleReadingPlan(BuildContext context) {
    openBibleReadingPlan(context);
  }

  /// Navigate to a post detail screen.
  Future<void> _navigateToPost(
    BuildContext context,
    WidgetRef ref,
    String postId,
  ) async {
    // Notifications may reference either the post's own id or its content_id
    // (FK to the polymorphic `content` table), depending on the trigger
    // source. Try both to be safe.
    var post = await ref.read(postByIdProvider(postId).future);
    post ??= await ref.read(postByContentIdProvider(postId).future);

    if (post == null) {
      debugPrint('[DeepLink] Post not found: $postId');
      return;
    }

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PostDetailScreen(post: post!),
      ),
    );
  }

  /// Navigate to a video player screen.
  Future<void> _navigateToVideo(
    BuildContext context,
    WidgetRef ref,
    String videoId,
  ) async {
    final video = await ref.read(videoByAnyIdProvider(videoId).future);

    if (video == null) {
      final fallbackUrl = _extractVideoUrlFromIdentifier(videoId);
      if (fallbackUrl == null) {
        debugPrint('[DeepLink] Video not found: $videoId');
        return;
      }

      if (!context.mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          settings: const RouteSettings(name: kVideoPlayerRouteName),
          builder: (context) => VideoPlayerScreen(
            videoUrl: fallbackUrl,
            title: AppTranslations.t('video_type'),
            description: null,
            imageUrl: null,
            shareContentId: null,
          ),
        ),
      );
      return;
    }

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: kVideoPlayerRouteName),
        builder: (context) => VideoPlayerScreen(
          videoUrl: video.videoUrl,
          title: video.displayTitle,
          description: video.description,
          imageUrl: video.imageUrl,
          shareContentId: video.contentId.isNotEmpty ? video.contentId : video.id,
        ),
      ),
    );
  }

  String? _extractVideoUrlFromIdentifier(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    String decoded = trimmed;
    try {
      decoded = Uri.decodeComponent(trimmed);
    } catch (_) {}

    final uri = Uri.tryParse(decoded);
    if (uri == null || !uri.hasScheme) return null;

    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') {
      return decoded;
    }

    return null;
  }

  /// Navigate to a poll detail screen.
  Future<void> _navigateToPoll(
    BuildContext context,
    WidgetRef ref,
    String pollIdOrContentId,
  ) async {
    var poll = await ref.read(pollByIdProvider(pollIdOrContentId).future);
    poll ??= await ref.read(pollByContentIdProvider(pollIdOrContentId).future);

    if (poll == null) {
      debugPrint('[DeepLink] Poll not found: $pollIdOrContentId');
      return;
    }

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PollDetailScreen(poll: poll!),
      ),
    );
  }

  /// Navigate to verse of the day detail.
  /// Since verses are displayed on home screen, we can show a dialog or navigate to home.
  Future<void> _navigateToVerse(
    BuildContext context,
    WidgetRef ref,
    String verseId,
  ) async {
    // Notifications may reference either the verse's own id or its
    // content_id, depending on the trigger source. Try both to be safe.
    var verse = await ref.read(verseByIdProvider(verseId).future);
    verse ??= await ref.read(verseByContentIdProvider(verseId).future);

    if (verse == null) {
      debugPrint('[DeepLink] Verse not found: $verseId');
      return;
    }

    if (!context.mounted) return;

    // Show verse in a dialog since there's no dedicated verse detail screen
    showDialog(
      context: context,
      builder: (context) => _VerseDialog(verse: verse!),
    );
  }

  /// Navigate to a message detail screen.
  Future<void> _navigateToMessage(
    BuildContext context,
    WidgetRef ref,
    String contentId,
  ) async {
    debugPrint('[DeepLink] _navigateToMessage called with contentId: $contentId');

    // Fetch message data by content_id (not by message id)
    // Shared links normally carry the content_id, but fall back to the
    // message's own id (used when a message has no content row).
    var message = await ref.read(messageByContentIdProvider(contentId).future);
    if (message == null && int.tryParse(contentId) != null) {
      message = await ref.read(messageDetailProvider(contentId).future);
    }

    if (message == null) {
      debugPrint('[DeepLink] Message not found for contentId: $contentId');
      return;
    }

    if (!context.mounted) return;

    debugPrint('[DeepLink] Pushing MessageDetailScreen');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => MessageDetailScreen(message: message!),
      ),
    );
  }

  /// Navigate to an edition (Ausgabe) detail screen.
  Future<void> _navigateToEdition(
    BuildContext context,
    WidgetRef ref,
    String editionId,
  ) async {
    final editionAsync = ref.read(editionDetailProvider(editionId).future);
    final edition = await editionAsync;

    if (edition == null) {
      debugPrint('[DeepLink] Edition not found: $editionId');
      return;
    }

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => EditionDetailScreen(edition: edition),
      ),
    );
  }

  /// Navigate to an impulse detail screen.
  Future<void> _navigateToImpulse(
    BuildContext context,
    WidgetRef ref,
    String impulseId,
  ) async {
    // Notifications may reference either the impulse's own id or its
    // content_id, depending on the trigger source. Try both to be safe.
    var impulse = await ref.read(impulseDetailProvider(impulseId).future);
    impulse ??= await ref.read(impulseByContentIdProvider(impulseId).future);

    if (impulse == null) {
      debugPrint('[DeepLink] Impulse not found: $impulseId');
      return;
    }

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ImpulseDetailScreen(impulse: impulse!),
      ),
    );
  }

  /// Navigate to generic content detail screen.
  void _navigateToContent(BuildContext context, String contentId) {
    debugPrint('[DeepLink] _navigateToContent called with contentId: $contentId');

    if (!context.mounted) {
      debugPrint('[DeepLink] Context not mounted, cannot navigate');
      return;
    }

    debugPrint('[DeepLink] Pushing ContentDetailScreen');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => ContentDetailScreen(contentId: contentId),
      ),
    );
    debugPrint('[DeepLink] ContentDetailScreen push completed');
  }
}

/// Dialog to display verse of the day when tapped from notification.
class _VerseDialog extends ConsumerWidget {
  final VerseModel verse;

  const _VerseDialog({required this.verse});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final translate = ref.watch(stringTranslatorProvider);

    // The verse is already localized from verseByIdProvider
    // which uses verse_repository.dart's getVerseById that should use localized data
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(32),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              translate('Tagesvers'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              verse.verse,
              style: GoogleFonts.merriweather(
                textStyle: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.6,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '— ${verse.reference}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(translate('Schließen')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
