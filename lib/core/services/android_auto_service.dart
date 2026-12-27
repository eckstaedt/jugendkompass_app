import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/core/localization/app_translations.dart';
import 'package:jugendkompass_app/core/services/car_library.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Menü für Android Auto: wie CarPlay die Ordner Audios, Kategorien und Videos (als Ton).
///
/// Android Auto fragt das Menü über den Medien-Dienst der App ab (`getChildren`), die
/// angepasste Kopie von just_audio_background (`third_party/`) leitet das hierher.
/// Inhalte und Abspielen kommen aus [CarLibrary]. Titelbilder laufen über
/// `CarArtProvider.kt`, weil Android Auto keine Web-Bilder laden kann.
///
/// Medien-IDs: Ordner `audios`, `videos`, `categories`, `cat:<Name>`; Titel `<Ordner>/<ID>`.
class AndroidAutoService implements JustAudioBrowser {
  AndroidAutoService._();

  static final instance = AndroidAutoService._();

  static const root = 'root'; // AudioService.browsableRootId
  static const recent = 'recent'; // AudioService.recentRootId
  static const audiosId = 'audios';
  static const videosId = 'videos';
  static const categoriesId = 'categories';
  static const _catPrefix = 'cat:';
  static const _retryPrefix = 'retry:';

  static const _artAuthority = 'io.stephanus.jugendkompass.carart';

  /// Darstellung im Auto: Ordner und Titel als Liste, Sprachsuche erlaubt.
  static const rootExtras = <String, dynamic>{
    'android.media.browse.SEARCH_SUPPORTED': true,
    'android.media.browse.CONTENT_STYLE_SUPPORTED': true,
    'android.media.browse.CONTENT_STYLE_BROWSABLE_HINT': 1,
    'android.media.browse.CONTENT_STYLE_PLAYABLE_HINT': 1,
  };

  static bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool _failed = false;

  /// Im `main()` nach `JustAudioBackground.init` aufrufen. Muss ohne Widgets laufen:
  /// startet Android Auto die App, gibt es kein Fenster.
  static void init(ProviderContainer container) {
    if (!_supported) return;
    CarLibrary.init(container);
    JustAudioBackground.browser = instance;
    // Sprache gewechselt → Menü neu laden
    container.listen(languageProvider, (_, _) => instance._reload());
  }

  Translations get _t => Translations(CarLibrary.container.read(languageProvider));

  /// Für Tests: Inhalte stehen schon in [CarLibrary], nicht laden.
  @visibleForTesting
  void debugMarkLoaded() {
    CarLibrary.loadedAt = DateTime.now();
    _failed = false;
  }

  Future<void> _ensureLoaded() async {
    if (CarLibrary.hasContent) {
      _failed = false;
      // Etwas ist da: sofort zeigen, Neues im Hintergrund holen.
      if (CarLibrary.stale) unawaited(_reload());
      return;
    }
    if (CarLibrary.loadedAt != null) return;
    _failed = !await CarLibrary.load();
  }

  Future<void> _reload() async {
    _failed = !await CarLibrary.load();
    if (CarLibrary.loadedAt == null) return; // weiter offline: nichts Neues
    for (final id in [root, audiosId, videosId, categoriesId]) {
      JustAudioBackground.notifyChildrenChanged(id);
    }
  }

  // ── Menü ──

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    if (parentMediaId == root) {
      final t = _t;
      return [
        _folder(audiosId, t.get('audios')),
        _folder(categoriesId, t.get('carplay_categories')),
        _folder(videosId, t.get('videos')),
      ];
    }
    if (parentMediaId == recent) return const [];

    // „Keine Verbindung – erneut versuchen“ geöffnet → neu laden
    var parent = parentMediaId;
    if (parent.startsWith(_retryPrefix)) {
      parent = parent.substring(_retryPrefix.length);
      if (CarLibrary.loadedAt == null) _failed = !await CarLibrary.load();
    }

    await _ensureLoaded();
    if (_failed) {
      return [_folder('$_retryPrefix$parent', _t.get('no_connection'), subtitle: _t.get('carplay_reload'))];
    }

