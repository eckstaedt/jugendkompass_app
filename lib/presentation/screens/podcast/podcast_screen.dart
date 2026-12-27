import 'package:jugendkompass_app/core/services/app_image_cache.dart';
import 'package:jugendkompass_app/data/services/image_localizer.dart';
import 'package:jugendkompass_app/presentation/widgets/common/page_header.dart';
import 'package:flutter/material.dart';
import 'package:jugendkompass_app/domain/providers/edition_provider.dart';
import 'package:jugendkompass_app/core/utils/html_utils.dart';
import 'package:jugendkompass_app/core/utils/search_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/domain/providers/post_view_count_provider.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show currentAudioNotifier;
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/category_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/podcast_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/design_system_widgets.dart';
import 'package:jugendkompass_app/presentation/widgets/common/empty_state.dart';
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/presentation/widgets/common/skeleton_loading.dart';
import 'package:jugendkompass_app/presentation/widgets/common/animated_equalizer.dart';
import 'package:jugendkompass_app/presentation/screens/podcast/widgets/continue_listening_card.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';

class PodcastScreen extends ConsumerStatefulWidget {
  const PodcastScreen({super.key});

  @override
  ConsumerState<PodcastScreen> createState() => _PodcastScreenState();
}

class _PodcastScreenState extends ConsumerState<PodcastScreen> {
  // The query survives a tab change, so the field starts with it.
  late final _search = TextEditingController(text: ref.read(podcastSearchQueryProvider));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    ref.listen(podcastSearchQueryProvider, (_, next) {
      if (_search.text != next) _search.text = next;
    });
    final translate = ref.watch(stringTranslatorProvider);
    final audioListAsync = ref.watch(audioListProvider);
    // Publication date per edition → real chronological order of the audios.
    final editionDates = {
      for (final e in ref.watch(editionsListProvider).valueOrNull ?? const [])
        e.id: e.publishedDate,
    };
    final categoriesAsync = ref.watch(categoriesProvider);
    // Chosen by id: the names change with the app language.
    final selectedId = ref.watch(selectedPodcastCategoryProvider);
    final selectedCategory =
        categoriesAsync.valueOrNull?.where((c) => c.id == selectedId).firstOrNull?.name;
    final searchQuery = ref.watch(podcastSearchQueryProvider);
    final theme = Theme.of(context);
    final brightness = theme.brightness;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(audioListProvider);
          },
          child: audioListAsync.when(
            data: (audioList) {
              if (audioList.isEmpty) {
                return EmptyState(
                  icon: Icons.podcasts_outlined,
                  title: translate('Keine Podcasts verfügbar'),
                  message: translate('Es sind noch keine Podcast-Episoden vorhanden.'),
                );
              }

              // Filter audio list based on selected category and search query
              // Audios without a linked article have no title – hide them.
              final visible = audioList
                  .where((a) => (a.title ?? a.post?.title ?? '').trim().isNotEmpty)
                  .toList();
              List<AudioModel> filteredList;
              if (selectedCategory == null) {
                filteredList = List<AudioModel>.from(visible);
              } else {
                filteredList = visible.where((audio) {
                  // Get list of category names from post (support multi tags)
                  final post = audio.post;
                  if (post == null) return false;
                  final categories = post.categoryNames ??
                    (post.categoryName != null ? [post.categoryName!] : []);
                  if (categories.isEmpty) return false;

                  final normalizedSelectedCategory = selectedCategory
                    .toLowerCase()
                    .replaceAll(' ', '_');

                  // check any tag matches
                  return categories.any((categoryName) {
                  final normalizedPostCategory = categoryName
                    .toLowerCase()
                    .replaceAll(' ', '_');
                  return normalizedPostCategory == normalizedSelectedCategory;
                  });
                }).toList();
              }

              // Search: every word in any order, umlaut/accent-insensitive,
              // in title, text and categories; best hits first.
              final query = SearchQuery.parse(searchQuery);
              final scores = <String, double>{};
              if (!query.isEmpty) {
                // Article texts load in the background on the first search.
                final bodies = ref.watch(audioBodiesProvider).valueOrNull;
                filteredList = filteredList.where((audio) {
                  final match = SearchMatcher.match(query, _searchTextFor(audio, bodies?[audio.id]));
                  if (match == null) return false;
                  scores[audio.id] = match.score;
                  return true;
                }).toList();
              }

              // Newest first (by relevance while searching), then by title.
              filteredList.sort((a, b) {
                if (!query.isEmpty) {
                  final byScore = (scores[b.id] ?? 0).compareTo(scores[a.id] ?? 0);
                  if (byScore != 0) return byScore;
                }
                DateTime when(AudioModel x) =>
                    editionDates[x.post?.editionId] ?? x.createdAt;
                final byEdition = when(b).compareTo(when(a));
                if (byEdition != 0) return byEdition;
                final dateCompare = b.createdAt.compareTo(a.createdAt);
                if (dateCompare != 0) return dateCompare;
                final titleA = (a.title ?? a.post?.title ?? '').toLowerCase();
                final titleB = (b.title ?? b.post?.title ?? '').toLowerCase();
                return titleA.compareTo(titleB);
              });

              return CustomScrollView(
                slivers: [
                  // Header
                  SliverToBoxAdapter(
                    child: PageHeader(title: translate('Podcast')),
                  ),

                  // Search Bar
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                      child: AppSearchBar(
                        hint: translate('Podcasts suchen...'),
                        controller: _search,
                        showClear: searchQuery.isNotEmpty,
                        onChanged: (value) {
                          ref.read(podcastSearchQueryProvider.notifier).state = value;
                        },
                        onClear: () {
                          ref.read(podcastSearchQueryProvider.notifier).state = '';
                        },
                      ),
                    ),
                  ),

                  // Filter Chips
                  categoriesAsync.when(
                    data: (categories) {
                      return SliverToBoxAdapter(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 16,
                          ),
                          child: Row(
                            children: [
                              // "Alle" chip
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: FilterChip(
                                  label: Text(AppTranslations.t('all_filter')),
                                  selected: selectedCategory == null,
                                  onSelected: (_) {
                                    ref
                                            .read(
                                              selectedPodcastCategoryProvider
                                                  .notifier,
                                            )
                                            .state =
                                        null;
                                  },
                                  backgroundColor: Theme.of(context).colorScheme.surface,
                                  selectedColor: DesignTokens.primaryRed,
                                  labelStyle: TextStyle(
                                    color: selectedCategory == null
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : DesignTokens.getTextSecondary(brightness),
                                    fontWeight: selectedCategory == null
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                  side: BorderSide(
                                    color: selectedCategory == null
                                      ? DesignTokens.primaryRed
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withOpacity(0.12),
                                    width: 1.5,
                                  ),
                                    checkmarkColor:
                                      Theme.of(context).colorScheme.onPrimary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                              // Category chips from database
                              ...categories.map((category) {
                                final isSelected = selectedId == category.id;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: FilterChip(
                                    label: Text(category.name),
                                    selected: isSelected,
                                    onSelected: (_) {
                                      ref
                                              .read(
                                                selectedPodcastCategoryProvider
                                                    .notifier,
                                              )
                                              .state =
                                          category.id;
                                    },
                                    backgroundColor: DesignTokens.getCardBackground(brightness),
                                    selectedColor: DesignTokens.primaryRed,
                                    labelStyle: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : DesignTokens.getTextSecondary(brightness),
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                    side: BorderSide(
                                      color: isSelected
                                          ? DesignTokens.primaryRed
                                          : (brightness == Brightness.dark
                                              ? Colors.grey.shade700
                                              : const Color(0xFFE5E7EB)),
                                      width: 1.5,
                                    ),
                                    checkmarkColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      );
                    },
                    loading: () => SliverToBoxAdapter(
                      child: SkeletonShimmer(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                          child: Row(
                            children: List.generate(
                              4,
                              (_) => Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: SkeletonBox(width: 70, height: 32, radius: 16),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    error: (error, stack) =>
                        const SliverToBoxAdapter(child: SizedBox.shrink()),
                  ),

                  // „Weiterhören“: zuletzt gehörtes Audio (nur wenn schon etwas gehört wurde)
                  if (searchQuery.isEmpty)
                    SliverToBoxAdapter(
                      child: ContinueListeningCard(audios: visible),
                    ),

                  // Empty state when no podcasts match filter/search
                  if (filteredList.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(
                        icon: Icons.podcasts_outlined,
                        title: translate('Keine Podcasts gefunden'),
                        message: searchQuery.isNotEmpty
                            ? translate('Versuche eine andere Suche')
                            : translate('Keine Podcasts in dieser Kategorie'),
                      ),
                    ),

                  // Episode List
                  if (filteredList.isNotEmpty)
                    SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final audio = filteredList[index];
                        return _PodcastListItem(
                          key: ValueKey(audio.id),
                          audio: audio,
                        );
                      }, childCount: filteredList.length),
                    ),

                  // Bottom spacing: add extra height when the mini player
                  // bar is visible so the last item is not hidden behind it.
                  SliverToBoxAdapter(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final hasAudio =
                            ref.watch(currentAudioProvider) != null;
                        return SizedBox(
                            height: hasAudio
                                ? DesignTokens.overlayPaddingWithMiniPlayer
                                : DesignTokens.overlayPaddingBase);
                      },
                    ),
                  ),
                ],
              );
            },
            loading: () => const PodcastListSkeleton(),
            error: (error, stack) => ErrorView.isOffline('$error')
                ? _OfflineAudios(onRetry: () => ref.invalidate(audioListProvider))
                : ErrorView(
                    message: '${translate('Fehler beim Laden der Podcasts')}: $error',
                    onRetry: () => ref.invalidate(audioListProvider),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Ohne Internet: die in der App gespeicherten Audios (abspielbar), statt nur „Keine Verbindung“.
class _OfflineAudios extends ConsumerWidget {
  final VoidCallback onRetry;
  const _OfflineAudios({required this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = DesignTokens.getTextSecondary(theme.brightness);
    return ValueListenableBuilder<Map<String, String>>(
      valueListenable: OfflineAudioService.instance.saved,
      builder: (context, _, _) {
        final audios = OfflineAudioService.instance.savedAudios;
        return CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: PageHeader(title: ref.watch(stringTranslatorProvider)('Podcast'))),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(Icons.wifi_off_rounded, size: 18, color: muted),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr(audios.isEmpty ? 'no_connection' : 'offline_audios_hint'),
                        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (audios.isNotEmpty) ...[
              SliverToBoxAdapter(child: ContinueListeningCard(audios: audios)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                  child: Text(
                    context.tr('offline_audios_title'),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => _PodcastListItem(key: ValueKey(audios[i].id), audio: audios[i]),
                  childCount: audios.length,
                ),
              ),
            ] else
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.download_for_offline_outlined, size: 48, color: muted),
                      const SizedBox(height: 14),
                      Text(
                        context.tr('offline_audios_none'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: TextButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(context.tr('try_again')),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: ref.watch(currentAudioProvider) != null
                    ? DesignTokens.overlayPaddingWithMiniPlayer
                    : DesignTokens.overlayPaddingBase,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Extracted podcast list item to prevent unnecessary rebuilds
class _PodcastListItem extends ConsumerWidget {
  final AudioModel audio;

  const _PodcastListItem({
    super.key,
    required this.audio,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only watch providers needed for THIS item
    final currentAudio = ref.watch(currentAudioProvider);
    final isActuallyPlaying = ref.watch(isPlayingProvider);
    final isCurrentAndPlaying = currentAudio?.id == audio.id && isActuallyPlaying;
    final isListened = ref.watch(isContentReadProvider((id: audio.id, type: ReadContentType.audio)));
    final theme = Theme.of(context);

    return Opacity(
      opacity: isListened && !isCurrentAndPlaying ? 0.6 : 1.0,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _playAudio(context, ref, audio),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (audio.imageUrl != null)
                          CachedNetworkImage(
                            imageUrl: AppImageCache.sized(ImageLocalizer.url(audio.imageUrl!), 60),
                            cacheManager: AppImageCache.manager,
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            placeholder: (context, url) => Container(
                              width: 60,
                              height: 60,
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const AreaSkeleton(),
                            ),
                            errorWidget: (context, url, error) => Container(
                              width: 60,
                              height: 60,
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.podcasts),
                            ),
                          )
                        else
                          Container(
                            width: 60,
                            height: 60,
                            color: theme.colorScheme.surfaceContainerHighest,
                            child: const Icon(Icons.podcasts),
                          ),
                        // Play overlay
                        if (!isCurrentAndPlaying)
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.35),
                            ),
                            child: const Icon(
                              Icons.play_arrow,
                              color: Colors.white,
                              size: 30,
                            ),
                          ),
                        // Equaliser when playing
                        if (isCurrentAndPlaying)
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.45),
                            ),
                            child: const Center(
                              child: AnimatedEqualizer(
                                color: DesignTokens.primaryRed,
                                size: 28,
                                barCount: 3,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Title + meta
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        audio.title ?? audio.post?.title ?? context.tr('unknown_title'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: isCurrentAndPlaying ? FontWeight.bold : FontWeight.normal,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      if (audio.post != null)
                        Wrap(
                          spacing: 4,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (var tag in audio.post!.categoryNames ??
                                (audio.post!.categoryName != null
                                    ? [audio.post!.categoryName!]
                                    : []))
                              Builder(
                                builder: (context) {
                                  final isDark = Theme.of(context).brightness == Brightness.dark;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: DesignTokens.getChipBackground(
                                          Theme.of(context).brightness),
                                      borderRadius: BorderRadius.circular(
                                          DesignTokens.radiusBadges),
                                    ),
                                    child: Text(
                                      tag,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: isDark
                                            ? DesignTokens.darkTextSecondary
                                            : DesignTokens.textSecondary,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            // View count
                            Consumer(
                              builder: (context, ref, _) {
                                final viewCountAsync = ref.watch(postViewCountProvider(audio.id));
                                return viewCountAsync.whenOrNull(
                                  data: (count) => count == 0
                                      ? const SizedBox.shrink()
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment: CrossAxisAlignment.center,
                                          children: [
                                            Icon(Icons.visibility_outlined, size: 10, color: theme.colorScheme.onSurfaceVariant),
                                            const SizedBox(width: 3),
                                            Text(
                                              _formatViewCount(count),
                                              style: theme.textTheme.labelSmall?.copyWith(
                                                color: theme.colorScheme.onSurfaceVariant,
                                                fontWeight: FontWeight.normal,
                                              ),
                                            ),
                                          ],
                                        ),
                                ) ?? const SizedBox.shrink();
                              },
                            ),
                          ],
                        ),
                      if (audio.durationSeconds != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _formatDuration(audio.durationSeconds!),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Add to queue button
                IconButton(
                  icon: const Icon(Icons.playlist_add),
                  onPressed: () => _addToQueue(context, ref, audio),
                  tooltip: context.tr('add_to_queue'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatViewCount(int count) {
    if (count >= 1000000) return '${(count / 1000000).toStringAsFixed(1)}M';
    if (count >= 1000) return '${(count / 1000).toStringAsFixed(1)}k';
    return '$count';
  }

  String _formatDuration(int seconds) {
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else {
      return '${minutes}m ${secs}s';
    }
  }

  Future<void> _playAudio(BuildContext context, WidgetRef ref, AudioModel audio) async {
    final audioService = ref.read(audioServiceProvider);

    ref.read(audioQueueProvider.notifier).state = [audio];
    ref.read(currentQueueIndexProvider.notifier).state = 0;
    ref.read(currentAudioProvider.notifier).state = audio;
    currentAudioNotifier.value = audio;

    ref.read(readHistoryProvider.notifier).markAsRead(
      audio.id,
      ReadContentType.audio,
      title: audio.title ?? audio.post?.title,
      imageUrl: audio.imageUrl,
    );

    try {
      await audioService.setQueue([audio], startIndex: 0);
    } catch (e) {
      if (context.mounted) SnackBarUtils.showError(context, AppTranslations.t('error_playing'));
    }
  }

  void _addToQueue(BuildContext context, WidgetRef ref, AudioModel audio) {
    final translate = ref.read(stringTranslatorProvider);

    enqueueAudio(ref, audio).catchError((Object e) {
      debugPrint('[Podcast] queue failed: $e');
      if (context.mounted) SnackBarUtils.showError(context, AppTranslations.t('error_playing'));
    });

    SnackBarUtils.show(
      context,
      '${audio.title ?? audio.post?.title ?? "Audio"} ${translate('zur Warteschlange hinzugefügt')}',
      duration: const Duration(seconds: 2),
      backgroundColor: Colors.green,
      topPosition: false,
    );
  }
}


/// Normalised search text per audio (computed once, not per keystroke).
final Map<String, SearchText> _searchTextCache = {};

SearchText _searchTextFor(AudioModel audio, String? loadedBody) {
  final title = audio.title ?? audio.post?.title ?? '';
  final body = loadedBody ?? audio.description ?? audio.post?.body ?? '';
  final key = '${audio.id}|${title.hashCode}|${body.length}';
  return _searchTextCache.putIfAbsent(key, () {
    final post = audio.post;
    final categories = post?.categoryNames ??
        (post?.categoryName != null ? [post!.categoryName!] : const <String>[]);
    return SearchText(
      title: HtmlUtils.stripHtml(title),
      body: HtmlUtils.stripHtml(body),
      extra: categories.join(' '),
    );
  });
}
