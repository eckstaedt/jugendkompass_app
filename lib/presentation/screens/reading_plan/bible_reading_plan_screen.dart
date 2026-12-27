import 'package:jugendkompass_app/domain/providers/current_day_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/bible_reading_plan_model.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/favorite_verse.dart';
import 'package:jugendkompass_app/data/services/bible_key_verses.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/bible_text_service.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_chapter_reader.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_plan_picker.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/day_done_celebration.dart';

/// Opens the reading plan full screen (bottom navbar hidden, so nothing is
/// covered).
Future<void> openBibleReadingPlan(BuildContext context) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: kBiblePlanRouteName),
        builder: (_) => const BibleReadingPlanScreen(),
      ),
    );

Color _mutedOf(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? DesignTokens.darkTextSecondary
    : DesignTokens.textSecondary;

Color _cardOf(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? DesignTokens.darkCardBackground
    : DesignTokens.cardBackground;

const _accent = DesignTokens.primaryRed;

/// Accent for icons and small text: the dark red is too dark on a dark
/// background, so dark mode uses the light red.
Color _accentOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? DesignTokens.primaryRedOnDark : DesignTokens.primaryRed;

/// Bible reading plans: picker (no plan yet) or the active plan with today's
/// reading, key verse, ticking off and favourite verses.
class BibleReadingPlanScreen extends ConsumerStatefulWidget {
  const BibleReadingPlanScreen({super.key});

  @override
  ConsumerState<BibleReadingPlanScreen> createState() => _BibleReadingPlanScreenState();
}

class _BibleReadingPlanScreenState extends ConsumerState<BibleReadingPlanScreen> {
  int? _viewedDay;

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    // New day: back to today's reading.
    ref.listen(currentDayProvider, (_, _) => setState(() => _viewedDay = null));
    final state = ref.watch(biblePlanProvider);
    final plan = state.plan;

    return Scaffold(
      appBar: AppBar(
        title: Text(plan == null ? bpText('bp_title') : plan.title),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: bpText('bp_custom_create'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              HapticFeedback.selectionClick();
              if (await createBiblePlan(context, ref) && mounted) setState(() => _viewedDay = null);
            },
          ),
          if (plan != null)
            IconButton(
              tooltip: bpText('bp_settings'),
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => _settings(context, plan),
            ),
        ],
      ),
      body: plan == null
          ? BiblePlanPicker(onPicked: () => setState(() => _viewedDay = null))
          : _PlanView(
              key: ValueKey(plan.id),
              state: state,
              viewedDay: (_viewedDay ?? state.todayDay).clamp(1, plan.totalDays),
              onDay: (d) => setState(() => _viewedDay = d),
            ),
    );
  }

  Future<void> _settings(BuildContext context, BiblePlan plan) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _SettingsSheet(ownPlan: plan.group == BiblePlanGroup.custom),
    );
    if (!mounted) return;
    setState(() {});
    if (action == 'switch') {
      await Navigator.of(this.context).push(MaterialPageRoute<void>(
        settings: const RouteSettings(name: kBiblePlanRouteName),
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(bpText('bp_switch')), centerTitle: true),
          body: BiblePlanPicker(onPicked: () => Navigator.of(context).pop()),
        ),
      ));
      if (mounted) setState(() => _viewedDay = null);
    } else if (action == 'edit') {
      if (await editBiblePlan(this.context, ref, plan.id) && mounted) setState(() => _viewedDay = null);
    } else if (action == 'restart') {
      if (!await confirmBiblePlanRestart(this.context)) return;
      await ref.read(biblePlanProvider.notifier).activate(plan.id, restart: true);
      if (mounted) setState(() => _viewedDay = null);
    }
  }
}

class _PlanView extends ConsumerStatefulWidget {
  final BiblePlanState state;
  final int viewedDay;
  final ValueChanged<int> onDay;

  const _PlanView({super.key, required this.state, required this.viewedDay, required this.onDay});

