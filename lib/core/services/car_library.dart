import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:jugendkompass_app/core/services/app_image_cache.dart';
import 'package:jugendkompass_app/data/services/image_localizer.dart';
import 'package:jugendkompass_app/data/services/offline_audio_service.dart';
import 'package:jugendkompass_app/domain/providers/read_history_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/models/video_model.dart';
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

  /// Zeitpunkt des letzten erfolgreichen Ladens (null = nur Offline-Stand oder nichts).
  static DateTime? loadedAt;

  /// Zeitpunkt des letzten Ladeversuchs, auch wenn er fehlschlug.
  static DateTime? triedAt;

  static const maxAge = Duration(minutes: 10);

  static bool get hasContent => audios.isNotEmpty || videos.isNotEmpty;

  /// Inhalte sollten neu vom Server geholt werden (höchstens ein Versuch alle 30 Sekunden).
  static bool get stale {
    final now = DateTime.now();
    final loaded = loadedAt, tried = triedAt;
    if (loaded != null && now.difference(loaded) < maxAge) return false;
    return tried == null || now.difference(tried) > const Duration(seconds: 30);
  }

  /// Kleines Titelbild in der App-Sprache (statt des großen Originals).
  static String? imageOf(AudioModel a) {
    final url = ImageLocalizer.maybe(a.imageUrl);
    return url == null ? null : AppImageCache.sized(url, 100);
  }

  static bool _isYouTube(String url) => url.contains('youtube.com') || url.contains('youtu.be');

  /// Lädt Audios und Videos in der aktuellen App-Sprache. Ohne Netz bleiben die zuletzt
  /// geladenen Inhalte, sonst die in der App gespeicherten Audios. `false` = gar nichts da.
  /// Gleichzeitige Aufrufe teilen sich einen Ladevorgang.
  static Future<bool> load() => _loading ??= _loadCurrent().whenComplete(() => _loading = null);

  static String get _language => container.read(languageProvider).locale.languageCode;

  /// Wechselt die Sprache während des Ladens, wird noch einmal geladen.
  static Future<bool> _loadCurrent() async {
    for (var i = 0;; i++) {
      final code = _language;
      final ok = await _load(code);
      if (code == _language || i == 2) return ok;
    }
  }

  static Future<bool> _load(String code) async {
    triedAt = DateTime.now();
    try {
      const limit = Duration(seconds: 25);
      final audiosFuture =
          container.read(audioRepositoryProvider).getAudioListLocalized(code).timeout(limit);
      final videosFuture =
          container.read(videoRepositoryProvider).getVideoListLocalized(code, limit: 200).timeout(limit);
      final results = await Future.wait<Object>([audiosFuture, videosFuture]);
      final loadedAudios =
          (results[0] as List<AudioModel>).where((a) => titleOf(a).isNotEmpty).toList();
      final loadedVideos = results[1] as List<VideoModel>;

      audios = loadedAudios;
      videos = [
        for (final v in loadedVideos)
          // YouTube-Seiten sind keine Mediendatei: im Auto käme nur Stille.
          if (v.title.trim().isNotEmpty && !_isYouTube(v.url))
            AudioModel(
              id: v.id,
              url: v.url,
              title: v.title,
              thumbnailUrl: v.imageUrl,
              durationSeconds: v.duration,
              artist: 'Jugendkompass',
            ),
      ];
      loadedAt = DateTime.now();
      return true;
    } catch (e) {
      debugPrint('[Auto] Laden fehlgeschlagen: $e');
      loadedAt = null;
      if (hasContent) return true;
      await OfflineAudioService.instance.init();
      audios = OfflineAudioService.instance.savedAudios.where((a) => titleOf(a).isNotEmpty).toList();
      return audios.isNotEmpty;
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

      // Videos merkt sich die App unter ihrer Adresse, nicht unter der ID.
      container.read(readHistoryProvider.notifier).markAsRead(
        isVideo ? first.audioUrl : first.id,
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
