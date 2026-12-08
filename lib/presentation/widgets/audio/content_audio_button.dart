import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show currentAudioNotifier;

/// Play/Pause-Knopf für ein Audio, das direkt an einem Inhalt hängt (Impuls, Kurznachricht).
/// Nutzt denselben Player wie Artikel: Mini-Player, Sperrbildschirm.
class ContentAudioButton extends ConsumerWidget {
  const ContentAudioButton({
    super.key,
    required this.audioId,
    required this.url,
    required this.title,
    required this.label,
    this.imageUrl,
  });

  /// Eindeutige ID, z. B. `impulse-<id>` – daran erkennt der Knopf „läuft gerade“.
  final String audioId;
  final String url;
  final String title;
  final String label;
  final String? imageUrl;

  Future<void> _play(BuildContext context, WidgetRef ref) async {
    final audio = AudioModel(
      id: audioId,
      url: url,
      title: title,
      thumbnailUrl: imageUrl,
      artist: 'Jugendkompass',
    );
    try {
      ref.read(audioQueueProvider.notifier).state = [audio];
      ref.read(currentQueueIndexProvider.notifier).state = 0;
      ref.read(currentAudioProvider.notifier).state = audio;
      currentAudioNotifier.value = audio;
      await ref.read(audioServiceProvider).setQueue([audio], startIndex: 0);
    } catch (_) {
      if (context.mounted) {
        SnackBarUtils.showError(context, AppTranslations.t('error_playing'));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentAudioProvider);
    final isPlaying = ref.watch(isPlayingProvider);
    final isThis = current?.id == audioId;
    final isThisPlaying = isThis && isPlaying;

    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () async {
          final service = ref.read(audioServiceProvider);
          if (isThisPlaying) {
            await service.pause();
          } else if (isThis) {
            await service.resume();
          } else {
            await _play(context, ref);
          }
        },
        icon: Icon(isThisPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded),
        label: Text(
          isThisPlaying
              ? context.tr('pause')
              : isThis
                  ? context.tr('continue_listening')
                  : label,
        ),
        style: FilledButton.styleFrom(
          backgroundColor: DesignTokens.primaryRed,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusButtons),
          ),
        ),
      ),
    );
  }
}
