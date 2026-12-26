import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/data/services/custom_bible_plan_service.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/presentation/screens/reading_plan/bible_plan_builder.dart';

/// "4 Kapitel pro Tag" / "1 Kapitel pro Tag".
String bpPerDay(BiblePlan p) =>
    p.chaptersPerDay == 1 ? bpText('bp_per_day_one') : bpText('bp_per_day', {'n': p.chaptersPerDay});

/// "14 Tage" / "1 Tag".
String bpDays(int n) => n == 1 ? bpText('bp_day_one') : bpText('bp_days', {'n': n});

/// Starts or continues a plan and sets up its reminders.
Future<void> startBiblePlan(WidgetRef ref, String planId, {bool restart = false}) async {
  await ref.read(biblePlanProvider.notifier).activate(planId, restart: restart);
  if (BiblePlanReminderService.instance.enabled) {
    await BiblePlanReminderService.instance.requestPermission();
    await BiblePlanReminderService.instance.reschedule();
  }
}

/// Lets the user put together an own plan and starts it. true = started.
Future<bool> createBiblePlan(BuildContext context, WidgetRef ref) async {
  final spec = await openBiblePlanBuilder(context);
  if (spec == null || !context.mounted) return false;
  await ref.read(biblePlanProvider.notifier).saveCustom(spec);
  if (!context.mounted) return false;
  await startBiblePlan(ref, spec.id);
  return true;
}

/// Changes an own plan; what was read stays ticked. true = saved.
Future<bool> editBiblePlan(BuildContext context, WidgetRef ref, String planId) async {
  final old = CustomBiblePlanService.instance.specOf(planId);
  if (old == null) return false;
  final spec = await openBiblePlanBuilder(context, edit: old);
  if (spec == null || !context.mounted) return false;
  await ref.read(biblePlanProvider.notifier).saveCustom(spec);
  return true;
}

/// All plans: filter chips, a featured plan and grouped lists.
class BiblePlanPicker extends ConsumerStatefulWidget {
  /// Called after a plan was started/continued (e.g. to close a pushed route).
  final VoidCallback? onPicked;

  const BiblePlanPicker({super.key, this.onPicked});

  @override
  ConsumerState<BiblePlanPicker> createState() => _BiblePlanPickerState();
}

class _BiblePlanPickerState extends ConsumerState<BiblePlanPicker> {
  BiblePlanGroup? _filter;

  /// Advent calendar in December (until the 24th), else the classic year plan.
  static BiblePlan get _featured {
    final now = DateTime.now();
    final advent = now.month == 12 && now.day <= 24;
    return BiblePlanCatalog.byId(advent ? 'advent' : 'bible_year')!;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider);
    final activeId = ref.watch(biblePlanProvider).plan?.id;
    final theme = Theme.of(context);
    final muted = _muted(context);
    final featured = _featured;
    final own = CustomBiblePlanService.instance.plans;
    final available = [
      for (final g in BiblePlanGroup.values)
        if (g != BiblePlanGroup.custom || own.isNotEmpty) g,
    ];
    if (!available.contains(_filter)) _filter = null;
    final groups = _filter == null ? available : [_filter!];

