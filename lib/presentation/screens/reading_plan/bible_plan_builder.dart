import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/localization/bible_books.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/bible_reading_plan_service.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_plan_picker.dart' show bpDays, bpPerDay;

/// Opens the plan builder; returns the finished plan (not yet saved) or null.
Future<CustomBiblePlan?> openBiblePlanBuilder(BuildContext context, {CustomBiblePlan? edit}) =>
    Navigator.of(context).push<CustomBiblePlan>(
      MaterialPageRoute(
        settings: const RouteSettings(name: kBiblePlanRouteName),
        builder: (_) => BiblePlanBuilder(edit: edit),
      ),
    );

/// Sections of the book list: text key, first and last+1 book index.
const _sections = [
  ('bp_sec_law', 0, 5),
  ('bp_sec_history', 5, 17),
  ('bp_sec_wisdom', 17, 22),
  ('bp_sec_prophets', 22, 39),
  ('bp_sec_gospels', 39, 44),
  ('bp_sec_paul', 44, 57),
  ('bp_sec_letters', 57, 66),
];

const _durations = [7, 14, 30, 90, 180, 365, 730];

Color _muted(BuildContext context) => DesignTokens.getTextSecondary(Theme.of(context).brightness);
Color _card(BuildContext context) => DesignTokens.getCardBackground(Theme.of(context).brightness);
Color _accentOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? DesignTokens.primaryRedOnDark : DesignTokens.primaryRed;

/// Put together an own reading plan: 1. books, 2. chapters, order, length, name.
class BiblePlanBuilder extends StatefulWidget {
  final CustomBiblePlan? edit;
  const BiblePlanBuilder({super.key, this.edit});

  @override
  State<BiblePlanBuilder> createState() => _BiblePlanBuilderState();
}

class _BiblePlanBuilderState extends State<BiblePlanBuilder> {
  late final List<CustomPlanPart> _parts = [...?widget.edit?.parts];
  late bool _mixed = widget.edit?.mixed ?? false;
  late int? _days = widget.edit?.days;
  late final _name = TextEditingController(text: widget.edit?.name);
  late final String _id = widget.edit?.id ?? CustomBiblePlan.newId();
  bool _secondStep = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  CustomBiblePlan get _spec => CustomBiblePlan(
        id: _id,
        name: _name.text.trim(),
        parts: [..._parts],
        days: _days,
        mixed: _mixed && _parts.length > 1,
      );

  int get _chapters => _parts.fold(0, (sum, p) => sum + p.count);

  bool _has(String book) => _parts.any((p) => p.book == book);

  static int _nr(CustomPlanPart p) => BiblePlanCatalog.bookNumber(p.book);

  /// Adds a book in Bible order, or at the end once the user sorted the books.
  void _add(String book) {
    if (_has(book)) return;
    final part = CustomPlanPart.whole(book);
    var sorted = true;
    for (var i = 1; i < _parts.length; i++) {
      if (_nr(_parts[i]) < _nr(_parts[i - 1])) sorted = false;
    }
    final at = sorted ? _parts.indexWhere((p) => _nr(p) > _nr(part)) : -1;
    at < 0 ? _parts.add(part) : _parts.insert(at, part);
  }

  void _changed(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(() {
      change();
      final n = _chapters;
      if (_days != null && n > 0) {
        _days = _days!.clamp(CustomBiblePlan.minDays(n), CustomBiblePlan.maxDays(n));
      }
    });
  }

  void _toggle(String book) =>
      _changed(() => _has(book) ? _parts.removeWhere((p) => p.book == book) : _add(book));

