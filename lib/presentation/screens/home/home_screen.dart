import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/presentation/widgets/common/offline_home_card.dart';
import 'package:jugendkompass_app/presentation/screens/search/search_screen.dart' show prefetchSearch;
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:flutter/material.dart';
import 'package:jugendkompass_app/presentation/screens/recap/recap_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/verse_provider.dart';
import 'package:jugendkompass_app/domain/providers/profile_provider.dart';
import 'package:jugendkompass_app/domain/providers/impulse_provider.dart';
import 'package:jugendkompass_app/domain/providers/recommendation_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/string_translator_provider.dart';
import 'package:jugendkompass_app/presentation/screens/home/widgets/verse_card.dart';
import 'package:jugendkompass_app/presentation/screens/home/widgets/impulse_card.dart';
import 'package:jugendkompass_app/presentation/screens/home/widgets/recommended_content_tile.dart';
import 'package:jugendkompass_app/presentation/screens/impulse/impulse_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/post/post_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/media/video_player_screen.dart';
import 'package:jugendkompass_app/presentation/screens/message/message_detail_screen.dart';
import 'package:jugendkompass_app/presentation/screens/search/search_screen.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart'
    show kVideoPlayerRouteName;
import 'package:jugendkompass_app/presentation/navigation/fade_page_route.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_reading_plan_screen.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/presentation/widgets/common/skeleton_loading.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final List<RecommendedItem> _allContent = [];
  final Set<String> _seenIds = {};
  int _currentPage = 0;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _initialLoaded = false;
  bool _loadFailed = false;

  /// Grows with every refresh: results of an older load are ignored.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadContent();
    });
    // Warm up the search in the background so it opens instantly.
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) prefetchSearch(ref);
    });
  }

  Future<void> _loadContent() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() {
      _isLoadingMore = true;
      _loadFailed = false;
    });

    final page = _currentPage;
    final generation = _generation;
    try {
      final items = await ref.read(paginatedContentProvider(page).future);
      if (mounted && generation == _generation) {
        setState(() {
          for (final item in items) {
            // Use composite key (type + id) to avoid cross-type collisions
            final key = '${item.contentType}_${item.id}';
            if (_seenIds.add(key)) {
              _allContent.add(item);
            }
          }
          // Sort chronologically: newest first
          _allContent.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          _hasMore = items.length >= 50;
          _currentPage++;
          _isLoadingMore = false;
          _initialLoaded = true;
        });
      }
    } catch (e) {
      if (mounted && generation == _generation) {
        // Forget the failed attempt, otherwise every retry gets the old error.
        ref.invalidate(paginatedContentProvider(page));
        setState(() {
          _isLoadingMore = false;
          _initialLoaded = true;
          _loadFailed = true;
        });
      }
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(dailyVerseProvider);
    ref.invalidate(dailyImpulsesProvider);
    final oldPage = _currentPage;
    _generation++;
    setState(() {
      // A load cancelled by the invalidate below never comes back.
      _isLoadingMore = false;
      _allContent.clear();
      _seenIds.clear();
      _currentPage = 0;
      _hasMore = true;
      _initialLoaded = false;
    });
    for (int i = 0; i <= oldPage; i++) {
      ref.invalidate(paginatedContentProvider(i));
    }
    await _loadContent();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    // New day while the app was open: fresh verse, impulses and posts.
    ref.listen(currentDayProvider, (_, _) => _refresh());

    final translate = ref.watch(stringTranslatorProvider);
    final verseAsync = ref.watch(dailyVerseProvider);
    final impulsesAsync = ref.watch(dailyImpulsesProvider);
    // Ohne Internet: statt Fehlerkästen eine ruhige Offline-Karte
    final offline = (verseAsync.hasError && ErrorView.isOffline('${verseAsync.error}')) ||
        (impulsesAsync.hasError && ErrorView.isOffline('${impulsesAsync.error}'));
    final userName = ref.watch(userNameProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            RefreshIndicator(
              onRefresh: _refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: (scrollInfo) {
                if (scrollInfo.metrics.pixels >
                        scrollInfo.metrics.maxScrollExtent - 300 &&
                    !_isLoadingMore &&
                    !_loadFailed &&
                    _hasMore) {
                  _loadContent();
                }
                return false;
              },
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // Greeting Header
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        DesignTokens.paddingHorizontal,
                        24,
                        DesignTokens.paddingHorizontal,
                        DesignTokens.spacingMedium,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            // Greeting by time of day; too long -> smaller, never "…"
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                              [context.tr(greetingKey(DateTime.now())), ?userName].join(', '),
                              maxLines: 1,
                              softWrap: false,
                              style: AppFonts.uiStyle(
                                textStyle: theme.textTheme.displaySmall?.copyWith(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ) ??
                                    const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            ),
                          ),
                          // Search – vertically centred on the greeting.
                          IconButton(
                            tooltip: translate('Suche'),
                            icon: Icon(
                              Icons.search_rounded,
                              size: 28,
                              color: DesignTokens.getTextPrimary(theme.brightness),
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              FadePageRoute(builder: (_) => const SearchScreen()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (offline)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
                        child: OfflineHomeCard(onRetry: _refresh),
                      ),
                    ),
                  // Yearly recap: stored on the device, works offline too.
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
                      child: RecapCard(),
                    ),
                  ),
                  if (!offline) ...[
                  // Verse of the Day
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                          horizontal: DesignTokens.paddingHorizontal),
                      child: verseAsync.when(
                        data: (verse) {
                          if (verse == null) {
                            return SizedBox(
                              height: 200,
                              child: Center(
                                child: Text(translate('Kein Vers für heute verfügbar')),
                              ),
                            );
                          }
                          return VerseCard(verse: verse);
                        },
                        loading: () => const SkeletonShimmer(
                          child: SizedBox(
                            height: 200,
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SkeletonBox(width: 100, height: 14, radius: 4),
                                  SizedBox(height: 16),
                                  SkeletonBox(width: double.infinity, height: 100, radius: 16),
                                  SizedBox(height: 12),
                                  SkeletonBox(width: 180, height: 12, radius: 4),
                                ],
                              ),
                            ),
                          ),
                        ),
                        error: (error, stack) => SizedBox(
                          height: 200,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.error_outline, size: 40),
                                const SizedBox(height: 8),
                                Text(ErrorView.friendly(error),
                                    textAlign: TextAlign.center),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: () {
                                    ref.invalidate(dailyVerseProvider);
                                  },
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: Text(translate('Erneut versuchen')),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 32)),

                  // Impulses Section Header
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: DesignTokens.paddingHorizontal,
                      ),
                      child: Text(
                        translate('Impulse'),
                        style: AppFonts.uiStyle(
                          textStyle: theme.textTheme.headlineSmall?.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ) ??
                              const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 12)),

                  // Impulses List
                  SliverToBoxAdapter(
                    child: impulsesAsync.when(
                      data: (impulses) {
                        if (impulses.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                                child: Text(context.tr('no_impulses'))),
                          );
                        }
                        return SizedBox(
                          height: 250,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            padding: EdgeInsets.symmetric(
                              horizontal: DesignTokens.paddingHorizontal,
                            ),
                            itemCount: impulses.length,
                            itemBuilder: (context, index) {
                              final impulse = impulses[index];
                              return ImpulseCard(
                                impulse: impulse,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    FadePageRoute(
                                      builder: (context) =>
                                          ImpulseDetailScreen(impulse: impulse),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        );
                      },
                      loading: () => const HomeCardSkeleton(),
                      error: (error, stack) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: TextButton.icon(
                            onPressed: () => ref.invalidate(dailyImpulsesProvider),
                            icon: const Icon(Icons.refresh, size: 18),
                            label: Text(ErrorView.friendly(error)),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 32)),

                  // ── Unified "Neueste Beiträge" Section ──────────────
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: DesignTokens.paddingHorizontal,
                      ),
                      child: Text(
                        translate('Neueste Beiträge'),
                        style: AppFonts.uiStyle(
                          textStyle: theme.textTheme.headlineSmall?.copyWith(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ) ??
                              const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: 12)),

                  // Paginated content list
                  if (!_initialLoaded)
                    SliverToBoxAdapter(
                      child: SkeletonShimmer(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            children: List.generate(
                              4,
                              (_) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Row(
                                  children: const [
                                    SkeletonBox(width: 80, height: 80, radius: 12),
                                    SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          SkeletonBox(width: double.infinity, height: 14, radius: 4),
                                          SizedBox(height: 8),
                                          SkeletonBox(width: 160, height: 12, radius: 4),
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
                    )
                  else if (_allContent.isEmpty && !_loadFailed)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                            child: Text(translate('Keine Inhalte verfügbar'))),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: DesignTokens.paddingHorizontal,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final item = _allContent[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: RecommendedContentTile(
                                item: item,
                                onTap: () => _navigateToContent(context, item),
                              ),
                            );
                          },
                          childCount: _allContent.length,
                        ),
                      ),
                    ),

                  if (_loadFailed)
                    SliverToBoxAdapter(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Column(children: [
                            Text(context.tr('error_loading')),
                            const SizedBox(height: 8),
                            FilledButton.icon(
                              onPressed: _loadContent,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: Text(context.tr('try_again')),
                            ),
                          ]),
                        ),
                      ),
                    ),

                  // Loading more indicator
                  if (_isLoadingMore)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: const MoreSkeleton(),
                      ),
                    ),

                  ],

                  // Bottom spacing
                  SliverToBoxAdapter(
                    child: Consumer(
                      builder: (context, ref, _) {
                        final hasAudio = ref.watch(currentAudioProvider) != null;
                        return SizedBox(height: hasAudio
                            ? DesignTokens.overlayPaddingWithMiniPlayer
                            : DesignTokens.overlayPaddingBase);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Floating button: Bible reading plans
          Positioned(
            right: DesignTokens.paddingHorizontal,
            bottom: _fabBottomOffset(),
            child: _BibleReadingPlanButton(
              onTap: () => openBibleReadingPlan(context),
            ),
          ),
        ],
      ),
      ),
    );
  }

  /// Just above the floating navbar (higher when the mini player shows).
  double _fabBottomOffset() {
    final hasAudio = ref.watch(currentAudioProvider) != null;
    final navBarTopOffset = ref.watch(miniPlayerBottomOffsetProvider);
    return navBarTopOffset + 16 + (hasAudio ? 80 : 0);
  }

  void _navigateToContent(BuildContext context, RecommendedItem item) {
    if (item.isVideo && item.video != null) {
      Navigator.push(
        context,
        FadePageRoute(
          settings: const RouteSettings(name: kVideoPlayerRouteName),
          builder: (context) => VideoPlayerScreen(
            videoUrl: item.video!.videoUrl,
            title: item.video!.displayTitle,
            description: item.video!.description,
            imageUrl: item.video!.imageUrl,
            shareContentId: item.video!.contentId.isNotEmpty
                ? item.video!.contentId
                : item.video!.id,
          ),
        ),
      );
    } else if (item.isMessage && item.message != null) {
      Navigator.push(
        context,
        FadePageRoute(
          builder: (context) => MessageDetailScreen(message: item.message!),
        ),
      );
    } else if (item.post != null) {
      Navigator.push(
        context,
        FadePageRoute(
          builder: (context) => PostDetailScreen(post: item.post!),
        ),
      );
    }
  }
}

