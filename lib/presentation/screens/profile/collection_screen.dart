import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/domain/providers/read_fresh.dart';
import 'package:jugendkompass_app/presentation/widgets/common/app_dialog.dart';
import 'package:jugendkompass_app/core/localization/localization_extension.dart';
import 'package:flutter/material.dart';
import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/favorite_verse.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_chapter_reader.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_reading_plan_screen.dart'
    show FavoriteVerseCard;
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/domain/providers/post_provider.dart';
import 'package:jugendkompass_app/domain/providers/impulse_provider.dart';
import 'package:jugendkompass_app/domain/providers/edition_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart'
    show kEditionDetailRouteName, kVideoPlayerRouteName;
import 'package:jugendkompass_app/presentation/screens/post/post_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/impulse/impulse_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/kiosk/edition_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/media/video_player_screen.dart';
import 'package:jugendkompass_app/presentation/screens/message/message_detail_screen.dart';
import 'package:jugendkompass_app/domain/providers/message_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:jugendkompass_app/presentation/widgets/common/design_system_widgets.dart';

class CollectionScreen extends ConsumerWidget {
  const CollectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(languageProvider);
    final translate = ref.watch(stringTranslatorProvider);
    final collectionItems = ref.watch(collectionProvider);
    final theme = Theme.of(context);

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Text('your_collection'.tr),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: collectionItems.isNotEmpty
            ? [
                PopupMenuButton(
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      child: Text('delete_all'.tr),
                      onTap: () async {
                        final ok = await showAppConfirm(
                          context,
                          icon: Icons.delete_outline_rounded,
                          title: 'clear_collection'.tr,
                          message: 'clear_collection_confirmation'.tr,
                          confirmLabel: 'delete_action'.tr,
                          cancelLabel: 'cancel'.tr,
                        );
                        if (!ok || !context.mounted) return;
                        await ref.read(collectionServiceProvider).clearAllItems();
                        ref.invalidate(collectionProvider);
                      },
                    ),
                  ],
                )
              ]
            : null,
      ),
      body: collectionItems.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.collections_bookmark_outlined,
                    size: 64,
                    color: theme.textTheme.bodyMedium?.color?.withOpacity(0.3),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'empty_collection_title'.tr,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'save_content_bookmark'.tr,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(
                DesignTokens.paddingHorizontal,
                DesignTokens.paddingHorizontal,
                DesignTokens.paddingHorizontal,
                ref.watch(currentAudioProvider) != null
                    ? DesignTokens.overlayPaddingWithMiniPlayer
                    : DesignTokens.overlayPaddingBase,
              ),
              itemCount: collectionItems.length,
              itemBuilder: (context, index) {
                final item = collectionItems[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _buildCollectionItemCard(context, item, ref, theme, translate),
                );
              },
            ),
    );
  }

  Widget _buildCollectionItemCard(
    BuildContext context,
    CollectionItem item,
    WidgetRef ref,
    ThemeData theme,
    String Function(String) translate,
  ) {
    if (item.type == CollectionItemType.verse) {
      return Dismissible(
        key: Key('${item.id}_${item.type}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) =>
            ref.read(collectionProvider.notifier).removeFromCollection(item.id, item.type),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
            color: Colors.red.withValues(alpha: 0.8),
          ),
          child: const Icon(Icons.delete, color: Colors.white),
        ),
        child: FavoriteVerseCard(item: item),
      );
    }
    final brightness = theme.brightness;
    final typeLabel = _getTypeLabel(item.type, translate);
    // Title in the current language (falls back to the stored title).
    final localizedTitle = ref
        .watch(localizedCollectionTitleProvider((item.type, item.id)))
        .valueOrNull;
    // Strip HTML tags from title for clean display
    final cleanTitle = HtmlUtils.stripHtml(localizedTitle ?? item.title);

    return Dismissible(
      key: Key('${item.id}_${item.type}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) {
        ref.read(collectionProvider.notifier).removeFromCollection(item.id, item.type);
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          color: Colors.red.withOpacity(0.8),
        ),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: GestureDetector(
        onTap: () => _navigateToItem(context, ref, item),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: DesignTokens.glassBlurSigma,
              sigmaY: DesignTokens.glassBlurSigma,
            ),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: DesignTokens.getGlassBackground(brightness, 0.26),
                borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                border: DesignTokens.cardBorder(brightness),
                boxShadow: [DesignTokens.shadowGlass],
              ),
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.spacingSmall),
                child: Row(
                  children: [
                    // Thumbnail
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: DesignTokens.getAppBackground(brightness),
                        borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                        boxShadow: [DesignTokens.shadowSubtle],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                        child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                            ? CorsNetworkImage(
                                imageUrl: item.imageUrl!,
                                width: 80,
                                height: 80,
                                fit: BoxFit.cover,
                              )
                            : SizedBox(
                                width: 80,
                                height: 80,
                                child: Icon(
                                  _getTypeIcon(item.type),
                                  size: 32,
                                  color: DesignTokens.primaryRed,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: DesignTokens.spacingMedium),
                    // Title + Badge
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            cleanTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          BadgeWidget(
                            label: typeLabel.toUpperCase(),
                            tone: item.type == CollectionItemType.video
                                ? BadgeTone.media
                                : item.type == CollectionItemType.edition
                                    ? BadgeTone.neutral
                                    : BadgeTone.reading,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _getTypeIcon(CollectionItemType type) {
    switch (type) {
      case CollectionItemType.impulse:
        return Icons.auto_awesome;
      case CollectionItemType.video:
        return Icons.play_circle_outline;
      case CollectionItemType.post:
        return Icons.article_outlined;
      case CollectionItemType.edition:
        return Icons.menu_book_outlined;
      case CollectionItemType.message:
        return Icons.message_outlined;
      case CollectionItemType.verse:
        return Icons.format_quote_rounded;
    }
  }

  Future<void> _navigateToItem(BuildContext context, WidgetRef ref, CollectionItem item) async {
    try {
      final found = await _openItem(context, ref, item);
      if (!found && context.mounted) SnackBarUtils.showError(context, context.tr('content_not_found'));
    } catch (e) {
      debugPrint('[Collection] open failed: $e');
      if (context.mounted) SnackBarUtils.showError(context, ErrorView.friendly(e));
    }
  }

  /// false = the content no longer exists.
  Future<bool> _openItem(BuildContext context, WidgetRef ref, CollectionItem item) async {
    switch (item.type) {
      case CollectionItemType.video:
        Navigator.push(
          context,
          MaterialPageRoute(
            settings: const RouteSettings(name: kVideoPlayerRouteName),
            builder: (context) => VideoPlayerScreen(
              videoUrl: item.id,
              title: HtmlUtils.stripHtml(item.title),
              imageUrl: item.imageUrl,
              description: item.description != null ? HtmlUtils.stripHtml(item.description!) : null,
              shareContentId: item.rawData?['content_id'] as String?,
            ),
          ),
        );
        break;
      case CollectionItemType.post:
        PostModel? post;
        try {
          post = await readFresh(ref, postDetailProvider(item.id));
        } catch (_) {
          // Offline: opened before, so it is on the device.
          post = OfflineArticleService.instance.byId(item.id);
          if (post == null) rethrow;
        }
        if (post == null) return false;
        if (context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => PostDetailScreen(post: post!),
            ),
          );
        }
        break;
      case CollectionItemType.impulse:
        final impulse = await readFresh(ref, impulseDetailProvider(item.id));
        if (impulse == null) return false;
        if (context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ImpulseDetailScreen(impulse: impulse),
            ),
          );
        }
        break;
      case CollectionItemType.edition:
        final edition = await readFresh(ref, editionDetailProvider(item.id));
        if (edition == null) return false;
        if (context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              settings: RouteSettings(name: kEditionDetailRouteName),
              builder: (context) => EditionDetailScreen(edition: edition),
            ),
          );
        }
        break;
      case CollectionItemType.verse:
        final p = FavoriteVerse.parts(item);
        if (p != null) {
          await showBibleChapterReader(context, book: p.book, chapter: p.chapter, highlightVerse: p.verse);
        }
        break;
      case CollectionItemType.message:
        final msg = await readFresh(ref, messageDetailProvider(item.id));
        if (msg == null) return false;
        if (context.mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MessageDetailScreen(message: msg),
            ),
          );
        }
        break;
    }
    return true;
  }

  String _getTypeLabel(CollectionItemType type, String Function(String) translate) {
    switch (type) {
      case CollectionItemType.impulse:
        return translate('Impuls');
      case CollectionItemType.video:
        return translate('Video');
      case CollectionItemType.post:
        return translate('Artikel');
      case CollectionItemType.edition:
        return translate('Ausgabe');
      case CollectionItemType.message:
        return translate('Kurznachricht');
      case CollectionItemType.verse:
        return bpText('bp_verse_label');
    }
  }
}
