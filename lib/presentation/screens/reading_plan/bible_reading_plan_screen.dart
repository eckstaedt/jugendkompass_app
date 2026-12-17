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
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_chapter_reader.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_plan_picker.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/day_done_celebration.dart';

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
    final state = ref.watch(biblePlanProvider);
    final plan = state.plan;

    return Scaffold(
      appBar: AppBar(
        title: Text(plan == null ? bpText('bp_title') : bpText(plan.titleKey)),
        centerTitle: true,
        actions: plan == null
            ? null
            : [
                IconButton(
                  tooltip: bpText('bp_reminder'),
                  icon: Icon(
                    BiblePlanReminderService.instance.enabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  ),
                  onPressed: () => _reminderSettings(context),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) => _menu(context, v, plan),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'switch', child: Text(bpText('bp_switch'))),
                    PopupMenuItem(value: 'restart', child: Text(bpText('bp_restart'))),
                  ],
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

  Future<void> _menu(BuildContext context, String action, BiblePlan plan) async {
    if (action == 'switch') {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(bpText('bp_switch')), centerTitle: true),
          body: BiblePlanPicker(onPicked: () => Navigator.of(context).pop()),
        ),
      ));
      setState(() => _viewedDay = null);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(bpText('bp_restart')),
        content: Text(bpText('bp_restart_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(bpText('bp_cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(bpText('bp_restart'))),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(biblePlanProvider.notifier).activate(plan.id, restart: true);
      setState(() => _viewedDay = null);
    }
  }

  Future<void> _reminderSettings(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const _ReminderSheet(),
    );
    if (mounted) setState(() {});
  }
}

class _PlanView extends ConsumerWidget {
  final BiblePlanState state;
  final int viewedDay;
  final ValueChanged<int> onDay;

