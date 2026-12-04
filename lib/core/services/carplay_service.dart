import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/read_history_item_model.dart';
import 'package:jugendkompass_app/data/models/video_model.dart';
import 'package:jugendkompass_app/data/services/read_history_service.dart';
import 'package:jugendkompass_app/domain/providers/audio_player_provider.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/video_provider.dart';
import 'package:jugendkompass_app/presentation/navigation/mini_player_overlay.dart'
    show currentAudioNotifier;

/// Daten und Wiedergabe für die CarPlay-Oberfläche (iOS, `ios/Runner/CarPlaySupport.swift`).
///
/// CarPlay zeigt nur Audios und Videos (als Ton) – Artikel sind im Auto nicht lesbar.
/// Abgespielt wird über den normalen [AudioService], damit App, Sperrbildschirm und
/// CarPlay „Now Playing“ denselben Stand haben.
class CarPlayService {
  CarPlayService._();

  static const _channel = MethodChannel('jugendkompass/carplay');
  static ProviderContainer? _container;

  static final Map<String, AudioModel> _audios = {};
  static final Map<String, AudioModel> _videos = {};

  static bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Im `main()` aufrufen, bevor `runApp` läuft. Das muss ohne Widgets funktionieren:
  /// wird die App nur über CarPlay gestartet, gibt es kein iPhone-Fenster.
  static void init(ProviderContainer container) {
    if (!_supported) return;
    _container = container;
    _channel.setMethodCallHandler(_handle);
    // Sprache gewechselt → CarPlay-Listen neu laden
    container.listen(languageProvider, (_, _) => reload());
  }

  /// Bittet CarPlay, die Listen neu zu laden (falls verbunden).
  static Future<void> reload() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod('reload');
    } catch (_) {}
  }

  static Future<dynamic> _handle(MethodCall call) async {
    switch (call.method) {
      case 'library':
        return _library();
      case 'play':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final ids = (args['ids'] as List).cast<String>();
        return _play(args['kind'] as String, ids);
      default:
        throw MissingPluginException();
    }
  }

  static Future<Map<String, dynamic>?> _library() async {
    final container = _container!;
    final language = container.read(languageProvider);
    final code = language.locale.languageCode;
    final t = Translations(language);

    try {
      final audiosFuture = container.read(audioRepositoryProvider).getAudioListLocalized(code);
      final videosFuture = container.read(videoRepositoryProvider).getVideoListLocalized(code, limit: 200);
      final audios = (await audiosFuture)
          .where((a) => (a.title ?? a.post?.title ?? '').trim().isNotEmpty)
          .toList();
      final List<VideoModel> videos = await videosFuture;

      _audios
        ..clear()
        ..addEntries(audios.map((a) => MapEntry(a.id, a)));
      _videos.clear();
      for (final v in videos) {
        if (v.title.trim().isEmpty) continue;
        _videos[v.id] = AudioModel(
          id: v.id,
          url: v.url,
          title: v.title,
          thumbnailUrl: v.imageUrl,
          durationSeconds: v.duration,
          artist: 'Jugendkompass',
        );
      }

      return {
        'labels': {
          'audios': t.get('audios'),
          'videos': t.get('videos'),
          'categories': t.get('carplay_categories'),
          'empty': t.get('carplay_empty'),
          'error': t.get('no_connection'),
          'reload': t.get('carplay_reload'),
          'other': t.get('carplay_other'),
          'play_error': t.get('carplay_play_error'),
        },
        'audios': audios.map(_audioItem).toList(),
        'videos': _videos.values.map(_videoItem).toList(),
      };
    } catch (e) {
      debugPrint('[CarPlay] Laden fehlgeschlagen: $e');
      return null;
    }
  }

  static Map<String, dynamic> _audioItem(AudioModel a) {
    final category = a.post?.categoryName ?? a.post?.categoryNames?.firstOrNull;
    return {
      'id': a.id,
      'title': (a.title ?? a.post?.title ?? '').trim(),
      'subtitle': category,
      'image': a.imageUrl,
      'category': category,
    };
  }

  static Map<String, dynamic> _videoItem(AudioModel v) => {
        'id': v.id,
        'title': (v.title ?? '').trim(),
        'subtitle': null,
        'image': v.imageUrl,
      };

  static Future<bool> _play(String kind, List<String> ids) async {
    final source = kind == 'video' ? _videos : _audios;
    final queue = ids.map((id) => source[id]).whereType<AudioModel>().toList();
    if (queue.isEmpty) return false;

    final container = _container!;
    final first = queue.first;
    try {
      // Wie beim Abspielen in der App: Zustand für Mini-Player/Warteschlange setzen
      container.read(audioQueueProvider.notifier).state = queue;
      container.read(currentQueueIndexProvider.notifier).state = 0;
      container.read(currentAudioProvider.notifier).state = first;
      currentAudioNotifier.value = first;

      ReadHistoryService.instance.markAsRead(
        first.id,
        kind == 'video' ? ReadContentType.video : ReadContentType.audio,
        title: first.title ?? first.post?.title,
        imageUrl: first.imageUrl,
      );

      // Nicht auf setQueue warten: just_audio's play() endet erst, wenn die Wiedergabe pausiert.
      final started = Completer<bool>();
      unawaited(container
          .read(audioServiceProvider)
          .setQueue(queue, startIndex: 0)
          .catchError((Object e) {
        debugPrint('[CarPlay] Abspielen fehlgeschlagen: $e');
        if (!started.isCompleted) started.complete(false);
      }));
      // Kurz warten, damit ein sofortiger Ladefehler noch als Fehler in CarPlay ankommt.
      return started.future.timeout(const Duration(seconds: 2), onTimeout: () => true);
    } catch (e) {
      debugPrint('[CarPlay] Abspielen fehlgeschlagen: $e');
      return false;
    }
  }
}
