import 'package:flutter/material.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/presentation/widgets/common/offline_audios_button.dart';

/// Startseite ohne Internet: statt Fehlermeldungen eine ruhige Karte mit Vers,
/// „Erneut versuchen“ und – falls vorhanden – dem Weg zu den offline gespeicherten Audios.
class OfflineHomeCard extends StatelessWidget {
  final VoidCallback onRetry;
  const OfflineHomeCard({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accent = brightness == Brightness.dark ? DesignTokens.primaryRedOnDark : DesignTokens.primaryRed;
    final muted = DesignTokens.getTextSecondary(brightness);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
      decoration: BoxDecoration(
        color: DesignTokens.getCardBackground(brightness),
        borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
        border: DesignTokens.cardBorder(brightness),
        boxShadow: [DesignTokens.shadowLargeCard],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.wifi_off_rounded, size: 20, color: muted),
              const SizedBox(width: 8),
              Text(
                context.tr('no_connection'),
                style: theme.textTheme.labelLarge?.copyWith(color: muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            context.tr('offline_verse'),
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, height: 1.35),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('offline_verse_ref'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 22),
          const OfflineAudiosButton(),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(context.tr('try_again')),
            style: OutlinedButton.styleFrom(
              foregroundColor: accent,
              side: BorderSide(color: accent.withValues(alpha: 0.4)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
            ),
          ),
        ],
      ),
    );
  }
}
