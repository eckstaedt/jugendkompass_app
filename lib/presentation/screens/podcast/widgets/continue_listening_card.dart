import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart';
import 'package:jugendkompass_app/data/models/edition_model.dart';
import 'package:jugendkompass_app/presentation/widgets/toast/app_toast.dart';
import 'package:jugendkompass_app/presentation/widgets/common/error_view.dart';
import 'package:jugendkompass_app/domain/providers/read_fresh.dart';
import 'package:jugendkompass_app/core/services/app_image_cache.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/config/design_tokens.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/utils/snackbar_utils.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/services/audio_service.dart';
import 'package:jugendkompass_app/data/services/image_localizer.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/edition_provider.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart' show currentAudioNotifier;
import 'package:jugendkompass_app/presentation/screens/kiosk/edition_detail_screen.dart';

/// „Weiterhören“: the audio heard last, at the top of the podcast tab.
/// Hidden as long as nothing has been listened to.
class ContinueListeningCard extends ConsumerWidget {
  final List<AudioModel> audios;
  const ContinueListeningCard({super.key, required this.audios});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<String?>(
      valueListenable: AudioService.instance.lastAudioId,
      builder: (context, id, _) {
        if (id == null) return const SizedBox.shrink();
        AudioModel? audio;
        for (final a in audios) {
          if (a.id == id) {
            audio = a;
            break;
          }
        }
        if (audio == null) return const SizedBox.shrink();
        return _Card(audio: audio);
      },
    );
  }
}

class _Card extends ConsumerWidget {
  final AudioModel audio;
  const _Card({required this.audio});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isCurrent = ref.watch(currentAudioProvider)?.id == audio.id;
    final playing = isCurrent && ref.watch(isPlayingProvider);
    final title = audio.title ?? audio.post?.title ?? context.tr('unknown_title');
    final editionId = audio.post?.editionId;
    final accent = brightness == Brightness.dark ? DesignTokens.primaryRedOnDark : DesignTokens.primaryRed;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: DesignTokens.getCardBackground(brightness),
        borderRadius: BorderRadius.circular(DesignTokens.radiusLargeCards),
        border: DesignTokens.cardBorder(brightness),
        boxShadow: [DesignTokens.shadowLargeCard],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Großes, quadratisches Cover links; rechts genau so hoch: Titel oben, „Zur Ausgabe“ unten.
          final side = (box.maxWidth * 0.47).clamp(132.0, 220.0);
          // Mindestens so hoch wie das quadratische Cover; brauchen Titel/Felder mehr Platz, wächst die Karte mit.
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: side),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(DesignTokens.radiusMiddleContainers),
                    child: SizedBox(
                      width: side,
                      child: audio.imageUrl != null
                          ? CachedNetworkImage(
                              imageUrl: AppImageCache.sized(ImageLocalizer.url(audio.imageUrl!), side),
                              cacheManager: AppImageCache.manager,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => _placeholder(theme),
                              placeholder: (_, _) => _placeholder(theme),
                            )
                          : _placeholder(theme),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
                        ),
                        const Spacer(),
                        Row(
                          children: [
                            _RoundButton(
                              color: accent,
                              filled: true,
                              tooltip: playing ? context.tr('pause') : context.tr('play'),
                              onTap: () => _toggle(ref, isCurrent, playing),
                              child: Icon(
                                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            if (OfflineAudioService.supported) ...[
                              const SizedBox(width: 10),
                              _OfflineButton(audio: audio, accent: accent),
                            ],
                          ],
                        ),
                        if (editionId != null) ...[
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 36,
                            child: FilledButton(
                              onPressed: () => _openEdition(context, ref, editionId),
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(DesignTokens.radiusSmall),
                                ),
                              ),
                              child: Text(
                                context.tr('to_edition'),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _placeholder(ThemeData theme) =>
      Container(color: theme.colorScheme.surfaceContainerHighest, child: const Icon(Icons.podcasts, size: 40));

  Future<void> _toggle(WidgetRef ref, bool isCurrent, bool playing) async {
    final service = ref.read(audioServiceProvider);
    if (isCurrent) {
      playing ? await service.pause() : await service.resume();
      return;
    }
    ref.read(audioQueueProvider.notifier).state = [audio];
    ref.read(currentQueueIndexProvider.notifier).state = 0;
    ref.read(currentAudioProvider.notifier).state = audio;
    currentAudioNotifier.value = audio;
    ref
        .read(readHistoryProvider.notifier)
        .markAsRead(audio.id, ReadContentType.audio, title: audio.title ?? audio.post?.title, imageUrl: audio.imageUrl);
    try {
      await service.setQueue([audio], startIndex: 0);
    } catch (_) {
      AppToast.show(AppTranslations.t('error_playing'), kind: AppToastKind.error);
    }
  }

  Future<void> _openEdition(BuildContext context, WidgetRef ref, String editionId) async {
    EditionModel? edition;
    try {
      edition = await readFresh(ref, editionDetailProvider(editionId));
    } catch (e) {
      if (context.mounted) SnackBarUtils.showError(context, ErrorView.friendly(e));
      return;
    }
    final found = edition;
    if (found == null || !context.mounted) return;
    Navigator.push(
        context,
        MaterialPageRoute(
            settings: const RouteSettings(name: kEditionDetailRouteName),
            builder: (_) => EditionDetailScreen(edition: found)));
  }
}

class _RoundButton extends StatelessWidget {
  final Widget child;
  final Color color;
  final bool filled;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundButton({
    required this.child,
    required this.color,
    required this.filled,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? color : color.withValues(alpha: 0.12),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 40, height: 40, child: Center(child: child)),
        ),
      ),
    );
  }
}

/// Saves the audio inside the app for offline listening (no MP3 export).
/// Tap: save · while saving: cancel · when saved: remove the offline copy.
class _OfflineButton extends StatelessWidget {
  final AudioModel audio;
  final Color accent;
  const _OfflineButton({required this.audio, required this.accent});

  @override
  Widget build(BuildContext context) {
    final offline = OfflineAudioService.instance;
    final url = audio.audioUrl;
    return ValueListenableBuilder<Map<String, String>>(
      valueListenable: offline.saved,
      builder: (context, saved, _) => ValueListenableBuilder<Map<String, double>>(
        valueListenable: offline.progress,
        builder: (context, progress, _) {
          final isSaved = saved.containsKey(url);
          final p = progress[url];
          final Widget icon;
          if (p != null) {
            icon = SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: p >= 0 ? p : null,
                strokeWidth: 2.5,
                color: accent,
                backgroundColor: accent.withValues(alpha: 0.2),
              ),
            );
          } else {
            icon = Icon(isSaved ? Icons.download_done_rounded : Icons.download_rounded, color: accent, size: 22);
          }
          return _RoundButton(
            color: accent,
            filled: false,
            tooltip: isSaved ? context.tr('available_offline') : context.tr('make_available_offline'),
            onTap: () async {
              if (p != null) {
                offline.cancel(url);
              } else if (isSaved) {
                await offline.remove(url);
                if (context.mounted) {
                  SnackBarUtils.show(
                    context,
                    context.tr('offline_removed'),
                    duration: const Duration(seconds: 2),
                    topPosition: false,
                  );
                }
              } else {
                final ok = await offline.save(audio);
                if (context.mounted) {
                  SnackBarUtils.show(
                    context,
                    ok ? context.tr('available_offline') : context.tr('offline_failed'),
                    duration: const Duration(seconds: 2),
                    topPosition: false,
                  );
                }
              }
            },
            child: icon,
          );
        },
      ),
    );
  }
}
