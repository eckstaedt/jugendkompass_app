import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';
import 'package:jugendkompass_app/presentation/screens/post/offline_articles_screen.dart';

/// Without internet: the ways to what is saved on this device, articles and
/// audios. Each button only shows when there is something behind it; with none
/// the widget takes no space, otherwise it keeps a gap below.
class OfflineButtons extends StatelessWidget {
  const OfflineButtons({super.key});

  /// Index of the podcast tab in the navbar (Home, Kiosk, Podcast, …).
  static const podcastTab = 2;

  void _openArticles(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const OfflineArticlesScreen()));

  void _openAudios(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    // Pages on top of the tabs would hide the list.
    Navigator.of(context).popUntil((route) => route.isFirst);
    container.read(bottomNavIndexProvider.notifier).setIndex(podcastTab);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([OfflineArticleService.instance.articles, OfflineAudioService.instance.saved]),
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (OfflineArticleService.instance.articles.value.isNotEmpty)
          _button(context, Icons.article_outlined, 'read_offline_articles', _openArticles),
        if (OfflineAudioService.instance.saved.value.isNotEmpty)
          _button(context, Icons.headphones_rounded, 'listen_offline_audios', _openAudios),
      ],
    ),
  );

  Widget _button(BuildContext context, IconData icon, String key, void Function(BuildContext) open) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: FilledButton.icon(
      onPressed: () => open(context),
      icon: Icon(icon, size: 18),
      label: Text(context.tr(key)),
      style: FilledButton.styleFrom(
        backgroundColor: DesignTokens.primaryRed,
        foregroundColor: Colors.white,
        minimumSize: const Size(240, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
      ),
    ),
  );
}