  @override
  ConsumerState<_PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends ConsumerState<_PlanView> {
  /// Previously shown day (direction of the slide when switching days).
  late int _lastDay = widget.viewedDay;

  @override
  void initState() {
    super.initState();
    _prefetch();
  }

  @override
  void didUpdateWidget(covariant _PlanView old) {
    super.didUpdateWidget(old);
    if (old.viewedDay != widget.viewedDay) {
      _lastDay = old.viewedDay;
      _prefetch();
    }
  }

  /// Loads the day's chapters (and the key verse's chapter) in the background,
  /// so key verse and reader open without waiting.
  void _prefetch() {
    final plan = widget.state.plan!;
    final day = plan.days[widget.viewedDay - 1];
    final k = BibleKeyVerses.forReading(day.chapters);
    BibleTextService.instance.prefetch([
      if (k != null) (k.book, k.chapter),
      for (final c in day.chapters) (c.book, c.chapter),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final viewedDay = widget.viewedDay;
    final plan = state.plan!;
    final theme = Theme.of(context);
    final muted = _mutedOf(context);
    final day = plan.days[viewedDay - 1];
    final today = state.todayDay;
    final done = state.isDayDone(viewedDay);
    final date = BibleReadingPlanService.instance.dateOf(plan, viewedDay);

    Future<void> afterTick(BiblePlanTick tick) async {
      if (!context.mounted || tick == BiblePlanTick.none) return;
      final big = tick == BiblePlanTick.planDone;
      await showDayDoneCelebration(
        context,
        title: big ? bpText('bp_plan_done') : bpText('bp_day_done', {'day': viewedDay}),
        subtitle: big ? bpText('bp_plan_done_sub') : bpText('bp_day_done_sub'),
        big: big,
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(0, 4, 0, MediaQuery.paddingOf(context).bottom + 32),
      children: [
        // ── Progress + date ──
        _Entrance(
          index: 0,
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
          child: _Header(
            plan: plan,
            completed: state.completedDays,
            viewedDay: viewedDay,
            date: date,
            isToday: viewedDay == today,
            onToday: () => widget.onDay(today),
          ),
        ),
        ),
        const SizedBox(height: 14),

        // ── Days ──
        _Entrance(
          index: 1,
          child: _DayStrip(
            state: state,
            selected: viewedDay,
            onDay: (d) {
              HapticFeedback.selectionClick();
              widget.onDay(d);
            },
          ),
        ),
        const SizedBox(height: 20),

        // ── Reading ──
        _Entrance(
          index: 2,
          child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, a) {
              final forward = viewedDay >= _lastDay;
              return FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: Offset(forward ? 0.12 : -0.12, 0), end: Offset.zero).animate(a),
                  child: child,
                ),
              );
            },
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: GestureDetector(
            key: ValueKey(viewedDay),
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -250 && viewedDay < plan.totalDays) widget.onDay(viewedDay + 1);
              if (v > 250 && viewedDay > 1) widget.onDay(viewedDay - 1);
            },
            child: Material(
              color: _cardOf(context),
              borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
                    child: Text(
                      bpText('bp_reading').toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: muted,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  for (var i = 0; i < day.chapters.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: 62, color: muted.withValues(alpha: 0.15)),
                    _ChapterTile(
                      label: day.chapters[i].label,
                      checked: state.isChecked(viewedDay, i),
                      onToggle: () async {
                        HapticFeedback.selectionClick();
                        afterTick(await ref.read(biblePlanProvider.notifier).toggle(viewedDay, i));
                      },
                      onRead: () => showBibleChapterReader(
                        context,
                        book: day.chapters[i].book,
                        chapter: day.chapters[i].chapter,
                      ),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, a) => SizeTransition(
                        sizeFactor: a,
                        child: FadeTransition(opacity: a, child: child),
                      ),
                      child: done
                          ? _DoneBanner(key: const ValueKey('done'), day: viewedDay)
                          : SizedBox(
                              key: const ValueKey('all'),
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () async {
                                  HapticFeedback.selectionClick();
                                  afterTick(await ref.read(biblePlanProvider.notifier).setDay(viewedDay, true));
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: _accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                                  ),
                                ),
                                icon: const Icon(Icons.done_all_rounded),
                                label: Text(
                                  bpText('bp_mark_all'),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
        ),
        const SizedBox(height: 14),

        // ── Key verse ──
        _Entrance(
          index: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
              ),
              child: _KeyVerseCard(key: ValueKey('${plan.id}-$viewedDay-${day.chapters.map((c) => '${c.book}.${c.chapter}').join('_')}'), chapters: day.chapters),
            ),
          ),
        ),

        // ── Favourite verses ──
        if (ref.watch(bibleShowFavoritesProvider)) ...[
          const SizedBox(height: 28),
          const _Entrance(
            index: 4,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
              child: _Favorites(),
            ),
          ),
        ],
      ],
    );
  }
}