  void _toggleRange(int from, int to) {
    final books = [for (final b in BiblePlanCatalog.books.sublist(from, to)) b.name];
    _changed(() {
      if (books.every(_has)) {
        _parts.removeWhere((p) => books.contains(p.book));
      } else {
        books.forEach(_add);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_secondStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _secondStep = false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(bpText(widget.edit == null ? 'bp_custom_create' : 'bp_custom_edit')),
          centerTitle: true,
        ),
        body: Column(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: _secondStep
                    ? KeyedSubtree(key: const ValueKey(2), child: _settingsStep(context))
                    : KeyedSubtree(key: const ValueKey(1), child: _booksStep(context)),
              ),
            ),
            _bottomBar(context),
          ],
        ),
      ),
    );
  }

  // ── Step 1: books ─────────────────────────────────────────────────────────

  Widget _booksStep(BuildContext context) {
    final theme = Theme.of(context);
    bool all(int from, int to) => BiblePlanCatalog.books.sublist(from, to).every((b) => _has(b.name));

    return ListView(
      key: const PageStorageKey('bp_builder_books'),
      padding: const EdgeInsets.fromLTRB(DesignTokens.paddingHorizontal, 4, DesignTokens.paddingHorizontal, 24),
      children: [
        _title(context, 'bp_custom_books_title'),
        _hint(context, 'bp_custom_books_sub'),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Chip(label: bpText('bp_ot'), selected: all(0, 39), onTap: () => _toggleRange(0, 39)),
            _Chip(label: bpText('bp_nt'), selected: all(39, 66), onTap: () => _toggleRange(39, 66)),
          ],
        ),
        for (final (key, from, to) in _sections) ...[
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    bpText(key),
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => _toggleRange(from, to),
                  style: TextButton.styleFrom(foregroundColor: _accentOf(context)),
                  child: Text(
                    bpText(all(from, to) ? 'bp_custom_clear' : 'bp_filter_all'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final b in BiblePlanCatalog.books.sublist(from, to))
                _Chip(
                  label: BibleBooks.localize(b.name),
                  trailing: '${b.chapters}',
                  selected: _has(b.name),
                  onTap: () => _toggle(b.name),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ── Step 2: chapters, order, length, name ─────────────────────────────────

  Widget _settingsStep(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _muted(context);
    final accent = _accentOf(context);
    final spec = _spec;
    final plan = spec.toPlan();
    final n = spec.totalChapters;
    final min = CustomBiblePlan.minDays(n), max = CustomBiblePlan.maxDays(n);
    final days = spec.effectiveDays;
    final service = BibleReadingPlanService.instance;
    // When editing a running plan, the end counts from its start.
    final start = widget.edit == null ? null : service.startDate(_id);
    final first = start ?? DateTime.now();
    final end = DateTime(first.year, first.month, first.day + days - 1);
    final several = _parts.length > 1;

    void setDays(int? d) => _changed(() => _days = d);

    return ListView(
      key: const PageStorageKey('bp_builder_settings'),
      padding: const EdgeInsets.fromLTRB(DesignTokens.paddingHorizontal, 4, DesignTokens.paddingHorizontal, 24),
      children: [
        // Books and chapters
        _title(context, 'bp_custom_selection'),
        _hint(context, 'bp_custom_selection_hint'),
        const SizedBox(height: 10),
        Material(
          color: _card(context),
          borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          clipBehavior: Clip.antiAlias,
          child: ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _parts.length,
            onReorder: (from, to) => _changed(() {
              final p = _parts.removeAt(from);
              _parts.insert(to > from ? to - 1 : to, p);
            }),
            itemBuilder: (context, i) {
              final p = _parts[i];
              return Material(
                key: ValueKey(p.book),
                color: _card(context),
                child: ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                  title: Text(BibleBooks.localize(p.book), style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(_rangeLabel(p), style: TextStyle(color: p.isWhole ? muted : accent)),
                  onTap: BiblePlanCatalog.chaptersOf(p.book) > 1 ? () => _pickChapters(i) : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (several)
                        IconButton(
                          tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                          icon: Icon(Icons.close_rounded, size: 20, color: muted),
                          onPressed: () => _toggle(p.book),
                        ),
                      if (several && !_mixed)
                        ReorderableDragStartListener(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Icon(Icons.drag_handle_rounded, color: muted),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Order
        if (several) ...[
          const SizedBox(height: 24),
          _title(context, 'bp_custom_order'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(
                label: bpText('bp_order_seq'),
                selected: !_mixed,
                onTap: () => _changed(() => _mixed = false),
              ),
              _Chip(
                label: bpText('bp_order_mixed'),
                selected: _mixed,
                onTap: () => _changed(() => _mixed = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _hint(context, _mixed ? 'bp_order_mixed_sub' : 'bp_order_seq_sub'),
        ],

        // Length
        const SizedBox(height: 24),
        _title(context, 'bp_custom_duration'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Chip(
              label: bpText('bp_duration_default'),
              selected: _days == null,
              onTap: () => setDays(null),
            ),
            for (final d in _durations)
              if (d >= min && d <= max)
                _Chip(label: bpText('bp_duration_$d'), selected: _days == d, onTap: () => setDays(d)),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 14),
          decoration: BoxDecoration(
            color: _card(context),
            borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: bpText('bp_custom_less'),
                    onPressed: days > min ? () => setDays(days - 1) : null,
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                  ),
                  Expanded(
                    child: Text(
                      bpDays(days),
                      textAlign: TextAlign.center,
                      style: AppFonts.uiStyle(
                        textStyle: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: bpText('bp_custom_more'),
                    onPressed: days < max ? () => setDays(days + 1) : null,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                  ),
                ],
              ),
              if (max > min)
                Slider(
                  value: days.toDouble(),
                  min: min.toDouble(),
                  max: max.toDouble(),
                  activeColor: accent,
                  semanticFormatterCallback: (v) => bpDays(v.round()),
                  onChanged: (v) => setState(() => _days = v.round()),
                ),
              Text(
                '${bpPerDay(plan)} · ${bpText('bp_custom_until', {'date': _date(end)})}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),

        // Name
        const SizedBox(height: 24),
        _title(context, 'bp_custom_name'),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          maxLength: CustomBiblePlan.maxNameLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: CustomBiblePlan(id: _id, name: '', parts: _parts).title,
            filled: true,
            fillColor: _card(context),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DesignTokens.radiusInputFields),
              borderSide: BorderSide.none,
            ),
          ),
        ),

        // Preview
        const SizedBox(height: 8),
        _title(context, 'bp_first_days'),
        const SizedBox(height: 6),
        for (final d in plan.days.take(3))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 32,
                  child: Text('${d.dayNumber}.', style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                ),
                Expanded(
                  child: Text(d.chapters.map((c) => c.label).join(', '), style: theme.textTheme.bodyMedium),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _rangeLabel(CustomPlanPart p) {
    if (p.isWhole) return bpText('bp_custom_all_chapters', {'n': p.count});
    if (p.from == p.to) return bpText('bp_custom_range_one', {'a': p.from});
    return bpText('bp_custom_range', {'a': p.from, 'b': p.to});
  }

  Future<void> _pickChapters(int index) async {
    FocusScope.of(context).unfocus();
    final part = await showModalBottomSheet<CustomPlanPart>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ChapterRangeSheet(part: _parts[index], label: _rangeLabel),
    );
    if (part != null && mounted) _changed(() => _parts[index] = part);
  }

  // ── Bottom bar ────────────────────────────────────────────────────────────

  Widget _bottomBar(BuildContext context) {
    final theme = Theme.of(context);
    final empty = _parts.isEmpty;
    final counts = empty
        ? bpText('bp_custom_none')
        : bpText('bp_custom_counts', {'b': _parts.length, 'c': _chapters});
    return Material(
      color: _card(context),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(DesignTokens.paddingHorizontal, 10, DesignTokens.paddingHorizontal, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(counts, style: theme.textTheme.bodySmall?.copyWith(color: _muted(context))),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: _buttonStyle(),
                  onPressed: empty
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          if (_secondStep) {
                            Navigator.pop(context, _spec);
                          } else {
                            setState(() => _secondStep = true);
                          }
                        },
                  child: Text(
                    bpText(!_secondStep
                        ? 'bp_custom_next'
                        : widget.edit == null
                            ? 'bp_start'
                            : 'bp_custom_save'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

ButtonStyle _buttonStyle() => FilledButton.styleFrom(
      backgroundColor: DesignTokens.primaryRed,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
    );

String _date(DateTime d) {
  final code = AppTranslations.currentLanguage.locale.languageCode;
  for (final locale in [code, 'de_DE']) {
    try {
      return DateFormat.yMMMMd(locale).format(d);
    } catch (_) {}
  }
  return '${d.day}.${d.month}.${d.year}';
}

Widget _title(BuildContext context, String key) => Semantics(
      header: true,
      child: Text(
        bpText(key),
        style: AppFonts.uiStyle(
          textStyle: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );

Widget _hint(BuildContext context, String key) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(bpText(key), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: _muted(context))),
    );

class _Chip extends StatelessWidget {
  final String label;
  final String? trailing;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.label, this.trailing, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? DesignTokens.primaryRed : _card(context),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text.rich(
              TextSpan(
                text: label,
                style: style?.copyWith(color: selected ? Colors.white : null, fontWeight: FontWeight.w600),
                children: [
                  if (trailing != null)
                    TextSpan(
                      text: '  $trailing',
                      style: TextStyle(
                        color: selected ? Colors.white70 : _muted(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// First and last chapter of a book.
class _ChapterRangeSheet extends StatefulWidget {
  final CustomPlanPart part;
  final String Function(CustomPlanPart) label;
  const _ChapterRangeSheet({required this.part, required this.label});

  @override
  State<_ChapterRangeSheet> createState() => _ChapterRangeSheetState();
}

class _ChapterRangeSheetState extends State<_ChapterRangeSheet> {
  late CustomPlanPart _part = widget.part;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final book = _part.book;
    final last = BiblePlanCatalog.chaptersOf(book);

    void set(int from, int to) => setState(() => _part = CustomPlanPart(book, from, to));

    Widget stepper(int value, int min, int max, ValueChanged<int> onChanged) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: value > min ? () => onChanged(value - 1) : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            SizedBox(
              width: 40,
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              onPressed: value < max ? () => onChanged(value + 1) : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
          ],
        );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              BibleBooks.localize(book),
              style: AppFonts.uiStyle(
                textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 4),
            Text(widget.label(_part), style: theme.textTheme.bodyMedium?.copyWith(color: _muted(context))),
            const SizedBox(height: 12),
            FittedBox(
              child: Row(
                children: [
                  stepper(_part.from, 1, _part.to, (v) => set(v, _part.to)),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('–')),
                  stepper(_part.to, _part.from, last, (v) => set(_part.from, v)),
                ],
              ),
            ),
            RangeSlider(
              values: RangeValues(_part.from.toDouble(), _part.to.toDouble()),
              min: 1,
              max: last.toDouble(),
              divisions: last - 1,
              activeColor: _accentOf(context),
              onChanged: (v) => set(v.start.round(), v.end.round()),
            ),
            TextButton(
              onPressed: _part.isWhole ? null : () => set(1, last),
              style: TextButton.styleFrom(foregroundColor: _accentOf(context)),
              child: Text(bpText('bp_custom_whole')),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: _buttonStyle(),
                onPressed: () => Navigator.pop(context, _part),
                child: Text(
                  bpText('bp_custom_apply'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
