import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/models/video_model.dart';
import 'package:jugendkompass_app/data/services/read_history_service.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/video_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart'
    show currentAudioNotifier;

/// Inhalte und Wiedergabe fürs Auto – gemeinsam für CarPlay (iOS) und Android Auto.
///
/// Im Auto gibt es nur Audios und Videos (als Ton); Artikel sind dort nicht lesbar.
/// Abgespielt wird über den normalen AudioService, damit App, Sperrbildschirm und
/// Auto denselben Stand haben.
class CarLibrary {
  CarLibrary._();

  static ProviderContainer? _container;
  static ProviderContainer get container => _container!;
  static bool get ready => _container != null;

  /// Audios in der Reihenfolge der App (neueste zuerst).
  static List<AudioModel> audios = const [];

  /// Videos als abspielbare Audios (nur Ton).
  static List<AudioModel> videos = const [];

  static Future<bool>? _loading;

  static void init(ProviderContainer container) => _container = container;

  /// Kategorie eines Audios (oder null).
  static String? categoryOf(AudioModel a) =>
      a.post?.categoryName ?? a.post?.categoryNames?.firstOrNull;

  static String titleOf(AudioModel a) => (a.title ?? a.post?.title ?? '').trim();

  /// Lädt Audios und Videos in der aktuellen App-Sprache. `false` = Fehler (z. B. offline).
  /// Gleichzeitige Aufrufe teilen sich einen Ladevorgang.
  static Future<bool> load() => _loading ??= _load().whenComplete(() => _loading = null);

  static Future<bool> _load() async {
    final code = container.read(languageProvider).locale.languageCode;
    try {
      final audiosFuture = container.read(audioRepositoryProvider).getAudioListLocalized(code);
      final videosFuture =
          container.read(videoRepositoryProvider).getVideoListLocalized(code, limit: 200);
      final loadedAudios = (await audiosFuture).where((a) => titleOf(a).isNotEmpty).toList();
      final List<VideoModel> loadedVideos = await videosFuture;

      audios = loadedAudios;
      videos = [
        for (final v in loadedVideos)
          if (v.title.trim().isNotEmpty)
            AudioModel(
              id: v.id,
              url: v.url,
              title: v.title,
              thumbnailUrl: v.imageUrl,
              durationSeconds: v.duration,
              artist: 'Jugendkompass',
            ),
      ];
      return true;
    } catch (e) {
      debugPrint('[Auto] Laden fehlgeschlagen: $e');
      return false;
    }
  }

  static AudioModel? audioById(String id) => audios.where((a) => a.id == id).firstOrNull;
  static AudioModel? videoById(String id) => videos.where((v) => v.id == id).firstOrNull;

  /// Spielt [queue] ab Index 0 ab. [isVideo] steuert den Eintrag im Verlauf.
  /// `false`, wenn das Abspielen sofort fehlschlägt.
  static Future<bool> play(List<AudioModel> queue, {required bool isVideo}) async {
    if (queue.isEmpty) return false;
    final first = queue.first;
    try {
      // Wie beim Abspielen in der App: Zustand für Mini-Player/Warteschlange setzen
      container.read(audioQueueProvider.notifier).state = queue;
      container.read(currentQueueIndexProvider.notifier).state = 0;
      container.read(currentAudioProvider.notifier).state = first;
      currentAudioNotifier.value = first;

      ReadHistoryService.instance.markAsRead(
        first.id,
        isVideo ? ReadContentType.video : ReadContentType.audio,
        title: first.title ?? first.post?.title,
        imageUrl: first.imageUrl,
      );

      // Nicht auf setQueue warten: just_audio's play() endet erst, wenn die Wiedergabe pausiert.
      final started = Completer<bool>();
      unawaited(container
          .read(audioServiceProvider)
          .setQueue(queue, startIndex: 0)
          .catchError((Object e) {
        debugPrint('[Auto] Abspielen fehlgeschlagen: $e');
        if (!started.isCompleted) started.complete(false);
      }));
      // Kurz warten, damit ein sofortiger Ladefehler noch als Fehler im Auto ankommt.
      return started.future.timeout(const Duration(seconds: 2), onTimeout: () => true);
    } catch (e) {
      debugPrint('[Auto] Abspielen fehlgeschlagen: $e');
      return false;
    }
  }
}
