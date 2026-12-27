import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/core/utils/localized_format.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/presentation/screens/post/post_detail_screen.dart';
import 'package:jugendkompass_app/presentation/widgets/common/cors_network_image.dart';

/// The articles opened last, readable without internet.
class OfflineArticlesScreen extends ConsumerWidget {
  const OfflineArticlesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bottom = ref.watch(currentAudioProvider) != null
        ? DesignTokens.overlayPaddingWithMiniPlayer
        : DesignTokens.overlayPaddingBase;
    final secondary = DesignTokens.getTextSecondary(Theme.of(context).brightness);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('offline_articles_title')), centerTitle: true),
      body: ValueListenableBuilder<List<PostModel>>(
        valueListenable: OfflineArticleService.instance.articles,
        builder: (context, articles, _) => ListView.separated(
          padding: EdgeInsets.fromLTRB(DesignTokens.paddingHorizontal, 8, DesignTokens.paddingHorizontal, bottom),
          itemCount: articles.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => i == 0
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    context.tr('offline_articles_hint'),
                    style: AppFonts.uiStyle(fontSize: 14, height: 1.4, color: secondary),
                  ),
                )
              : _ArticleTile(post: articles[i - 1]),
        ),
      ),
    );
  }
}

class _ArticleTile extends StatelessWidget {
  const _ArticleTile({required this.post});

  final PostModel post;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final secondary = DesignTokens.getTextSecondary(brightness);
    final placeholder = ColoredBox(
      color: DesignTokens.primaryRed.withValues(alpha: 0.10),
      child: Icon(Icons.article_outlined, color: secondary),
    );
    return Material(
      color: DesignTokens.getCardBackground(brightness),
      borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => PostDetailScreen(post: post)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox.square(
                dimension: 64,
                child: post.imageUrl == null
                    ? placeholder
                    : CorsNetworkImage(
                        imageUrl: post.imageUrl!,
                        fit: BoxFit.cover,
                        errorWidget: placeholder,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    HtmlUtils.stripHtml(post.title),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.uiStyle(
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                      color: DesignTokens.getTextPrimary(brightness),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    LocalizedFormat.mediumDate(post.createdAt),
                    style: AppFonts.uiStyle(fontSize: 13, color: secondary),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: secondary),
          ]),
        ),
      ),
    );
  }
}
