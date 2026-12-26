import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/domain/providers/bottom_nav_provider.dart';

/// Without internet: leads to the audios saved on this device (podcast tab).
/// Takes no space when nothing is saved, otherwise it keeps a gap below.
class OfflineAudiosButton extends StatelessWidget {
  const OfflineAudiosButton({super.key});

  /// Index of the podcast tab in the navbar (Home, Kiosk, Podcast, …).
  static const podcastTab = 2;

  void _open(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    // Pages on top of the tabs would hide the list.
    Navigator.of(context).popUntil((route) => route.isFirst);
    container.read(bottomNavIndexProvider.notifier).setIndex(podcastTab);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<String, String>>(
    valueListenable: OfflineAudioService.instance.saved,
    builder: (context, saved, _) => saved.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: FilledButton.icon(
              onPressed: () => _open(context),
              icon: const Icon(Icons.headphones_rounded, size: 18),
              label: Text(context.tr('listen_offline_audios')),
              style: FilledButton.styleFrom(
                backgroundColor: DesignTokens.primaryRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(DesignTokens.radiusButtons)),
              ),
            ),
          ),
  );
}
