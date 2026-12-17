import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/bible_books.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/collection_item_model.dart';
import 'package:jugendkompass_app/data/models/favorite_verse.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_text_service.dart';
import 'package:jugendkompass_app/domain/providers/collection_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';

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
  final Map<int, GlobalKey> _keys = {};
  bool _scrolled = false;

  Future<List<BibleVerse>> _load() {
    final svc = BibleTextService.instance;
    if (_chapter < BiblePlanCatalog.chaptersOf(widget.book)) {
      svc.prefetch([(widget.book, _chapter + 1)]);
    }
    final cached = svc.cached(widget.book, _chapter);
    return cached != null ? SynchronousFuture(cached) : svc.chapter(widget.book, _chapter);
  }

  void _go(int chapter) {
    setState(() {
      _chapter = chapter;
      _verses = _load();
      _keys.clear();
      _scrolled = true;
    });
    if (widget.scrollController.hasClients) widget.scrollController.jumpTo(0);
  }

  void _scrollToHighlight() {
    if (_scrolled || widget.highlightVerse == null || _chapter != widget.chapter) return;
    _scrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[widget.highlightVerse]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, alignment: 0.3, duration: const Duration(milliseconds: 350));
      }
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
          const Divider(height: 1),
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
                _scrollToHighlight();
                return ListView.builder(
                  controller: widget.scrollController,
                  padding: EdgeInsets.fromLTRB(
                    DesignTokens.paddingHorizontal,
                    12,
                    DesignTokens.paddingHorizontal,
                    MediaQuery.paddingOf(context).bottom + 32,
                  ),
                  itemCount: verses.length + 1,
                  itemBuilder: (context, i) {
                    if (i == verses.length) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          bpText('bp_translation', {'name': BibleTextService.current.name}),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: muted),
                        ),
                      );
                    }
                    final v = verses[i];
                    final isSaved = saved.contains(FavoriteVerse.id(widget.book, _chapter, v.number));
                    final highlight = _chapter == widget.chapter && v.number == widget.highlightVerse;
                    return _VerseRow(
                      key: _keys.putIfAbsent(v.number, GlobalKey.new),
                      verse: v,
                      saved: isSaved,
                      highlight: highlight,
                      onTap: () => _toggle(v),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _VerseRow extends StatelessWidget {
  final BibleVerse verse;
  final bool saved;
  final bool highlight;
  final VoidCallback onTap;

  const _VerseRow({
    super.key,
    required this.verse,
    required this.saved,
    required this.highlight,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyLarge?.copyWith(height: 1.55, fontSize: 17);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: saved
            ? DesignTokens.primaryRed.withValues(alpha: 0.12)
            : highlight
                ? DesignTokens.primaryRed.withValues(alpha: 0.06)
                : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${verse.number}  ',
                        style: base?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: DesignTokens.primaryRed,
                        ),
                      ),
                      TextSpan(text: verse.text),
                    ],
                  ),
                  style: base,
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
                child: saved
                    ? const Padding(
                        key: ValueKey('saved'),
                        padding: EdgeInsets.only(left: 8, top: 4),
                        child: Icon(Icons.favorite_rounded, size: 18, color: DesignTokens.primaryRed),
                      )
                    : const SizedBox(key: ValueKey('none'), width: 0),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
