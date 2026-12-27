import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/app_fonts.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/domain/providers/recap_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/fade_page_route.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show kRecapRouteName;
import 'package:jugendkompass_app/presentation/screens/recap/recap_screen.dart';

/// Quiet entry to the yearly recap above the verse of the day.
class RecapCard extends ConsumerWidget {
  const RecapCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(recapCardVisibleProvider)) return const SizedBox.shrink();
    final brightness = Theme.of(context).brightness;
    final shape = BorderRadius.circular(DesignTokens.radiusMiddleContainers);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: DesignTokens.getCardBackground(brightness),
        shape: RoundedRectangleBorder(
          borderRadius: shape,
          side: BorderSide(color: DesignTokens.getTextPrimary(brightness).withValues(alpha: 0.06)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(FadePageRoute<void>(
            settings: const RouteSettings(name: kRecapRouteName),
            builder: (_) => const RecapScreen(),
          )),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(children: [
              Icon(Icons.explore_outlined, size: 26, color: DesignTokens.getReadingTagText(brightness)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    context.tr('recap_title'),
                    style: AppFonts.uiStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: DesignTokens.getTextPrimary(brightness),
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    context.tr('recap_card_text'),
                    style: AppFonts.uiStyle(fontSize: 13, color: DesignTokens.getTextSecondary(brightness)),
                  ),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: DesignTokens.getTextSecondary(brightness)),
            ]),
          ),
        ),
      ),
    );
  }
}
