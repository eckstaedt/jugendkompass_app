import 'package:jugendkompass_app/data/services/year_stats_service.dart';
import 'package:jugendkompass_app/presentation/widgets/common/html_inline_image.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'dart:async';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:jugendkompass_app/core/utils/localized_format.dart';
import 'package:jugendkompass_app/domain/providers/post_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/swipe_pager.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show currentAudioNotifier;
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:jugendkompass_app/presentation/widgets/common/reading_progress_bar.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/content_share_service.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/domain/providers/post_view_count_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/like_button.dart';


class PostDetailScreen extends ConsumerStatefulWidget {
  final PostModel post;

  const PostDetailScreen({
    super.key,
    required this.post,
  });

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(OfflineArticleService.instance.remember(widget.post));
    // Mark post as read when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(readHistoryProvider.notifier).markAsRead(
        widget.post.id,
        ReadContentType.post,
        title: HtmlUtils.stripHtml(widget.post.title),
        imageUrl: widget.post.imageUrl,
      );
      YearStatsService.instance.topics(
          widget.post.categoryNames ?? [if (widget.post.categoryName != null) widget.post.categoryName!]);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Articles of the same edition, for swiping to the next/previous one
    final editionId = widget.post.editionId;
    final siblings = editionId == null
        ? const <PostModel>[]
        : (ref.watch(postsByEditionProvider(editionId)).valueOrNull ?? const <PostModel>[]);
    final pos = siblings.indexWhere((x) => x.id == widget.post.id);

    final post = widget.post;
    final theme = Theme.of(context);
    final hasAudio = post.audioId != null;
    ref.watch(languageProvider);
    final isInCollection = ref.watch(collectionProvider).any(
          (item) => item.id == post.id && item.type == CollectionItemType.post,
        );

    final displayTitle = post.title;
    final displayBody = post.body;

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Text(
          HtmlUtils.stripHtml(displayTitle),
          style: AppFonts.uiStyle(fontWeight: FontWeight.w600),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        // Appears once the (square) cover has scrolled out of view.
        bottom: ReadingProgressBar(
          controller: _scrollController,
          revealAfter: post.imageUrl != null
              ? (MediaQuery.sizeOf(context).width - 2 * DesignTokens.paddingHorizontal) * 0.8
              : 24,
        ),
        actions: [
          IconButton(
            tooltip: context.tr('share'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              ContentShareService.shareContent(
                contentType: 'post',
                contentId: post.contentId ?? post.id,
                title: HtmlUtils.stripHtml(displayTitle),
                intro: context.tr('share_intro_article'),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: GestureDetector(
                onTap: () {
                  final item = CollectionItem(
                    id: post.id,
                    title: HtmlUtils.stripHtml(displayTitle),
                    description: HtmlUtils.stripAndTruncate(displayBody, maxLength: 200),
                    imageUrl: post.imageUrl,
                    type: CollectionItemType.post,
                    author: post.categoryName,
                    savedAt: DateTime.now(),
                  );
                  ref.read(collectionProvider.notifier).toggleCollection(item);
                },
                child: Icon(
                  isInCollection ? Icons.bookmark : Icons.bookmark_outline,
                  size: 24,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SwipePager(
        hintKey: 'edition_article',
        onNext: pos >= 0 && pos + 1 < siblings.length
            ? () => replaceWithSlide(context, PostDetailScreen(post: siblings[pos + 1]), fromRight: true)
            : null,
        onPrevious: pos > 0
            ? () => replaceWithSlide(context, PostDetailScreen(post: siblings[pos - 1]), fromRight: false)
            : null,
        child: SingleChildScrollView(
        controller: _scrollController,
        padding: EdgeInsets.all(DesignTokens.paddingHorizontal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image if available
            if (post.imageUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                // Square (1:1) cover, like the cards in the lists.
                child: Align(
                  // 1:1 cover a bit smaller, so the text starts higher
                  child: FractionallySizedBox(
                  widthFactor: 0.8,
                  child: AspectRatio(
                  aspectRatio: 1,
                  child: CorsNetworkImage(
                    imageUrl: post.imageUrl!,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ))),
              ),
              const SizedBox(height: 20),
            ],
            // Title
            Text(
              HtmlUtils.stripHtml(displayTitle),
              style: AppFonts.uiStyle(
                textStyle: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Meta information
            Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      // Category/tag badges
                          if ((post.categoryNames ?? []).isNotEmpty)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: post.categoryNames!
                                  .map(
                                    (tag) => Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(DesignTokens.radiusBadges),
                                      ),
                                      child: Text(
                                        tag.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: theme.colorScheme.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            )
                          else if (post.categoryName != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(DesignTokens.radiusBadges),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.label,
                                    size: 16,
                                    color: theme.colorScheme.onPrimaryContainer,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    post.categoryName!.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                      // Audio badge
                      if (hasAudio)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: DesignTokens.getMediaTagBackground(theme.brightness),
                            borderRadius: BorderRadius.circular(DesignTokens.radiusBadges),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.headphones,
                                size: 16,
                                color: DesignTokens.getMediaTagText(theme.brightness),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'AUDIO',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: DesignTokens.getMediaTagText(theme.brightness),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),

                  // Reading time + live view count
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _calculateReadingTime(displayBody),
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      // View count badge (only when post has a content_id to track by)
                      if (post.id.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Consumer(
                          builder: (context, ref, _) {
                            final viewCountAsync = ref.watch(postViewCountProvider(post.id));
                            return viewCountAsync.when(
                              data: (count) => Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.visibility_outlined,
                                    size: 14,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    LocalizedFormat.views(count),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              loading: () => const SizedBox.shrink(),
                              error: (_, _) => const SizedBox.shrink(),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  LikeButton(contentId: post.id, contentType: 'post'),

                  // Audio play / pause button
                  if (hasAudio) ...[
                    const SizedBox(height: 24),
                    Consumer(
                      builder: (context, ref, _) {
                        final current = ref.watch(currentAudioProvider);
                        final isPlaying = ref.watch(isPlayingProvider);
                        final isThisAudio =
                            current != null && current.id == post.audioId;
                        final isThisPlaying = isThisAudio && isPlaying;

                        return Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  if (isThisPlaying) {
                                    // Pause via audioService
                                    await ref
                                        .read(audioServiceProvider)
                                        .pause();
                                  } else if (isThisAudio) {
                                    // Resume same audio
                                    await ref
                                        .read(audioServiceProvider)
                                        .resume();
                                  } else {
                                    // Load + play this article's audio
                                    await _playAudio(context, ref);
                                  }
                                },
                                icon: Icon(
                                  isThisPlaying
                                      ? Icons.pause
                                      : Icons.play_arrow,
                                ),
                                label: Text(
                                  isThisPlaying
                                      ? context.tr('pause')
                                      : isThisAudio
                                          ? context.tr('continue_listening')
                                          : context.tr('listen_to_article'),
                                ),
                                style: FilledButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Add to queue button (icon only)
                            FilledButton(
                              onPressed: () => _addToQueue(context, ref),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.all(16),
                                backgroundColor: theme.colorScheme.secondaryContainer,
                                foregroundColor: theme.colorScheme.onSecondaryContainer,
                                minimumSize: const Size(56, 56),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Icon(Icons.playlist_add),
                            ),
                          ],
                        );
                      },
                    ),
                  ],

                  const SizedBox(height: 32),

                  // HTML Content
                  Html(
                    data: displayBody,
                    style: {
                      "body": Style(
                        margin: Margins.zero,
                        padding: HtmlPaddings.zero,
                        fontSize: FontSize(18),
                        lineHeight: const LineHeight(1.8),
                        color: theme.colorScheme.onSurface,
                      ),
                      "p": Style(
                        margin: Margins.only(bottom: 16),
                        fontSize: FontSize(18),
                        lineHeight: const LineHeight(1.8),
                      ),
                      "h1": Style(
                        fontSize: FontSize(28),
                        fontWeight: FontWeight.bold,
                        margin: Margins.only(bottom: 12, top: 24),
                      ),
                      "h2": Style(
                        fontSize: FontSize(24),
                        fontWeight: FontWeight.bold,
                        margin: Margins.only(bottom: 10, top: 20),
                      ),
                      "h3": Style(
                        fontSize: FontSize(20),
                        fontWeight: FontWeight.bold,
                        margin: Margins.only(bottom: 8, top: 16),
                      ),
                      "a": Style(
                        color: theme.colorScheme.primary,
                        textDecoration: TextDecoration.underline,
                      ),
                      "ul": Style(
                        margin: Margins.only(left: 20, bottom: 16),
                      ),
                      "ol": Style(
                        margin: Margins.only(left: 20, bottom: 16),
                      ),
                      "li": Style(
                        margin: Margins.only(bottom: 8),
                      ),
                      "blockquote": Style(
                        margin: Margins.only(left: 16, top: 16, bottom: 16),
                        padding: HtmlPaddings.only(left: 16),
                        border: Border(
                          left: BorderSide(
                            color: theme.colorScheme.primary,
                            width: 4,
                          ),
                        ),
                        fontStyle: FontStyle.italic,
                      ),
                      "strong": Style(
                        fontWeight: FontWeight.bold,
                      ),
                      "em": Style(
                        fontStyle: FontStyle.italic,
                      ),
                    },
                    extensions: [htmlInlineImageExtension(coverUrl: post.imageUrl, hideBroken: true)],
                  ),

            Consumer(
              builder: (context, ref, _) {
                final hasAudio = ref.watch(currentAudioProvider) != null;
                return SizedBox(
                  height: hasAudio
                      ? DesignTokens.overlayPaddingWithMiniPlayer
                      : DesignTokens.overlayPaddingBase,
                );
              },
            ),
          ],
        ),
      )),
    );
  }

  /// Calculate reading time from HTML content
  /// Assumes average reading speed of 200 words per minute
  String _calculateReadingTime(String htmlContent) {
    // Remove HTML tags
    final text = htmlContent.replaceAll(RegExp(r'<[^>]*>'), ' ');

    // Count words (split by whitespace and filter empty strings)
    final words = text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;

    // Calculate reading time (200 words per minute)
    final minutes = (words / 200).ceil();

    return LocalizedFormat.readingTime(minutes);
  }

  /// Play audio for this post
  Future<void> _playAudio(BuildContext context, WidgetRef ref) async {
    if (widget.post.audioId == null) return;

    try {
      // Fetch the audio
      // Saved in the app: works offline too.
      final audio = OfflineAudioService.instance.savedById(widget.post.audioId!) ??
          await ref.read(audioRepositoryProvider).getAudioById(widget.post.audioId!);

      if (audio == null) {
        if (context.mounted) {
          SnackBarUtils.showError(context, AppTranslations.t('audio_not_found'));
        }
        return;
      }

      // Enrich audio with the current post's metadata so the mini bar
      // always shows the correct title and thumbnail image.
      final enrichedAudio = audio.copyWith(
        title: audio.title?.isNotEmpty == true ? audio.title : widget.post.title,
        thumbnailUrl: audio.imageUrl?.isNotEmpty == true
            ? audio.imageUrl
            : widget.post.imageUrl,
      );

      // Update providers immediately so the mini player bar appears instantly
      ref.read(audioQueueProvider.notifier).state = [enrichedAudio];
      ref.read(currentQueueIndexProvider.notifier).state = 0;
      ref.read(currentAudioProvider.notifier).state = enrichedAudio;
      currentAudioNotifier.value = enrichedAudio;
      markAudioAsListened(ref, enrichedAudio);

      // Start playback (setQueue calls playAudio internally)
      final audioService = ref.read(audioServiceProvider);
      await audioService.setQueue([enrichedAudio], startIndex: 0);
    } catch (e) {
      if (context.mounted) {
        SnackBarUtils.showError(context, AppTranslations.t('error_playing'));
      }
    }
  }

  /// Add audio to queue
  Future<void> _addToQueue(BuildContext context, WidgetRef ref) async {
    if (widget.post.audioId == null) return;

    try {
      // Fetch the audio
      // Saved in the app: works offline too.
      final audio = OfflineAudioService.instance.savedById(widget.post.audioId!) ??
          await ref.read(audioRepositoryProvider).getAudioById(widget.post.audioId!);

      if (audio == null) {
        if (context.mounted) {
          SnackBarUtils.showError(context, AppTranslations.t('audio_not_found'));
        }
        return;
      }

      // Enrich audio with the current post's metadata
      final enrichedAudio = audio.copyWith(
        title: audio.title?.isNotEmpty == true ? audio.title : widget.post.title,
        thumbnailUrl: audio.imageUrl?.isNotEmpty == true
            ? audio.imageUrl
            : widget.post.imageUrl,
      );

      // Add to queue
      final added = enqueueAudio(ref, enrichedAudio);

      if (context.mounted) {
        SnackBarUtils.show(
          context,
          '${HtmlUtils.stripHtml(widget.post.title)} ${context.tr('added_to_queue')}',
          duration: const Duration(seconds: 2),
          backgroundColor: Colors.green,
          topPosition: false,
        );
      }
      await added;
    } catch (e) {
      if (context.mounted) {
        SnackBarUtils.showError(context, context.tr('error_playing'));
      }
    }
  }
}
