import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/bible_plan_translations.dart';
import 'package:jugendkompass_app/core/services/bible_plan_reminder_service.dart';
import 'package:jugendkompass_app/data/services/bible_plan_catalog.dart';
import 'package:jugendkompass_app/domain/providers/bible_reading_plan_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';

/// All 20 plans, grouped. Tapping one opens its details with "start".
class BiblePlanPicker extends ConsumerWidget {
  /// Called after a plan was started/continued (e.g. to close a pushed route).
  final VoidCallback? onPicked;

  const BiblePlanPicker({super.key, this.onPicked});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(languageProvider);
    final activeId = ref.watch(biblePlanProvider).plan?.id;
    final theme = Theme.of(context);
    final muted = theme.brightness == Brightness.dark
        ? DesignTokens.darkTextSecondary
        : DesignTokens.textSecondary;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        DesignTokens.paddingHorizontal,
        8,
        DesignTokens.paddingHorizontal,
        DesignTokens.overlayPaddingBase,
      ),
      children: [
        Text(
          bpText('bp_pick_title'),
          style: AppFonts.uiStyle(
            textStyle: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 4),
        Text(bpText('bp_pick_subtitle'), style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
        for (final group in BiblePlanGroup.values) ...[
          Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 10),
            child: Text(
              bpText('bp_group_${group.name}').toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: muted,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          for (final plan in BiblePlanCatalog.plans.where((p) => p.group == group))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PlanCard(
                plan: plan,
                active: plan.id == activeId,
                onTap: () => _openDetails(context, ref, plan),
              ),
            ),
        ],
      ],
    );
  }

  Future<void> _openDetails(BuildContext context, WidgetRef ref, BiblePlan plan) async {
    HapticFeedback.selectionClick();
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _PlanDetails(plan: plan),
    );
    if (action == null || !context.mounted) return;
    final controller = ref.read(biblePlanProvider.notifier);
    if (action == 'restart' && biblePlanEverStarted(plan)) {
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
      if (ok != true) return;
    }
    await controller.activate(plan.id, restart: action == 'restart');
    if (BiblePlanReminderService.instance.enabled) {
      await BiblePlanReminderService.instance.requestPermission();
      await BiblePlanReminderService.instance.reschedule();
    }
    onPicked?.call();
  }
}

class _PlanCard extends StatelessWidget {
  final BiblePlan plan;
  final bool active;
  final VoidCallback onTap;

  const _PlanCard({required this.plan, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? DesignTokens.darkTextSecondary : DesignTokens.textSecondary;
    final progress = biblePlanProgress(plan);
    final started = biblePlanEverStarted(plan);

    return Material(
      color: isDark ? DesignTokens.darkCardBackground : DesignTokens.cardBackground,
      borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
            border: active ? Border.all(color: plan.color, width: 2) : null,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: plan.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(plan.icon, color: plan.color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            bpText(plan.titleKey),
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (active) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: plan.color,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              bpText('bp_active'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bpText(plan.descriptionKey),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      started && !active
                          ? bpText('bp_started_percent', {'p': (progress * 100).round()})
                          : '${bpText('bp_days', {'n': plan.totalDays})} · '
                              '${bpText('bp_chapters', {'n': plan.totalChapters})}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: plan.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: muted),
            ],
          ),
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
    final started = biblePlanEverStarted(plan);
    final firstDay = plan.days.first.chapters.map((c) => c.label).join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: plan.color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(plan.icon, color: plan.color, size: 36),
          ),
          const SizedBox(height: 14),
          Text(
            bpText(plan.titleKey),
            textAlign: TextAlign.center,
            style: AppFonts.uiStyle(
              textStyle: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 8),
          Text(bpText(plan.descriptionKey), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Text(
            '${bpText('bp_days', {'n': plan.totalDays})} · '
            '${bpText('bp_chapters', {'n': plan.totalChapters})}\n'
            '${bpText('bp_day_of', {'day': 1, 'total': plan.totalDays})}: $firstDay',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: plan.color, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: plan.color,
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
            TextButton(
              onPressed: () => Navigator.pop(context, 'restart'),
              child: Text(bpText('bp_restart')),
            ),
        ],
      ),
    );
  }
}