/// Greeting by time of day; on Sundays always "Shalom".
String greetingKey(DateTime now) {
  if (now.weekday == DateTime.sunday) return 'greeting_shalom';
  final h = now.hour;
  if (h >= 5 && h < 11) return 'greeting_morning';
  if (h >= 11 && h < 14) return 'greeting_midday';
  if (h >= 14 && h < 18) return 'greeting_afternoon';
  if (h >= 18 && h < 22) return 'greeting_evening';
  return 'greeting_night';
}

/// Round red button (bottom right, above the navbar) that opens the Bible
/// reading plans. Shows a small green check once today's reading is done.
class _BibleReadingPlanButton extends ConsumerWidget {
  final VoidCallback onTap;

  const _BibleReadingPlanButton({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(biblePlanProvider);
    final doneToday = state.plan != null && !state.isOver && state.isDayDone(state.todayDay);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: DesignTokens.primaryRed,
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: Colors.black.withValues(alpha: 0.3),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: const SizedBox(
              width: 56,
              height: 56,
              child: Icon(Icons.menu_book_rounded, color: Colors.white, size: 26),
            ),
          ),
        ),
        Positioned(
          right: -2,
          top: -2,
          child: AnimatedScale(
            scale: doneToday ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            curve: Curves.elasticOut,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: DesignTokens.successColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