    if (parent == categoriesId) {
      final t = _t;
      return [
        for (final name in _categoryNames()) _folder('$_catPrefix${Uri.encodeComponent(name)}', name),
        if (CarLibrary.audios.any((a) => CarLibrary.categoryOf(a) == null))
          _folder(_catPrefix, t.get('carplay_other')),
      ];
    }
    return _itemsOf(parent).map((a) => _playable(parent, a)).toList();
  }

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    final ref = _parse(mediaId);
    if (ref == null) return null;
    await _ensureLoaded();
    final item = _find(ref.$1, ref.$2);
    return item == null ? null : _playable(ref.$1, item);
  }

  @override
  Future<List<MediaItem>> search(String query, [Map<String, dynamic>? extras]) async {
    await _ensureLoaded();
    return [
      for (final a in _search(CarLibrary.audios, query)) _playable(audiosId, a),
      for (final v in _search(CarLibrary.videos, query)) _playable(videosId, v),
    ];
  }

  // ── Abspielen ──

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) async {
    final ref = _parse(mediaId);
    if (ref == null) return;
    await _ensureLoaded();
    final list = _itemsOf(ref.$1);
    final start = list.indexWhere((a) => a.id == ref.$2);
    if (start < 0) return;
    // Ab dem gewählten Titel weiter durch den Ordner
    await CarLibrary.play(list.sublist(start), isVideo: ref.$1 == videosId);
  }

  /// Sprachbefehl („Spiele … auf Jugendkompass“). Leere Anfrage = neueste Audios.
  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) async {
    await _ensureLoaded();
    if (query.trim().isEmpty) {
      await CarLibrary.play(CarLibrary.audios, isVideo: false);
      return;
    }
    final audios = _search(CarLibrary.audios, query);
    if (audios.isNotEmpty) {
      await CarLibrary.play(audios, isVideo: false);
      return;
    }
    final videos = _search(CarLibrary.videos, query);
    if (videos.isNotEmpty) await CarLibrary.play(videos, isVideo: true);
  }

  // ── Hilfen ──

  List<String> _categoryNames() {
    final names = <String>{};
    for (final a in CarLibrary.audios) {
      final c = CarLibrary.categoryOf(a);
      if (c != null && c.trim().isNotEmpty) names.add(c);
    }
    return names.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Titel eines Ordners (`audios`, `videos`, `cat:<Name>`; `cat:` = ohne Kategorie).
  List<AudioModel> _itemsOf(String parent) {
    if (parent == audiosId) return CarLibrary.audios;
    if (parent == videosId) return CarLibrary.videos;
    if (parent.startsWith(_catPrefix)) {
      final encoded = parent.substring(_catPrefix.length);
      final name = encoded.isEmpty ? null : Uri.decodeComponent(encoded);
      return CarLibrary.audios.where((a) {
        final c = CarLibrary.categoryOf(a);
        return name == null ? c == null : c == name;
      }).toList();
    }
    return const [];
  }

  AudioModel? _find(String parent, String id) =>
      _itemsOf(parent).where((a) => a.id == id).firstOrNull;

  /// `<Ordner>/<ID>` → (Ordner, ID). Ordnernamen enthalten kein `/` (kodiert).
  static (String, String)? _parse(String mediaId) {
    final i = mediaId.lastIndexOf('/');
    if (i <= 0 || i == mediaId.length - 1) return null;
    return (mediaId.substring(0, i), mediaId.substring(i + 1));
  }

  static List<AudioModel> _search(List<AudioModel> list, String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    return list.where((a) {
      final hay = '${CarLibrary.titleOf(a)} ${CarLibrary.categoryOf(a) ?? ''}'.toLowerCase();
      return words.every(hay.contains);
    }).toList();
  }

  static MediaItem _folder(String id, String title, {String? subtitle}) => MediaItem(
        id: id,
        title: title,
        displaySubtitle: subtitle,
        playable: false,
      );

  static MediaItem _playable(String parent, AudioModel a) => MediaItem(
        id: '$parent/${a.id}',
        title: CarLibrary.titleOf(a),
        artist: a.artist ?? 'Jugendkompass',
        displaySubtitle: parent == videosId ? null : CarLibrary.categoryOf(a),
        duration: a.durationSeconds != null ? Duration(seconds: a.durationSeconds!) : null,
        artUri: carArtUri(CarLibrary.imageOf(a)),
        playable: true,
      );

  /// Web-Bild → `content://`-Adresse des CarArtProvider (null, wenn kein https-Bild).
  @visibleForTesting
  static Uri? carArtUri(String? imageUrl) {
    final url = imageUrl?.trim();
    if (url == null || !url.startsWith('https://')) return null;
    return Uri(scheme: 'content', host: _artAuthority, path: '/img', queryParameters: {'u': url});
  }
}
