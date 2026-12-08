import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:jugendkompass_app/data/models/message_model.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/services/content_share_service.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/domain/providers/post_view_count_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:jugendkompass_app/presentation/widgets/common/html_inline_image.dart';
import 'package:jugendkompass_app/presentation/widgets/common/like_button.dart';
import 'package:jugendkompass_app/presentation/widgets/audio/content_audio_button.dart';
import 'package:intl/intl.dart';

class MessageDetailScreen extends ConsumerStatefulWidget {
  final MessageModel message;

  const MessageDetailScreen({super.key, required this.message});

  @override
  ConsumerState<MessageDetailScreen> createState() => _MessageDetailScreenState();
}

class _MessageDetailScreenState extends ConsumerState<MessageDetailScreen> {
  @override
  void initState() {
    super.initState();
    // Mark message as read when screen opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(readHistoryProvider.notifier).markAsRead(
        widget.message.id,
        ReadContentType.message,
        title: HtmlUtils.stripHtml(widget.message.displayTitle),
        imageUrl: widget.message.imageUrl,
      );
    });
  }

  String _formatViewCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M Aufrufe';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}k Aufrufe';
    return '$count Aufrufe';
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final dateFormat = DateFormat('dd. MMMM yyyy, HH:mm', 'de_DE');
    final textColor = DesignTokens.getTextPrimary(brightness);
    final textSecondary = DesignTokens.getTextSecondary(brightness);
    final isInCollection = ref.watch(collectionProvider).any(
          (item) => item.id == message.id && item.type == CollectionItemType.message,
        );

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Text(
          HtmlUtils.stripHtml(message.displayTitle),
          style: AppFonts.uiStyle(fontWeight: FontWeight.w600),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: context.tr('share'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              ContentShareService.shareContent(
                contentType: 'message',
                contentId: message.contentId ?? message.id,
                title: HtmlUtils.stripHtml(message.displayTitle),
                intro: context.tr('share_intro_message'),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: GestureDetector(
                onTap: () {
                  final collectionItem = CollectionItem(
                    id: message.id,
                    title: HtmlUtils.stripHtml(message.displayTitle),
                    description: HtmlUtils.stripAndTruncate(message.message, maxLength: 200),
                    imageUrl: message.imageUrl,
                    type: CollectionItemType.message,
                    savedAt: DateTime.now(),
                  );
                  ref.read(collectionProvider.notifier).toggleCollection(collectionItem);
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
      body: SingleChildScrollView(
        padding: EdgeInsets.all(DesignTokens.paddingHorizontal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image if available
            if (message.imageUrl != null && message.imageUrl!.isNotEmpty) ...[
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
                    imageUrl: message.imageUrl!,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ))),
              ),
              const SizedBox(height: 20),
            ],
            // Title if available
            if (message.title != null && message.title!.isNotEmpty) ...[
              Text(
                message.title!,
                style: AppFonts.uiStyle(
                  textStyle: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            // Date + live view count
            Row(
              children: [
                Text(
                  dateFormat.format(message.createdAt),
                  style: AppFonts.uiStyle(
                    textStyle: theme.textTheme.bodySmall?.copyWith(
                      color: textSecondary,
                    ),
                  ),
                ),
                Consumer(
                  builder: (context, ref, _) {
                    final viewCountAsync = ref.watch(postViewCountProvider(message.id));
                    return viewCountAsync.whenOrNull(
                      data: (count) => count == 0
                          ? const SizedBox.shrink()
                          : Text(
                              ' · ${_formatViewCount(count)}',
                              style: AppFonts.uiStyle(
                                textStyle: theme.textTheme.bodySmall?.copyWith(
                                  color: textSecondary,
                                ),
                              ),
                            ),
                    ) ?? const SizedBox.shrink();
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            LikeButton(contentId: message.id, contentType: 'message'),
            // Audio zur Kurznachricht (optional)
            if (message.hasAudio) ...[
              const SizedBox(height: 16),
              ContentAudioButton(
                audioId: 'message-${message.id}',
                url: message.audioUrl!,
                title: HtmlUtils.stripHtml(message.displayTitle),
                imageUrl: message.imageUrl,
                label: context.tr('listen_to_message'),
              ),
            ],
            const SizedBox(height: 16),
            // Message body rendered as HTML (images in the text are shown
            // in their original aspect ratio)
            Html(
              data: message.message,
              extensions: [htmlInlineImageExtension()],
              style: {
                "body": Style(
                  margin: Margins.zero,
                  padding: HtmlPaddings.zero,
                  fontSize: FontSize(16),
                  lineHeight: LineHeight(1.6),
                  color: textColor,
                ),
                "p": Style(
                  margin: Margins.only(bottom: 12),
                  padding: HtmlPaddings.zero,
                  color: textColor,
                ),
                "span": Style(
                  color: textColor,
                ),
                "div": Style(
                  color: textColor,
                ),
                "a": Style(
                  color: DesignTokens.primaryRed,
                  textDecoration: TextDecoration.underline,
                ),
                "*": Style(
                  color: textColor,
                ),
              },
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
      ),
    );
  }
}
