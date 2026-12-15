import 'dart:math' as math;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:jugendkompass_app/core/config/env_config.dart';

/// Faster cover images.
///
/// 1. [sized] asks Supabase Storage for a version scaled to the displayed size
///    (`/render/image/…?width=`) instead of the original (often 0.3–1.5 MB).
///    Widths are rounded up to a few fixed steps, so the server and the cache
///    see the same few URLs.
/// 2. [manager] keeps images on the device for 7 days, whatever the server's
///    `max-age=3600` says (file names in storage are unique, a new image gets
///    a new name).
/// 3. If the scaled version fails (e.g. image service off), the cache loads the
///    original instead, so images never break because of this.
class AppImageCache {
  AppImageCache._();

  static final CacheManager manager = CacheManager(
    Config(
      'jkImages',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 1500,
      fileService: _ImageFileService(),
    ),
  );

  static const _objectPath = '/storage/v1/object/public/';
  static const _renderPath = '/storage/v1/render/image/public/';
  static const _steps = [160, 320, 480, 720, 1080];
  static final _scalable = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false);

  /// URL for showing [url] about [logicalWidth] wide (null = unknown → original).
  static String sized(
    String url,
    double? logicalWidth, {
    double devicePixelRatio = 3,
  }) {
    if (logicalWidth == null || !logicalWidth.isFinite || logicalWidth <= 0) {
      return url;
    }
    final base = EnvConfig.supabaseUrl;
    if (base.isEmpty || !url.startsWith('$base$_objectPath')) return url;
    final path = Uri.parse(url).path;
    if (!_scalable.hasMatch(path)) return url;

    final px = logicalWidth * math.min(devicePixelRatio, 3);
    final step = _steps.firstWhere((s) => s >= px, orElse: () => -1);
    if (step < 0) return url; // full screen on a big display: original
    return '${url.replaceFirst(_objectPath, _renderPath).split('?').first}'
        '?width=$step&quality=75';
  }

  /// Original URL of a scaled one (or null if [url] is not scaled).
  static String? originalOf(String url) {
    if (!url.contains(_renderPath)) return null;
    return url.replaceFirst(_renderPath, _objectPath).split('?').first;
  }
}

class _ImageFileService extends HttpFileService {
  static const _keep = Duration(days: 7);

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final original = AppImageCache.originalOf(url);
    if (original != null) {
      try {
        final response = await super.get(url, headers: headers);
        if (response.statusCode == 200) return _LongLived(response, _keep);
      } catch (_) {}
      return _LongLived(await super.get(original, headers: headers), _keep);
    }
    return _LongLived(await super.get(url, headers: headers), _keep);
  }
}

/// Same response, but valid for [keep] instead of the server's max-age.
class _LongLived implements FileServiceResponse {
  _LongLived(this._inner, Duration keep) : validTill = DateTime.now().add(keep);

  final FileServiceResponse _inner;

  @override
  final DateTime validTill;

  @override
  Stream<List<int>> get content => _inner.content;
  @override
  int? get contentLength => _inner.contentLength;
  @override
  int get statusCode => _inner.statusCode;
  @override
  String? get eTag => _inner.eTag;
  @override
  String get fileExtension => _inner.fileExtension;
}
