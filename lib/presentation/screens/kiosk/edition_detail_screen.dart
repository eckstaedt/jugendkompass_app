import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/core/utils/localized_format.dart';
import 'package:jugendkompass_app/presentation/widgets/common/skeleton_loading.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/localization_extension.dart';
import 'package:flutter/material.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/content_share_service.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show currentAudioNotifier;
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/edition_model.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/core/services/content_interaction_service.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/edition_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/post_view_count_provider.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';
import 'package:jugendkompass_app/presentation/widgets/common/magazine_cover.dart';
import 'package:jugendkompass_app/presentation/widgets/common/like_button.dart';
import 'package:jugendkompass_app/presentation/screens/post/post_detail_screen.dart';


class EditionDetailScreen extends ConsumerStatefulWidget {
  final EditionModel edition;

  const EditionDetailScreen({
    super.key,
    required this.edition,
  });

  @override
  ConsumerState<EditionDetailScreen> createState() => _EditionDetailScreenState();
}

class _EditionDetailScreenState extends ConsumerState<EditionDetailScreen> {
  @override
  void initState() {
    super.initState();
    // Failed before (offline)? Then load again instead of showing the old error.
    if (ref.read(editionPostsProvider(widget.edition.id)).hasError ||
        ref.read(editionAudiosProvider(widget.edition.id)).hasError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reload();
      });
    }
    // Track edition view
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ContentInteractionService.instance.trackInteraction(
        contentId: widget.edition.id,
        contentType: 'edition',
        title: widget.edition.displayTitle,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final edition = widget.edition;
    ref.watch(languageProvider);
    final translate = ref.watch(stringTranslatorProvider);
    final postsAsync = ref.watch(editionPostsProvider(edition.id));
    final audiosAsync = ref.watch(editionAudiosProvider(edition.id));
    final isInCollection = ref.watch(collectionProvider).any(
          (item) => item.id == edition.id && item.type == CollectionItemType.edition,
        );

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Text(
          HtmlUtils.stripHtml(edition.displayTitle),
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
                contentType: 'edition',
                contentId: edition.id,
                title: HtmlUtils.stripHtml(edition.displayTitle),
                intro: context.tr('share_intro_edition'),
              );
            },
          ),
          if (edition.pdfUrl != null)
            IconButton(
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: () => _openPDF(context, edition.pdfUrl!),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: GestureDetector(
                onTap: () {
                  final item = CollectionItem(
                    id: edition.id,
                    title: HtmlUtils.stripHtml(edition.displayTitle),
                    description: edition.body != null ? HtmlUtils.stripAndTruncate(edition.body!, maxLength: 200) : null,
                    imageUrl: edition.coverImageUrl,
                    type: CollectionItemType.edition,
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
      body: audiosAsync.when(
        data: (audios) => postsAsync.when(
          data: (posts) => _buildContent(context, posts, audios, translate),
          loading: () => const ContentListSkeleton(),
          error: (e, s) => ErrorView(message: '$e', onRetry: _reload),
        ),
        loading: () => const ContentListSkeleton(),
        error: (e, s) => postsAsync.when(
          data: (posts) => _buildContent(context, posts, [], translate),
          loading: () => const ContentListSkeleton(),
          error: (e, s) => ErrorView(message: '$e', onRetry: _reload),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, List<PostModel> posts, List<AudioModel> audios, String Function(String) translate) {
    final edition = widget.edition;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final textPrimary = DesignTokens.getTextPrimary(brightness);
    final textSecondary = DesignTokens.getTextSecondary(brightness);
    // Long intro text: dark grey for comfortable reading (not light grey).
    final textBody = DesignTokens.getTextBody(brightness);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        DesignTokens.paddingHorizontal,
        0,
        DesignTokens.paddingHorizontal,
        // The mini player lies over the end of the list.
        24 + MediaQuery.paddingOf(context).bottom + (ref.watch(currentAudioProvider) != null ? 88 : 0),
      ),
      children: [
        // Cover shown as a printed magazine (centered, own size).
        if (edition.coverImageUrl != null) ...[
          const SizedBox(height: 16),
          MagazineCover(imageUrl: edition.coverImageUrl!),
          const SizedBox(height: 32),
        ],
        Text(edition.name.toUpperCase(), style: theme.textTheme.labelSmall?.copyWith(fontSize: 12, letterSpacing: 1.5, color: DesignTokens.primaryRed, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(edition.displayTitle, style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold, color: textPrimary)),
        const SizedBox(height: 8),
        LikeButton(contentId: edition.id, contentType: 'edition'),
        const SizedBox(height: 12),
        // Audio controls: play full edition
        if (audios.isNotEmpty) ...[
          FilledButton.icon(
            onPressed: () => _playEditionAudios(context, audios),
            icon: const Icon(Icons.play_arrow, size: 24),
            label: Text('listen_edition'.tr, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            style: FilledButton.styleFrom(
              backgroundColor: DesignTokens.primaryRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 56),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (edition.description != null && edition.description!.isNotEmpty) ...[
          Html(data: edition.description!, style: {
            "body": Style(margin: Margins.zero, padding: HtmlPaddings.zero, fontSize: FontSize(16), color: textBody),
            "p": Style(margin: Margins.only(bottom: 12), fontSize: FontSize(16), lineHeight: const LineHeight(1.6), color: textBody),
            "h1": Style(fontSize: FontSize(24), fontWeight: FontWeight.bold, color: textPrimary, margin: Margins.only(bottom: 8, top: 16)),
            "h2": Style(fontSize: FontSize(20), fontWeight: FontWeight.bold, color: textPrimary, margin: Margins.only(bottom: 8, top: 16)),
            "h3": Style(fontSize: FontSize(18), fontWeight: FontWeight.bold, color: textPrimary, margin: Margins.only(bottom: 8, top: 12)),
            "a": Style(color: DesignTokens.primaryRed, textDecoration: TextDecoration.underline),
            "ul": Style(margin: Margins.only(left: 16, bottom: 12)),
            "ol": Style(margin: Margins.only(left: 16, bottom: 12)),
            "li": Style(margin: Margins.only(bottom: 4)),
            "strong": Style(fontWeight: FontWeight.bold),
            "em": Style(fontStyle: FontStyle.italic),
          }),
          // Edition view count (Vorwort)
          Consumer(
            builder: (context, ref, _) {
              final viewCountAsync = ref.watch(postViewCountProvider(edition.id));
              return viewCountAsync.whenOrNull(
                data: (count) => count == 0
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            Icon(Icons.visibility_outlined, size: 14, color: textSecondary),
                            const SizedBox(width: 4),
                            Text(LocalizedFormat.views(count), style: TextStyle(fontSize: 12, color: textSecondary)),
                          ],
                        ),
                      ),
              ) ?? const SizedBox.shrink();
            },
          ),
          const SizedBox(height: 32),
        ],
        Row(children: [Icon(Icons.article, size: 20, color: textPrimary), const SizedBox(width: 8), Text('articles_in_edition'.tr, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold, color: textPrimary))]),
        const SizedBox(height: 16),
        if (posts.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Center(child: Text(translate('Keine Artikel verfügbar'), style: TextStyle(color: textSecondary))))
        else
          ...List.generate(posts.length, (index) => _buildPostCard(context, posts[index], index + 1, translate)),
      ],
    );
  }

  Widget _buildPostCard(BuildContext context, PostModel post, int index, String Function(String) translate) {
    final hasAudio = post.audioId != null;
    final brightness = Theme.of(context).brightness;
    final cardBg = DesignTokens.getCardBackground(brightness);
    final textPrimary = DesignTokens.getTextPrimary(brightness);
    final textSecondary = DesignTokens.getTextSecondary(brightness);
    final chipBg = DesignTokens.getChipBackground(brightness);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
        boxShadow: [DesignTokens.shadowSubtle],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
        // Tapping anywhere on the card opens the article
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PostDetailScreen(post: post)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            // Thumbnail: tap opens article; if has audio, play icon overlay taps to play
            GestureDetector(
              onTap: hasAudio
                  ? () => _playPostAudio(context, post)
                  : () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => PostDetailScreen(post: post)),
                      ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
                child: SizedBox(
                  width: 60,
                  height: 60,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      post.imageUrl != null
                          ? CorsNetworkImage(
                              imageUrl: post.imageUrl!,
                              width: 60,
                              height: 60,
                              fit: BoxFit.cover,
                              placeholder: Container(width: 60, height: 60, color: cardBg, child: Center(child: Text('$index', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: DesignTokens.primaryRed)))),
                              errorWidget: Container(width: 60, height: 60, color: cardBg, child: Center(child: Text('$index', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: DesignTokens.primaryRed)))),
                            )
                          : Container(width: 60, height: 60, decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(12)), child: Center(child: Text('$index', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: DesignTokens.primaryRed)))),
                      if (hasAudio)
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35)),
                          child: const Icon(Icons.play_arrow, color: Colors.white, size: 30),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    HtmlUtils.stripHtml(post.title),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if ((post.categoryNames ?? []).isNotEmpty)
                        ...post.categoryNames!.map((tag) => Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: chipBg,
                                  borderRadius: BorderRadius.circular(DesignTokens.radiusBadges),
                                ),
                                child: Text(
                                  tag.toUpperCase(),
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: textSecondary),
                                ),
                              ),
                            ))
                      else if (post.categoryName != null)
                        Text(
                          post.categoryName!.toUpperCase(),
                          style: TextStyle(fontSize: 12, color: textSecondary, fontWeight: FontWeight.w500),
                        ),
                      const Text(' • '),
                      Text(
                        _calculateReadingTime(post.body),
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// After a failed attempt (offline) both lists are asked again.
  void _reload() {
    ref.invalidate(editionPostsProvider(widget.edition.id));
    ref.invalidate(editionAudiosProvider(widget.edition.id));
  }

  Future<void> _playEditionAudios(BuildContext context, List<AudioModel> audios) async {
    if (audios.isEmpty) return;
    try {
      // Update providers immediately so mini player appears instantly
      ref.read(audioQueueProvider.notifier).state = audios;
      ref.read(currentQueueIndexProvider.notifier).state = 0;
      ref.read(currentAudioProvider.notifier).state = audios.first;
      currentAudioNotifier.value = audios.first;
      markAudioAsListened(ref, audios.first);

      // Start playback
      final audioService = ref.read(audioServiceProvider);
      await audioService.setQueue(audios, startIndex: 0);
      // Mini player bar appears automatically – no navigation needed
    } catch (e) {
      if (context.mounted) SnackBarUtils.showError(context, AppTranslations.t('error_playing'));
    }
  }

  Future<void> _playPostAudio(BuildContext context, PostModel post) async {
    if (post.audioId == null) return;
    try {
      final audio = OfflineAudioService.instance.savedById(post.audioId!) ??
          await ref.read(audioRepositoryProvider).getAudioById(post.audioId!);
      if (audio == null) {
        if (context.mounted) SnackBarUtils.showError(context, AppTranslations.t('audio_not_found'));
        return;
      }
      // Update providers immediately so mini player appears instantly
      ref.read(audioQueueProvider.notifier).state = [audio];
      ref.read(currentQueueIndexProvider.notifier).state = 0;
      ref.read(currentAudioProvider.notifier).state = audio;
      currentAudioNotifier.value = audio;
      markAudioAsListened(ref, audio);

      // Start playback
      final audioService = ref.read(audioServiceProvider);
      await audioService.setQueue([audio], startIndex: 0);
      // Mini player bar appears automatically – no navigation needed
    } catch (e) {
      if (context.mounted) SnackBarUtils.showError(context, AppTranslations.t('error_playing'));
    }
  }

  Future<void> _openPDF(BuildContext context, String pdfUrl) async {
    try {
      final uri = Uri.parse(pdfUrl);
      final canLaunch = await canLaunchUrl(uri);
      if (canLaunch) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        throw Exception(AppTranslations.t('pdf_not_opened'));
      }
    } catch (e) {
      if (context.mounted) {
        SnackBarUtils.showError(context, AppTranslations.t('error_opening_pdf'));
      }
    }
  }

  String _calculateReadingTime(String htmlContent) {
    final text = htmlContent.replaceAll(RegExp(r'<[^>]*>'), ' ');
    final words = text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
    final minutes = (words / 200).ceil();
    if (minutes < 1) return '< 1 MIN';
    if (minutes == 1) return '1 MIN';
    return '$minutes MIN';
  }
}
// trailing duplicate code removed – file ends correctly above