String _formatDate(DateTime d) {
  final code = AppTranslations.currentLanguage.locale.languageCode;
  for (final locale in [code, 'de_DE']) {
    try {
      return DateFormat('EEEE, d. MMMM', locale).format(d);
    } catch (_) {}
  }
  return '${d.day}.${d.month}.';
}

class _Header extends StatelessWidget {
  final BiblePlan plan;
  final int completed;
  final int viewedDay;
  final DateTime date;
  final bool isToday;
  final VoidCallback onToday;

  const _Header({
    required this.plan,
    required this.completed,
    required this.viewedDay,
    required this.date,
    required this.isToday,
    required this.onToday,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _mutedOf(context);
    final progress = completed / plan.totalDays;
    return Row(
      children: [
        SizedBox(
          width: 58,
          height: 58,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: progress),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: v == 0 ? 0.001 : v,
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  backgroundColor: _accent.withValues(alpha: 0.12),
                  valueColor: const AlwaysStoppedAnimation(_accent),
                ),
                Center(
                  child: Text(
                    '${(v * 100).round()}%',
                    style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bpText('bp_day_of', {'day': viewedDay, 'total': plan.totalDays}),
                style: AppFonts.uiStyle(
                  textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_formatDate(date)} · ${bpText('bp_progress', {'done': completed, 'total': plan.totalDays})}',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
        if (!isToday)
          TextButton(
            onPressed: onToday,
            style: TextButton.styleFrom(foregroundColor: _accent),
            child: Text(bpText('bp_today'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }
}

/// Horizontal list of days: number, weekday, tick when done, ring = today.
class _DayStrip extends StatefulWidget {
  final BiblePlanState state;
  final int selected;
  final ValueChanged<int> onDay;
  const _DayStrip({required this.state, required this.selected, required this.onDay});

  @override
  State<_DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<_DayStrip> {
  static const _w = 52.0;
  static const _gap = 8.0;
  late final _scroll = ScrollController(initialScrollOffset: _offsetFor(widget.selected));

  double _offsetFor(int day) => ((day - 3) * (_w + _gap)).clamp(0, double.infinity).toDouble();

  @override
  void didUpdateWidget(covariant _DayStrip old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected && _scroll.hasClients) {
      _scroll.animateTo(
        _offsetFor(widget.selected).clamp(0, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _mutedOf(context);
    final plan = widget.state.plan!;
    final code = AppTranslations.currentLanguage.locale.languageCode;
    String weekday(DateTime d) {
      try {
        return DateFormat.E(code).format(d);
      } catch (_) {
        return DateFormat.E('de').format(d);
      }
    }

    return SizedBox(
      height: 72,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
        itemCount: plan.totalDays,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, i) {
          final d = i + 1;
          final selected = d == widget.selected;
          final done = widget.state.isDayDone(d);
          final isToday = d == widget.state.todayDay;
          final date = BibleReadingPlanService.instance.dateOf(plan, d);
          final fg = selected ? Colors.white : null;
          return _Pressable(
            onTap: () => widget.onDay(d),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: _w,
              decoration: BoxDecoration(
                color: selected ? _accent : _cardOf(context),
                borderRadius: BorderRadius.circular(16),
                border: isToday && !selected ? Border.all(color: _accent, width: 1.5) : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    weekday(date),
                    style: theme.textTheme.labelSmall?.copyWith(color: selected ? Colors.white70 : muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$d',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: fg),
                  ),
                  const SizedBox(height: 2),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, a) => ScaleTransition(
                      scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
                      child: child,
                    ),
                    child: Icon(
                      done ? Icons.check_circle_rounded : Icons.circle_outlined,
                      key: ValueKey(done),
                      size: 13,
                      color: done
                          ? (selected ? Colors.white : DesignTokens.successColor)
                          : (selected ? Colors.white54 : muted.withValues(alpha: 0.5)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _KeyVerseCard extends ConsumerStatefulWidget {
  final List<BibleReadingChapter> chapters;
  const _KeyVerseCard({super.key, required this.chapters});

  @override
  ConsumerState<_KeyVerseCard> createState() => _KeyVerseCardState();
}

class _KeyVerseCardState extends ConsumerState<_KeyVerseCard> {
  late final BibleKeyVerse? _key = BibleKeyVerses.forReading(widget.chapters);
  String? _translation;
  Future<String?>? _text;

  static String? _pick(List<BibleVerse> verses, int nr) {
    for (final v in verses) {
      if (v.number == nr) return v.text;
    }
    return null;
  }

  /// Loads again only when the translation changed (not on every rebuild).
  Future<String?>? _ensure() {
    final k = _key;
    if (k == null) return null;
    final tr = BibleTextService.current.id;
    if (_text != null && tr == _translation) return _text;
    _translation = tr;
    final cached = BibleTextService.instance.cached(k.book, k.chapter);
    return _text = cached != null
        ? SynchronousFuture(_pick(cached, k.verse))
        : BibleTextService.instance.chapter(k.book, k.chapter).then<String?>((v) => _pick(v, k.verse)).catchError((Object _) {
            _text = null; // offline: try again on the next build
            return null;
          });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    ref.watch(bibleTranslationRevisionProvider);
    final showFavorites = ref.watch(bibleShowFavoritesProvider);
    final k = _key;
    final future = _ensure();
    if (k == null || future == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final id = FavoriteVerse.id(k.book, k.chapter, k.verse);
    final saved = ref.watch(collectionProvider).any((i) => i.type == CollectionItemType.verse && i.id == id);

    return FutureBuilder<String?>(
      future: future,
      builder: (context, snap) {
        final text = snap.data;
        final failed = snap.connectionState == ConnectionState.done && text == null;
        return Material(
          color: theme.brightness == Brightness.dark
              ? DesignTokens.primaryRedOnDark.withValues(alpha: 0.10)
              : _accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          child: InkWell(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
            onTap: () => showBibleChapterReader(context, book: k.book, chapter: k.chapter, highlightVerse: k.verse),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bpText(k.curated ? 'bp_key_verse' : 'bp_from_reading').toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _accentOf(context),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          alignment: Alignment.topLeft,
                          child: text != null
                              ? _FadeIn(child: Text(
                                  '„$text“',
                                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
                                ))
                              : failed
                                  ? Text(bpText('bp_load_error'), style: theme.textTheme.bodySmall)
                                  : const _TextPlaceholder(),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                FavoriteVerse.reference(k.book, k.chapter, k.verse),
                                style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            if (showFavorites && text != null)
                              _Pressable(
                                onTap: () async {
                                  HapticFeedback.mediumImpact();
                                  await ref
                                      .read(collectionProvider.notifier)
                                      .toggleCollection(FavoriteVerse.item(k.book, k.chapter, k.verse, text));
                                  if (context.mounted) {
                                    SnackBarUtils.show(context, bpText(saved ? 'bp_verse_removed' : 'bp_verse_saved'));
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 300),
                                    transitionBuilder: (child, a) => ScaleTransition(
                                      scale: CurvedAnimation(parent: a, curve: Curves.elasticOut),
                                      child: child,
                                    ),
                                    child: Icon(
                                      saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                      key: ValueKey(saved),
                                      size: 20,
                                      color: _accentOf(context).withValues(alpha: saved ? 1 : 0.6),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Two grey lines while the verse loads (instead of a spinner).
class _TextPlaceholder extends StatelessWidget {
  const _TextPlaceholder();

  @override
  Widget build(BuildContext context) {
    final c = _mutedOf(context).withValues(alpha: 0.18);
    Widget line(double f) => FractionallySizedBox(
          widthFactor: f,
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            height: 12,
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(6)),
          ),
        );
    return Column(children: [line(1), line(0.7)]);
  }
}

class _ChapterTile extends StatelessWidget {
  final String label;
  final bool checked;
  final VoidCallback onToggle;
  final VoidCallback onRead;

  const _ChapterTile({
    required this.label,
    required this.checked,
    required this.onToggle,
    required this.onRead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = _mutedOf(context);
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 8, 6),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutBack,
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: checked ? DesignTokens.successColor : Colors.transparent,
                border: Border.all(
                  color: checked ? DesignTokens.successColor : (isDark ? DesignTokens.darkIconGrey : DesignTokens.iconGrey),
                  width: 2,
                ),
              ),
              child: AnimatedScale(
                scale: checked ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.elasticOut,
                child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 200),
                style: (theme.textTheme.bodyLarge ?? const TextStyle()).copyWith(
                  fontWeight: FontWeight.w600,
                  decoration: checked ? TextDecoration.lineThrough : null,
                  color: checked ? muted : theme.textTheme.bodyLarge?.color,
                ),
                child: Text(label),
              ),
            ),
            _Pressable(
              onTap: onRead,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _accentOf(context).withValues(alpha: isDark ? 0.16 : 0.08),
                  shape: BoxShape.circle,
                ),
                child: Tooltip(
                  message: bpText('bp_read'),
                  child: Icon(Icons.menu_book_rounded, size: 20, color: _accentOf(context)),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

/// Plan settings: reminder, Bible translation, switch plan, restart.
/// Pops 'switch' or 'restart' when one of those was chosen.
class _SettingsSheet extends ConsumerStatefulWidget {
  /// The active plan was made by the user (can be edited).
  final bool ownPlan;
  const _SettingsSheet({required this.ownPlan});

  @override
  ConsumerState<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<_SettingsSheet> {
  final _r = BiblePlanReminderService.instance;

  String get _time => '${_r.hour.toString().padLeft(2, '0')}:${_r.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _mutedOf(context);
    final current = BibleTextService.current;

    Widget section(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
          child: Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(color: muted, fontWeight: FontWeight.w800, letterSpacing: 0.8),
          ),
        );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              secondary: const Icon(Icons.notifications_active_outlined),
              title: Text(bpText('bp_reminder')),
              subtitle: Text(_r.enabled ? bpText('bp_reminder_at', {'time': _time}) : bpText('bp_reminder_off')),
              value: _r.enabled,
              activeThumbColor: _accent,
              onChanged: (v) async {
                if (v && !await _r.requestPermission() && context.mounted) {
                  SnackBarUtils.show(context, bpText('bp_reminder_denied'));
                }
                await _r.setEnabled(v);
                if (mounted) setState(() {});
              },
            ),
            if (_r.enabled)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.schedule_rounded),
                title: Text(_time),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(hour: _r.hour, minute: _r.minute),
                  );
                  if (picked == null) return;
                  await _r.setTime(picked.hour, picked.minute);
                  if (mounted) setState(() {});
                },
              ),
            section(bpText('bp_title')),
            if (widget.ownPlan)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.edit_outlined),
                title: Text(bpText('bp_custom_edit')),
                onTap: () => Navigator.pop(context, 'edit'),
              ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.restart_alt_rounded),
              title: Text(bpText('bp_restart')),
              onTap: () => Navigator.pop(context, 'restart'),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.swap_horiz_rounded),
              title: Text(bpText('bp_switch')),
              onTap: () => Navigator.pop(context, 'switch'),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              secondary: const Icon(Icons.favorite_border_rounded),
              title: Text(bpText('bp_show_favorites')),
              subtitle: Text(bpText('bp_show_favorites_sub')),
              value: ref.watch(bibleShowFavoritesProvider),
              activeThumbColor: _accent,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                setBibleShowFavorites(ref, v);
              },
            ),
            if (BibleTextService.available.length > 1)
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 24),
                  childrenPadding: const EdgeInsets.only(left: 16),
                  leading: const Icon(Icons.translate_rounded),
                  title: Text(bpText('bp_translation_title')),
                  subtitle: Text(current.name, style: TextStyle(color: muted)),
                  children: [
                    for (final t in BibleTextService.available)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        title: Text(t.name),
                        trailing: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: t.id == current.id
                              ? const Icon(Icons.check_rounded, color: _accent, key: ValueKey('on'))
                              : const SizedBox(width: 24, key: ValueKey('off')),
                        ),
                        onTap: () async {
                          HapticFeedback.selectionClick();
                          await BibleTextService.select(t.id);
                          ref.read(bibleTranslationRevisionProvider.notifier).state++;
                          if (mounted) setState(() {});
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DoneBanner extends StatelessWidget {
  final int day;
  const _DoneBanner({super.key, required this.day});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final green = theme.brightness == Brightness.dark ? DesignTokens.darkSuccessColor : DesignTokens.successColor;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: green.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_rounded, color: green),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              bpText('bp_day_done', {'day': day}),
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700, color: green),
            ),
          ),
        ],
      ),
    );
  }
}

class _Favorites extends ConsumerWidget {
  const _Favorites();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verses = ref.watch(bibleFavoriteVersesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.favorite_rounded, color: DesignTokens.primaryRed, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                bpText('bp_favorites'),
                style: AppFonts.uiStyle(
                  textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => showBibleVersePicker(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(bpText('bp_add_verse')),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (verses.isEmpty)
          Text(bpText('bp_favorites_empty'), style: theme.textTheme.bodySmall?.copyWith(color: muted))
        else
          for (final item in verses)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Dismissible(
                key: ValueKey('fav-${item.id}'),
                direction: DismissDirection.endToStart,
                onDismissed: (_) =>
                    ref.read(collectionProvider.notifier).removeFromCollection(item.id, item.type),
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 16),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                  ),
                  child: const Icon(Icons.delete_rounded, color: Colors.white),
                ),
                child: FavoriteVerseCard(item: item),
              ),
            ),
      ],
    );
  }
}

/// Card of a saved verse (also used under "Gespeichert"). Tap = read in context.
class FavoriteVerseCard extends StatelessWidget {
  final CollectionItem item;
  const FavoriteVerseCard({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final p = FavoriteVerse.parts(item);
    return Material(
      color: isDark ? DesignTokens.darkCardBackground : DesignTokens.cardBackground,
      borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      child: InkWell(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        onTap: p == null
            ? null
            : () => showBibleChapterReader(context, book: p.book, chapter: p.chapter, highlightVerse: p.verse),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '„${item.description ?? ''}“',
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic, height: 1.4),
              ),
              const SizedBox(height: 6),
              Text(
                FavoriteVerse.label(item),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: DesignTokens.primaryRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fades + slides a section in shortly after the screen opens (staggered).
class _Entrance extends StatelessWidget {
  final int index;
  final Widget child;
  const _Entrance({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 70),
      curve: Interval(index * 0.12 / (1 + index * 0.12), 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child),
      ),
      child: child,
    );
  }
}

/// Fades its child in once.
class _FadeIn extends StatelessWidget {
  final Widget child;
  const _FadeIn({required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (context, t, child) => Opacity(opacity: t, child: child),
        child: child,
      );
}

/// Shrinks slightly while pressed (tactile feel), then calls [onTap].
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _Pressable({required this.child, required this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.88 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
