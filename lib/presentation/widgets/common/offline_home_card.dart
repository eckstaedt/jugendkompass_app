import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';

/// Startseite ohne Internet: statt Fehlermeldungen eine ruhige Karte mit Vers,
/// „Erneut versuchen“ und – falls vorhanden – dem Weg zu den offline gespeicherten Audios.
class OfflineHomeCard extends ConsumerWidget {
  final VoidCallback onRetry;
  const OfflineHomeCard({super.key, required this.onRetry});

  /// Index des Podcast-Tabs in der Navigationsleiste (Home, Kiosk, Podcast, …).
  static const podcastTab = 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            style: theme.textTheme.labelMedium?.copyWith(color: accent, fontWeight: FontWeight.w700, letterSpacing: 0.8),
          ),
          const SizedBox(height: 22),
          ValueListenableBuilder<Map<String, String>>(
            valueListenable: OfflineAudioService.instance.saved,
            builder: (context, saved, _) => Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (saved.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () => ref.read(bottomNavIndexProvider.notifier).setIndex(podcastTab),
                    icon: const Icon(Icons.headphones_rounded, size: 18),
                    label: Text(context.tr('listen_offline_audios')),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
                    ),
                  ),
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
          ),
        ],
      ),
    );
  }
}