    return ListView(
      padding: EdgeInsets.fromLTRB(0, 4, 0, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
          child: Text(bpText('bp_pick_subtitle'), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
        ),
        const SizedBox(height: 14),
        // Filter
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
            children: [
              _FilterChip(
                label: bpText('bp_filter_all'),
                selected: _filter == null,
                onTap: () => setState(() => _filter = null),
              ),
              for (final g in available)
                _FilterChip(
                  label: bpText('bp_group_${g.name}'),
                  selected: _filter == g,
                  onTap: () => setState(() => _filter = g),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
          child: _CreateCard(onTap: _create),
        ),
        if (_filter == null) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
            child: _FeaturedCard(
              plan: featured,
              label: bpText(featured.id == 'advent' ? 'bp_featured_advent' : 'bp_featured'),
              onTap: () => _openDetails(featured),
            ),
          ),
        ],
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(DesignTokens.paddingHorizontal + 4, 24, DesignTokens.paddingHorizontal, 8),
            child: Text(
              bpText('bp_group_${group.name}'),
              style: AppFonts.uiStyle(
                textStyle: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DesignTokens.paddingHorizontal),
            child: _GroupCard(
              children: [
                for (final plan in group == BiblePlanGroup.custom
                    ? own
                    : BiblePlanCatalog.plans.where((p) => p.group == group))
                  _PlanRow(plan: plan, active: plan.id == activeId, onTap: () => _openDetails(plan)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _create() async {
    HapticFeedback.selectionClick();
    if (await createBiblePlan(context, ref) && mounted) widget.onPicked?.call();
  }

  Future<void> _openDetails(BiblePlan plan) async {
    HapticFeedback.selectionClick();
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PlanDetails(plan: plan),
    );
    if (action == null || !mounted) return;
    if (action == 'edit') {
      if (await editBiblePlan(context, ref, plan.id) && mounted) setState(() {});
      return;
    }
    if (action == 'delete') {
      final ok = await _confirm(context, title: bpText('bp_custom_delete'), text: bpText('bp_custom_delete_confirm'), yes: bpText('bp_custom_delete_yes'));
      if (!ok || !mounted) return;
      await ref.read(biblePlanProvider.notifier).deleteCustom(plan.id);
      if (mounted) setState(() {});
      return;
    }
    if (action == 'restart' && biblePlanEverStarted(plan)) {
      final ok = await confirmBiblePlanRestart(context);
      if (!ok) return;
    }
    if (!mounted) return;
    await startBiblePlan(ref, plan.id, restart: action == 'restart');
    widget.onPicked?.call();
  }
}

/// "Neu beginnen?" dialog. true = confirmed.
Future<bool> confirmBiblePlanRestart(BuildContext context) =>
    _confirm(context, title: bpText('bp_restart'), text: bpText('bp_restart_confirm'), yes: bpText('bp_restart'));

Future<bool> _confirm(BuildContext context, {required String title, required String text, required String yes}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(bpText('bp_cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: DesignTokens.primaryRed),
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok == true;
}

Color _muted(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? DesignTokens.darkTextSecondary
    : DesignTokens.textSecondary;

Color _card(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? DesignTokens.darkCardBackground
    : DesignTokens.cardBackground;

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? DesignTokens.primaryRed : _card(context),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: selected ? Colors.white : null,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pencil card: put together an own plan.
class _CreateCard extends StatelessWidget {
  final VoidCallback onTap;
  const _CreateCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.brightness == Brightness.dark ? DesignTokens.primaryRedOnDark : DesignTokens.primaryRed;
    return Material(
      color: _card(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        side: BorderSide(color: accent.withValues(alpha: 0.45), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: DesignTokens.primaryRed, shape: BoxShape.circle),
                child: const Icon(Icons.edit_rounded, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bpText('bp_custom_create'),
                      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bpText('bp_custom_create_sub'),
                      style: theme.textTheme.bodySmall?.copyWith(color: _muted(context)),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: _muted(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturedCard extends StatelessWidget {
  final BiblePlan plan;
  final String label;
  final VoidCallback onTap;
  const _FeaturedCard({required this.plan, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: DesignTokens.primaryRed,
      borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: -18,
              bottom: -22,
              child: Icon(plan.icon, size: 130, color: Colors.white.withValues(alpha: 0.12)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    plan.title,
                    style: AppFonts.uiStyle(
                      textStyle: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 60),
                    child: Text(
                      plan.description,
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${bpDays(plan.totalDays)} · ${bpPerDay(plan)}',
                    style: theme.textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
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

class _GroupCard extends StatelessWidget {
  final List<Widget> children;
  const _GroupCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _card(context),
      borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 72, color: _muted(context).withValues(alpha: 0.15)),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  final BiblePlan plan;
  final bool active;
  final VoidCallback onTap;
  const _PlanRow({required this.plan, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _muted(context);
    final started = biblePlanEverStarted(plan);
    final progress = biblePlanProgress(plan);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: DesignTokens.primaryRed.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(plan.icon, size: 21, color: DesignTokens.primaryRed),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    plan.title,
                    style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    active
                        ? '${bpText('bp_active')} · ${bpText('bp_percent_read', {'p': (progress * 100).round()})}'
                        : started
                            ? bpText('bp_started_percent', {'p': (progress * 100).round()})
                            : '${bpDays(plan.totalDays)} · ${bpPerDay(plan)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: active ? DesignTokens.primaryRed : muted,
                      fontWeight: active ? FontWeight.w600 : null,
                    ),
                  ),
                ],
              ),
            ),
            if (started)
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  value: progress == 0 ? 0.02 : progress,
                  strokeWidth: 3,
                  backgroundColor: DesignTokens.primaryRed.withValues(alpha: 0.12),
                  valueColor: const AlwaysStoppedAnimation(DesignTokens.primaryRed),
                ),
              )
            else
              Icon(Icons.chevron_right_rounded, color: muted),
          ],
        ),
      ),
    );
  }
}

class _PlanDetails extends StatelessWidget {
  final BiblePlan plan;
  const _PlanDetails({required this.plan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = _muted(context);
    final started = biblePlanEverStarted(plan);

    Widget stat(String value, String label) => Expanded(
          child: Column(
            children: [
              Text(
                value,
                style: AppFonts.uiStyle(
                  textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(label, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
            ],
          ),
        );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: DesignTokens.primaryRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(plan.icon, color: DesignTokens.primaryRed, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    plan.title,
                    style: AppFonts.uiStyle(
                      textStyle: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(plan.description, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: _card(context),
                borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
              ),
              child: Row(
                children: [
                  stat('${plan.totalDays}', bpText('bp_stat_days')),
                  stat('${plan.totalChapters}', bpText('bp_stat_chapters')),
                  stat('≈ ${plan.chaptersPerDay}', bpText('bp_stat_per_day')),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              bpText('bp_first_days'),
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            for (final d in plan.days.take(3))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(
                        bpText('bp_day_of', {'day': d.dayNumber, 'total': plan.totalDays}).split(' ').take(2).join(' '),
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        d.chapters.map((c) => c.label).join(', '),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: DesignTokens.primaryRed,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
                  ),
                ),
                onPressed: () => Navigator.pop(context, started ? 'continue' : 'restart'),
                child: Text(
                  bpText(started ? 'bp_continue' : 'bp_start'),
                  style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (started)
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, 'restart'),
                  child: Text(bpText('bp_restart'), style: TextStyle(color: muted)),
                ),
              ),
            if (plan.group == BiblePlanGroup.custom)
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'edit'),
                    icon: Icon(Icons.edit_outlined, size: 18, color: muted),
                    label: Text(bpText('bp_custom_edit'), style: TextStyle(color: muted)),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.pop(context, 'delete'),
                    icon: Icon(Icons.delete_outline_rounded, size: 18, color: muted),
                    label: Text(bpText('bp_custom_delete'), style: TextStyle(color: muted)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