  const _PlanView({super.key, required this.state, required this.viewedDay, required this.onDay});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = state.plan!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary;
    final day = plan.days[viewedDay - 1];
    final today = state.todayDay;
    final done = state.isDayDone(viewedDay);
    final date = BibleReadingPlanService.instance.dateOf(plan, viewedDay);
    final hasAudio = ref.watch(currentAudioProvider) != null;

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
      padding: EdgeInsets.fromLTRB(
        DesignTokens.paddingHorizontal,
        4,
        DesignTokens.paddingHorizontal,
        (hasAudio ? DesignTokens.overlayPaddingWithMiniPlayer : DesignTokens.overlayPaddingBase) - 40,
      ),
      children: [
        // ── Progress ──
        _Progress(plan: plan, completed: state.completedDays),
        const SizedBox(height: 18),

        // ── Day navigator ──
        Row(
          children: [
            IconButton(
              onPressed: viewedDay > 1 ? () => onDay(viewedDay - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded, size: 32),
            ),
            Expanded(
              child: GestureDetector(
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -200 && viewedDay < plan.totalDays) onDay(viewedDay + 1);
                  if (v > 200 && viewedDay > 1) onDay(viewedDay - 1);
                },
                child: Column(
                  children: [
                    Text(
                      bpText('bp_day_of', {'day': viewedDay, 'total': plan.totalDays}),
                      textAlign: TextAlign.center,
                      style: AppFonts.uiStyle(
                        textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(_formatDate(date), style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                    const SizedBox(height: 2),
                    if (viewedDay == today)
                      Text(
                        bpText('bp_today'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: plan.color,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: () => onDay(today),
                        child: Text(
                          bpText('bp_jump_today'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: plan.color,
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline,
                            decorationColor: plan.color,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: viewedDay < plan.totalDays ? () => onDay(viewedDay + 1) : null,
              icon: const Icon(Icons.chevron_right_rounded, size: 32),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // ── Key verse ──
        _KeyVerseCard(key: ValueKey('${plan.id}-$viewedDay'), chapters: day.chapters, color: plan.color),
        const SizedBox(height: 14),

        // ── Chapters ──
        for (var i = 0; i < day.chapters.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ChapterTile(
              label: day.chapters[i].label,
              checked: state.isChecked(viewedDay, i),
              color: plan.color,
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
          ),

        // ── Done / mark all ──
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, a) => SizeTransition(
            sizeFactor: a,
            child: FadeTransition(opacity: a, child: child),
          ),
          child: done
              ? _DoneBanner(key: const ValueKey('done'), day: viewedDay)
              : day.chapters.length > 1
                  ? Container(
                      key: const ValueKey('all'),
                      width: double.infinity,
                      padding: const EdgeInsets.only(top: 4),
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          HapticFeedback.selectionClick();
                          afterTick(await ref.read(biblePlanProvider.notifier).setDay(viewedDay, true));
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: plan.color,
                          side: BorderSide(color: plan.color.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                          ),
                        ),
                        icon: const Icon(Icons.done_all_rounded),
                        label: Text(bpText('bp_mark_all')),
                      ),
                    )
                  : const SizedBox(key: ValueKey('none'), width: double.infinity),
        ),

        // ── Favourite verses ──
        const SizedBox(height: 28),
        const _Favorites(),
      ],
    );
  }

  static String _formatDate(DateTime d) {
    final code = AppTranslations.currentLanguage.locale.languageCode;
    for (final locale in [code, 'de_DE']) {
      try {
        return DateFormat('EEEE, d. MMMM yyyy', locale).format(d);
      } catch (_) {}
    }
    return '${d.day}.${d.month}.${d.year}';
  }
}

class _Progress extends StatelessWidget {
  final BiblePlan plan;
  final int completed;
  const _Progress({required this.plan, required this.completed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: completed / plan.totalDays),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              backgroundColor: plan.color.withValues(alpha: isDark ? 0.18 : 0.12),
              valueColor: AlwaysStoppedAnimation(plan.color),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          bpText('bp_progress', {'done': completed, 'total': plan.totalDays}),
          style: theme.textTheme.bodySmall?.copyWith(
            color: isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _KeyVerseCard extends ConsumerStatefulWidget {
  final List<BibleReadingChapter> chapters;
  final Color color;
  const _KeyVerseCard({super.key, required this.chapters, required this.color});

  @override
  ConsumerState<_KeyVerseCard> createState() => _KeyVerseCardState();
}

class _KeyVerseCardState extends ConsumerState<_KeyVerseCard> {
  late final BibleKeyVerse? _key = BibleKeyVerses.forReading(widget.chapters);
  late Future<String?> _text = _load();

  Future<String?> _load() async {
    final k = _key;
    if (k == null) return null;
    final verses = await BibleTextService.instance.chapter(k.book, k.chapter);
    for (final v in verses) {
      if (v.number == k.verse) return v.text;
    }
    return null;
  }

  @override
  void didUpdateWidget(covariant _KeyVerseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Language switch → text in the new translation.
    _text = _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final k = _key;
    if (k == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final id = FavoriteVerse.id(k.book, k.chapter, k.verse);
    final saved = ref.watch(collectionProvider).any((i) => i.type == CollectionItemType.verse && i.id == id);

    return FutureBuilder<String?>(
      future: _text,
      builder: (context, snap) {
        final text = snap.data;
        return Material(
          color: widget.color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          child: InkWell(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
            onTap: () => showBibleChapterReader(context, book: k.book, chapter: k.chapter, highlightVerse: k.verse),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 6, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.format_quote_rounded, size: 18, color: widget.color),
                            const SizedBox(width: 6),
                            Text(
                              bpText(k.curated ? 'bp_key_verse' : 'bp_from_reading').toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: widget.color,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 250),
                          alignment: Alignment.topLeft,
                          child: text == null
                              ? (snap.connectionState == ConnectionState.done
                                  ? Text(bpText('bp_load_error'), style: theme.textTheme.bodySmall)
                                  : const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 6),
                                      child: LinearProgressIndicator(minHeight: 2),
                                    ))
                              : Text(
                                  '„$text“',
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontStyle: FontStyle.italic,
                                    height: 1.45,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          FavoriteVerse.reference(k.book, k.chapter, k.verse),
                          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: bpText('bp_favorites'),
                    onPressed: text == null
                        ? null
                        : () async {
                            HapticFeedback.selectionClick();
                            await ref
                                .read(collectionProvider.notifier)
                                .toggleCollection(FavoriteVerse.item(k.book, k.chapter, k.verse, text));
                            if (context.mounted) {
                              SnackBarUtils.show(context, bpText(saved ? 'bp_verse_removed' : 'bp_verse_saved'));
                            }
                          },
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                      child: Icon(
                        saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        key: ValueKey(saved),
                        color: DesignTokens.primaryRed,
                      ),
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

class _ChapterTile extends StatelessWidget {
  final String label;
  final bool checked;
  final Color color;
  final VoidCallback onToggle;
  final VoidCallback onRead;

  const _ChapterTile({
    required this.label,
    required this.checked,
    required this.color,
    required this.onToggle,
    required this.onRead,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary;
    return Material(
      color: isDark ? DesignTokens.darkCardBackground : DesignTokens.cardBackground,
      borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutBack,
                width: 30,
                height: 30,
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
                  child: const Icon(Icons.check_rounded, size: 19, color: Colors.white),
                ),
              ),
              const SizedBox(width: 14),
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
              TextButton.icon(
                onPressed: onRead,
                style: TextButton.styleFrom(foregroundColor: color),
                icon: const Icon(Icons.menu_book_rounded, size: 18),
                label: Text(bpText('bp_read')),
              ),
            ],
          ),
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

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet();

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  final _r = BiblePlanReminderService.instance;

  String get _time =>
      '${_r.hour.toString().padLeft(2, '0')}:${_r.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: Text(bpText('bp_reminder'), style: theme.textTheme.titleMedium),
            subtitle: Text(_r.enabled ? bpText('bp_reminder_at', {'time': _time}) : bpText('bp_reminder_off')),
            value: _r.enabled,
            activeThumbColor: DesignTokens.primaryRed,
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
              leading: const Icon(Icons.schedule_rounded),
              title: Text(bpText('bp_reminder_at', {'time': _time})),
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
        ],
      ),
    );
  }
}
