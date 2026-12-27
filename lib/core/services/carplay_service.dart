import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/car_library.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';

/// Daten und Wiedergabe für die CarPlay-Oberfläche (iOS, `ios/Runner/CarPlaySupport.swift`).
///
/// Inhalte und Abspielen kommen aus [CarLibrary] (gemeinsam mit Android Auto).

class CarPlayService {
  CarPlayService._();

  static const _channel = MethodChannel('jugendkompass/carplay');

  static bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Im `main()` aufrufen, bevor `runApp` läuft. Das muss ohne Widgets funktionieren:
  /// wird die App nur über CarPlay gestartet, gibt es kein iPhone-Fenster.
  static void init(ProviderContainer container) {
    if (!_supported) return;
    CarLibrary.init(container);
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
        final isVideo = args['kind'] == 'video';
        final queue = ids
            .map(isVideo ? CarLibrary.videoById : CarLibrary.audioById)
            .whereType<AudioModel>()
            .toList();
        return CarLibrary.play(queue, isVideo: isVideo);
      default:
        throw MissingPluginException();
    }
  }

  static Future<Map<String, dynamic>?> _library() async {
    if (!await CarLibrary.load()) return null;
    final t = Translations(CarLibrary.container.read(languageProvider));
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
      'audios': CarLibrary.audios.map(_audioItem).toList(),
      'videos': CarLibrary.videos.map(_videoItem).toList(),
    };
  }

  static Map<String, dynamic> _audioItem(AudioModel a) {
    final category = CarLibrary.categoryOf(a);
    return {
      'id': a.id,
      'title': CarLibrary.titleOf(a),
      'subtitle': category,
      'image': CarLibrary.imageOf(a),
      'category': category,
    };
  }

  static Map<String, dynamic> _videoItem(AudioModel v) => {
        'id': v.id,
        'title': (v.title ?? '').trim(),
        'subtitle': null,
        'image': CarLibrary.imageOf(v),
      };
}
