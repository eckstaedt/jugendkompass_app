import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';

/// Makes audios available offline inside the app (not a download to the
/// device's files): the file lives in the app's support directory and the
/// player uses it instead of the network URL.
///
/// State per audio URL: not saved, saving (progress 0..1), saved.
class OfflineAudioService {
  OfflineAudioService._();
  static final OfflineAudioService instance = OfflineAudioService._();

  static const _indexKey = 'offline_audios';
  static const _metaKey = 'offline_audios_meta';

  /// Titel, Cover, Dauer der gespeicherten Audios (URL → JSON), damit die Liste auch offline erscheint.
  Map<String, Map<String, dynamic>> _meta = {};

  /// Gespeicherte Audios, neueste zuerst (für die Offline-Ansicht).
  List<AudioModel> get savedAudios => saved.value.keys
      .where(_meta.containsKey)
      .map((u) => AudioModel.fromJson(_meta[u]!))
      .toList()
      .reversed
      .toList();

  /// Saved audio with this [id], if any (works without network).
  AudioModel? savedById(String id) => savedAudios.where((a) => a.id == id).firstOrNull;

  /// Saved audios: URL → local file path.
  final ValueNotifier<Map<String, String>> saved = ValueNotifier(const {});

  /// Running downloads: URL → progress (0..1, or -1 if size unknown).
  final ValueNotifier<Map<String, double>> progress = ValueNotifier(const {});

  final Map<String, http.Client> _clients = {};
  bool _loaded = false;

  static bool get supported => !kIsWeb;

  Future<void> init() async {
    if (_loaded || !supported) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final rawMeta = p.getString(_metaKey);
      if (rawMeta != null) {
        _meta = (jsonDecode(rawMeta) as Map).map((k, v) => MapEntry(k as String, Map<String, dynamic>.from(v as Map)));
      }
      final raw = p.getString(_indexKey);
      if (raw == null) return;
      final map = Map<String, String>.from(jsonDecode(raw) as Map);
      // iOS moves the app folder with every update: the stored absolute path is
      // old then, the file is still there under the same name.
      final dir = await _dir();
      map.updateAll((_, path) => File(path).existsSync() ? path : '${dir.path}/${path.split('/').last}');
      // Drop entries whose file is gone (e.g. cleared by the system).
      map.removeWhere((_, path) => !File(path).existsSync());
      saved.value = map;
    } catch (e) {
      debugPrint('[OfflineAudio] init: $e');
    }
  }

  /// Local file path for [url] if saved, else null (synchronous, for the player).
  String? localPath(String url) {
    final path = saved.value[url];
    if (path == null) return null;
    return File(path).existsSync() ? path : null;
  }

  bool isSaved(String url) => saved.value.containsKey(url);
  bool isSaving(String url) => progress.value.containsKey(url);

  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/offline_audio');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  String _fileName(String url) {
    final ext = RegExp(r'\.(mp3|m4a|aac|wav|ogg)(\?|$)', caseSensitive: false)
            .firstMatch(url)
            ?.group(1)
            ?.toLowerCase() ??
        'mp3';
    // Stable, file-system-safe name from the URL.
    final id = base64Url.encode(utf8.encode(url)).replaceAll('=', '');
    final short = id.length > 120 ? id.substring(id.length - 120) : id;
    return '$short.$ext';
  }

  void _setProgress(String url, double? value) {
    final next = Map<String, double>.from(progress.value);
    if (value == null) {
      next.remove(url);
    } else {
      next[url] = value;
    }
    progress.value = next;
  }

  Future<void> _persist(Map<String, String> map) async {
    saved.value = map;
    _meta.removeWhere((k, _) => !map.containsKey(k));
    final p = await SharedPreferences.getInstance();
    await p.setString(_indexKey, jsonEncode(map));
    await p.setString(_metaKey, jsonEncode(_meta));
  }

  /// Downloads [audio] into the app. Returns true on success.
  Future<bool> save(AudioModel audio) async {
    final url = audio.audioUrl;
    if (!supported || isSaved(url) || isSaving(url)) return isSaved(url);
    await init();
    _setProgress(url, 0);
    final client = http.Client();
    _clients[url] = client;
    File? tmp;
    try {
      final dir = await _dir();
      final target = File('${dir.path}/${_fileName(url)}');
      tmp = File('${target.path}.part');
      final res = await client.send(http.Request('GET', Uri.parse(url)));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final total = res.contentLength ?? 0;
      var received = 0;
      final sink = tmp.openWrite();
      var lastTick = DateTime.now();
      try {
        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          final now = DateTime.now();
          if (now.difference(lastTick).inMilliseconds > 120) {
            lastTick = now;
            _setProgress(url, total > 0 ? received / total : -1);
          }
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && received < total) throw const HttpException('unvollständig');
      await tmp.rename(target.path);
      _meta[url] = {...audio.toJson(), 'thumbnail_url': audio.imageUrl, 'title': audio.title ?? audio.post?.title};
      await _persist({...saved.value, url: target.path});
      return true;
    } catch (e) {
      debugPrint('[OfflineAudio] save failed: $e');
      try {
        if (tmp != null && tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      return false;
    } finally {
      client.close();
      _clients.remove(url);
      _setProgress(url, null);
    }
  }

  /// Stops a running download.
  void cancel(String url) => _clients[url]?.close();

  /// Deletes every offline copy and stops running downloads (app reset).
  Future<void> removeAll() async {
    if (!supported) return;
    _clients.keys.toList().forEach(cancel);
    try {
      final dir = await _dir();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (e) {
      debugPrint('[OfflineAudio] removeAll: $e');
    }
    await _persist(const {});
  }

  /// Removes the offline copy of [url].
  Future<void> remove(String url) async {
    final path = saved.value[url];
    if (path != null) {
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    final next = Map<String, String>.from(saved.value)..remove(url);
    await _persist(next);
  }
}
