import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:jugendkompass_app/domain/providers/read_fresh.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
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
    show kEditionDetailRouteName, kFeedbackChatRouteName, kVideoPlayerRouteName;
import 'package:jugendkompass_app/domain/providers/feedback_threads_provider.dart';
import 'package:jugendkompass_app/presentation/screens/profile/feedback_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:jugendkompass_app/presentation/widgets/announcement/announcement_overlay.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/domain/providers/story_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/fade_page_route.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show kStoryRouteName;
import 'package:jugendkompass_app/presentation/screens/story/story_screen.dart';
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

    // The team answered a feedback: its chat, with the list below it.
    if (contentType.toLowerCase() == 'feedback') {
      _navigateToFeedback(context, ref, data['feedbackId'] as String?);
      return;
    }

    // Push of a story. It carries no contentId (see send-story-push).
    final storyId = data['storyId'] as String?;
    if (storyId != null) {
      await _navigateToStory(context, ref, storyId);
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
      AppToast.show(ErrorView.friendly(e), kind: AppToastKind.error);
    }
  }

  void _showError(String key) => AppToast.show(AppTranslations.t(key), kind: AppToastKind.error);

  /// Navigate straight to the Bible reading plan screen (used by the daily
  /// 06:30 reminder push notification). The screen itself shows the current
  /// day by default.
  void _navigateToBibleReadingPlan(BuildContext context) {
    openBibleReadingPlan(context);
  }

  void _navigateToFeedback(BuildContext context, WidgetRef ref, String? id) {
    ref.invalidate(feedbackThreadsProvider); // the reply is newer than the list
    final navigator = Navigator.of(context);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()));
    if (id == null || id.isEmpty) return;
    navigator.push(MaterialPageRoute<void>(
      settings: const RouteSettings(name: kFeedbackChatRouteName),
      builder: (_) => FeedbackChatScreen(threadId: id),
    ));
  }

  /// Opens the story in its circle; from there it goes on as usual.
  Future<void> _navigateToStory(BuildContext context, WidgetRef ref, String id) async {
    final loadedBefore = ref.read(storiesProvider.notifier).loadedAt;
    ref.invalidate(storiesProvider); // the story is newer than the list
    final state = await ref.read(storiesProvider.future);
    if (!context.mounted) return;

    final groups = StoryGroup.from(state.stories, state.seen);
    final group = groups.indexWhere((g) => g.stories.any((s) => s.id == id));
    if (group < 0) {
      final offline = ref.read(storiesProvider.notifier).loadedAt == loadedBefore;
      _showError(offline ? 'story_load_error' : 'story_expired');
      return;
    }
    Navigator.of(context)
      ..popUntil((route) => route.settings.name != kStoryRouteName) // never two on top of each other
      ..push(FadePageRoute<void>(
        settings: const RouteSettings(name: kStoryRouteName),
        builder: (_) => StoryScreen(groups: groups, initialGroup: group, initialStory: id, seen: state.seen),
      ));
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
    var post = await readFresh(ref, postByIdProvider(postId));
    post ??= await readFresh(ref, postByContentIdProvider(postId));

    if (post == null) {
      debugPrint('[DeepLink] Post not found: $postId');
      _showError('content_not_found');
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
    final video = await readFresh(ref, videoByAnyIdProvider(videoId));

    if (video == null) {
      final fallbackUrl = _extractVideoUrlFromIdentifier(videoId);
      if (fallbackUrl == null) {
        debugPrint('[DeepLink] Video not found: $videoId');
        _showError('content_not_found');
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
    var poll = await readFresh(ref, pollByIdProvider(pollIdOrContentId));
    poll ??= await readFresh(ref, pollByContentIdProvider(pollIdOrContentId));

    if (poll == null) {
      debugPrint('[DeepLink] Poll not found: $pollIdOrContentId');
      _showError('content_not_found');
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
    var verse = await readFresh(ref, verseByIdProvider(verseId));
    verse ??= await readFresh(ref, verseByContentIdProvider(verseId));

    if (verse == null) {
      debugPrint('[DeepLink] Verse not found: $verseId');
      _showError('content_not_found');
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
    // A number is never a content_id: the database would refuse it.
    final message = int.tryParse(contentId) != null
        ? await readFresh(ref, messageDetailProvider(contentId))
        : await readFresh(ref, messageByContentIdProvider(contentId));

    if (message == null) {
      debugPrint('[DeepLink] Message not found for contentId: $contentId');
      _showError('content_not_found');
      return;
    }

    if (!context.mounted) return;

    debugPrint('[DeepLink] Pushing MessageDetailScreen');
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => MessageDetailScreen(message: message),
      ),
    );
  }

  /// Navigate to an edition (Ausgabe) detail screen.
  Future<void> _navigateToEdition(
    BuildContext context,
    WidgetRef ref,
    String editionId,
  ) async {
    final editionAsync = readFresh(ref, editionDetailProvider(editionId));
    final edition = await editionAsync;

    if (edition == null) {
      debugPrint('[DeepLink] Edition not found: $editionId');
      _showError('content_not_found');
      return;
    }

    if (!context.mounted) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        settings: const RouteSettings(name: kEditionDetailRouteName),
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
    var impulse = await readFresh(ref, impulseDetailProvider(impulseId));
    impulse ??= await readFresh(ref, impulseByContentIdProvider(impulseId));

    if (impulse == null) {
      debugPrint('[DeepLink] Impulse not found: $impulseId');
      _showError('content_not_found');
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
    return AppDialog(
      icon: Icons.auto_stories_rounded,
      title: translate('Tagesvers'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            verse.verse,
            textAlign: TextAlign.center,
            style: GoogleFonts.merriweather(
              textStyle: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            verse.reference,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: DesignTokens.getTextSecondary(theme.brightness),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      primaryLabel: translate('Schließen'),
      onPrimary: () => Navigator.of(context).pop(),
    );
  }
}
