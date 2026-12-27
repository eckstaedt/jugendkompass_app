import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/services/year_stats_service.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/localization/bible_books.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/favorite_verse.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_text_service.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [book] [chapter] as a sheet. Tapping a verse saves it as favourite.
Future<void> showBibleChapterReader(
  BuildContext context, {
  required String book,
  required int chapter,
  int? highlightVerse,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 1,
      expand: false,
      builder: (context, controller) => _ReaderSheet(
        book: book,
        chapter: chapter,
        highlightVerse: highlightVerse,
        scrollController: controller,
      ),
    ),
  );
}

/// Book → chapter picker, then the reader (to add any verse as favourite).
Future<void> showBibleVersePicker(BuildContext context) async {
  final picked = await showModalBottomSheet<(String, int)>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _BookChapterPicker(),
  );
  if (picked != null && context.mounted) {
    await showBibleChapterReader(context, book: picked.$1, chapter: picked.$2);
  }
}

BoxDecoration _sheetDecoration(BuildContext context) => BoxDecoration(
      color: Theme.of(context).brightness == Brightness.dark
          ? DesignTokens.darkAppBackground
          : DesignTokens.getAppBackground(Brightness.light),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    );

Widget _grabber(BuildContext context) => Center(
      child: Container(
        width: 40,
        height: 5,
        margin: const EdgeInsets.only(top: 10, bottom: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );

class _ReaderSheet extends ConsumerStatefulWidget {
  final String book;
  final int chapter;
  final int? highlightVerse;
  final ScrollController scrollController;

  const _ReaderSheet({
    required this.book,
    required this.chapter,
    required this.highlightVerse,
    required this.scrollController,
  });

  @override
  ConsumerState<_ReaderSheet> createState() => _ReaderSheetState();
}

class _ReaderSheetState extends ConsumerState<_ReaderSheet> {
  late int _chapter = widget.chapter;
  late Future<List<BibleVerse>> _verses = _load();
  bool _scrolled = false;

  Future<List<BibleVerse>> _load() {
    final svc = BibleTextService.instance;
    if (_chapter < BiblePlanCatalog.chaptersOf(widget.book)) {
      svc.prefetch([(widget.book, _chapter + 1)]);
    }
    final cached = svc.cached(widget.book, _chapter);
    return cached != null ? SynchronousFuture(cached) : svc.chapter(widget.book, _chapter);
  }

  @override
  void initState() {
    super.initState();
    YearStatsService.instance.add(YearStat.bibleChapters);
  }

  void _go(int chapter) {
    YearStatsService.instance.add(YearStat.bibleChapters);
    setState(() {
      _chapter = chapter;
      _verses = _load();
      _scrolled = true;
    });
    if (widget.scrollController.hasClients) widget.scrollController.jumpTo(0);
  }

  /// Scrolls roughly to the highlighted verse (by its share of the text).
  void _scrollToHighlight(List<BibleVerse> verses) {
    if (_scrolled || widget.highlightVerse == null || _chapter != widget.chapter) return;
    _scrolled = true;
    var before = 0, total = 0;
    for (final v in verses) {
      if (v.number < widget.highlightVerse!) before += v.text.length;
      total += v.text.length;
    }
    if (total == 0 || before == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = widget.scrollController;
      if (!c.hasClients) return;
      final target = (c.position.maxScrollExtent + c.position.viewportDimension) * before / total - 120;
      c.animateTo(
        target.clamp(0, c.position.maxScrollExtent),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _toggle(BibleVerse v) async {
    final id = FavoriteVerse.id(widget.book, _chapter, v.number);
    final notifier = ref.read(collectionProvider.notifier);
    final saved = notifier.isInCollection(id, CollectionItemType.verse);
    HapticFeedback.selectionClick();
    await notifier.toggleCollection(FavoriteVerse.item(widget.book, _chapter, v.number, v.text));
    if (!mounted) return;
    SnackBarUtils.show(context, bpText(saved ? 'bp_verse_removed' : 'bp_verse_saved'));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final showFavorites = ref.watch(bibleShowFavoritesProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final saved = {
      for (final i in ref.watch(collectionProvider))
        if (i.type == CollectionItemType.verse) i.id,
    };
    final chapters = BiblePlanCatalog.chaptersOf(widget.book);
    final muted = isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary;

    return Container(
      decoration: _sheetDecoration(context),
      child: Column(
        children: [
          _grabber(context),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: Row(
              children: [
                IconButton(
                  onPressed: _chapter > 1 ? () => _go(_chapter - 1) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${BibleBooks.localize(widget.book)} $_chapter',
                        textAlign: TextAlign.center,
                        style: AppFonts.uiStyle(
                          textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (showFavorites)
                       Text(
                        bpText('bp_tap_verse'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _chapter < chapters ? () => _go(_chapter + 1) : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: muted.withValues(alpha: 0.15)),
          Expanded(
            child: FutureBuilder<List<BibleVerse>>(
              future: _verses,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError || snap.data == null) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(bpText('bp_load_error')),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => setState(() => _verses = _load()),
                          child: Text(bpText('bp_retry')),
                        ),
                      ],
                    ),
                  );
                }
                final verses = snap.data!;
                _scrollToHighlight(verses);
                return SingleChildScrollView(
                  controller: widget.scrollController,
                  padding: EdgeInsets.fromLTRB(
                    DesignTokens.paddingHorizontal + 4,
                    16,
                    DesignTokens.paddingHorizontal + 4,
                    MediaQuery.paddingOf(context).bottom + 32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TweenAnimationBuilder<double>(
                        key: ValueKey('${widget.book}-$_chapter-${BibleTextService.current.id}'),
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, child) => Opacity(
                          opacity: t,
                          child: Transform.translate(offset: Offset(0, 16 * (1 - t)), child: child),
                        ),
                        child: _FlowText(
                          verses: verses,
                          saved: {
                            for (final v in verses)
                              if (saved.contains(FavoriteVerse.id(widget.book, _chapter, v.number))) v.number,
                          },
                          highlight: _chapter == widget.chapter ? widget.highlightVerse : null,
                          onTap: showFavorites ? _toggle : null,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        bpText('bp_translation', {'name': BibleTextService.current.name}),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                      if (_bibleserverUrl(widget.book, _chapter) case final url?)
                        Center(
                          child: TextButton.icon(
                            onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
                            icon: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: Text(bpText('bp_bibleserver')),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The chapter as running text; verse numbers small and raised between the
/// sentences. Tapping a verse saves it (if favourites are on).
class _FlowText extends StatefulWidget {
  final List<BibleVerse> verses;
  final Set<int> saved;
  final int? highlight;
  final ValueChanged<BibleVerse>? onTap;

  const _FlowText({required this.verses, required this.saved, required this.highlight, required this.onTap});

  @override
  State<_FlowText> createState() => _FlowTextState();
}

class _FlowTextState extends State<_FlowText> {
  final List<TapGestureRecognizer> _recognizers = [];
  final _text = GlobalKey();

  /// The verse nearest to the finger. The recognizers in the text only react
  /// to the letters themselves, not to the number, the space between two lines
  /// or the end of a line, and get lost when the text is rebuilt while the
  /// finger is down.
  void _tapAt(TapUpDetails d) {
    final box = _text.currentContext?.findRenderObject();
    if (box is! RenderParagraph) return;
    final offset = box.getPositionForOffset(box.globalToLocal(d.globalPosition)).offset;
    var end = 0;
    for (final v in widget.verses) {
      end += 1 + v.text.length + 1; // number (one placeholder), text, space
      if (offset < end || v == widget.verses.last) return widget.onTap!(v);
    }
  }

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyLarge?.copyWith(height: 1.7, fontSize: 18);
    final numberStyle = TextStyle(
      fontSize: 11,
      height: 1,
      fontWeight: FontWeight.w700,
      color: DesignTokens.primaryRed.withValues(alpha: 0.85),
    );
    final text = Text.rich(
      key: _text,
      TextSpan(
        style: base,
        children: [
          for (final v in widget.verses) ...[
            WidgetSpan(
              alignment: PlaceholderAlignment.top,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 2, end: 3),
                child: Text('${v.number}', style: numberStyle),
              ),
            ),
            TextSpan(
              text: '${v.text} ',
              recognizer: widget.onTap == null
                  ? null
                  : (TapGestureRecognizer()..onTap = () => widget.onTap!(v))
                      .also(_recognizers.add),
              style: TextStyle(
                backgroundColor: widget.saved.contains(v.number)
                    ? DesignTokens.primaryRed.withValues(alpha: 0.16)
                    : v.number == widget.highlight
                        ? DesignTokens.primaryRed.withValues(alpha: 0.07)
                        : null,
              ),
            ),
          ],
        ],
      ),
    );
    if (widget.onTap == null) return text;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: _tapAt, child: text);
  }
}

extension<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}

/// Same chapter on bibleserver.com in a modern translation (linked, not
/// copied: the text stays with the licensed provider). Null where Bibleserver
/// has no fitting translation.
Uri? _bibleserverUrl(String book, int chapter) {
  const codes = {AppLanguage.de: 'SLT', AppLanguage.en: 'ESV', AppLanguage.ru: 'NRT'};
  final lang = AppTranslations.currentLanguage;
  final code = codes[lang];
  if (code == null) return null;
  final name = lang == AppLanguage.de ? book : BibleBooks.localize(book, AppLanguage.en);
  return Uri.parse('https://www.bibleserver.com/$code/${Uri.encodeComponent(name.replaceAll(' ', ''))}$chapter');
}

class _BookChapterPicker extends ConsumerStatefulWidget {
  const _BookChapterPicker();

  @override
  ConsumerState<_BookChapterPicker> createState() => _BookChapterPickerState();
}

class _BookChapterPickerState extends ConsumerState<_BookChapterPicker> {
  String? _book;

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final theme = Theme.of(context);
    final book = _book;
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.85,
      decoration: _sheetDecoration(context),
      child: Column(
        children: [
          _grabber(context),
          Row(
            children: [
              if (book != null)
                IconButton(
                  onPressed: () => setState(() => _book = null),
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              else
                const SizedBox(width: 48),
              Expanded(
                child: Text(
                  book == null ? bpText('bp_choose_book') : BibleBooks.localize(book),
                  textAlign: TextAlign.center,
                  style: AppFonts.uiStyle(
                    textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          if (book != null)
            Text(bpText('bp_choose_chapter'), style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Expanded(
            child: book == null
                ? ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                    itemCount: BiblePlanCatalog.books.length,
                    itemBuilder: (context, i) {
                      final b = BiblePlanCatalog.books[i];
                      return ListTile(
                        dense: true,
                        title: Text(BibleBooks.localize(b.name), style: theme.textTheme.bodyLarge),
                        trailing: Text('${b.chapters}', style: theme.textTheme.bodySmall),
                        onTap: () {
                          if (b.chapters == 1) {
                            Navigator.pop(context, (b.name, 1));
                          } else {
                            setState(() => _book = b.name);
                          }
                        },
                      );
                    },
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 64,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                    ),
                    itemCount: BiblePlanCatalog.chaptersOf(book),
                    itemBuilder: (context, i) => Material(
                      color: DesignTokens.primaryRed.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(context, (book, i + 1)),
                        child: Center(
                          child: Text(
                            '${i + 1}',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
