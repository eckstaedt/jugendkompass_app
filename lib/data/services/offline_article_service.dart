import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';

/// Keeps the articles opened last on the device, so they can be read without
/// internet. Happens by itself, nobody has to save anything.
class OfflineArticleService {
  OfflineArticleService._();
  static final OfflineArticleService instance = OfflineArticleService._();

  static const maxArticles = 50;

  /// Newest opened first.
  final ValueNotifier<List<PostModel>> articles = ValueNotifier(const []);

  Future<void>? _loading;

  /// Writes run one after the other, the last state wins.
  Future<void> _writing = Future.value();

  Future<void> init() => _loading ??= _load();

  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/offline_articles.json');

  Future<void> _load() async {
    if (kIsWeb) return;
    try {
      final file = await _file();
      if (!file.existsSync()) return;
      articles.value = [
        for (final json in jsonDecode(await file.readAsString()) as List)
          PostModel.fromJson(Map<String, dynamic>.from(json as Map)),
      ];
    } catch (e) {
      debugPrint('[OfflineArticles] load: $e');
    }
  }

  PostModel? byId(String id) => articles.value.where((p) => p.id == id).firstOrNull;

  /// Called when an article is opened.
  Future<void> remember(PostModel post) async {
    if (kIsWeb || post.body.trim().isEmpty) return;
    await init();
    articles.value = [post, ...articles.value.where((p) => p.id != post.id)].take(maxArticles).toList();
    await _persist();
  }

  /// App reset.
  Future<void> removeAll() async {
    if (kIsWeb) return;
    await init();
    articles.value = const [];
    await _persist();
  }

  Future<void> _persist() => _writing = _writing.then((_) async {
        try {
          final file = await _file();
          final list = articles.value;
          if (list.isEmpty) {
            if (file.existsSync()) await file.delete();
            return;
          }
          // Via a second file: a kill while writing must not destroy the list.
          final tmp = File('${file.path}.part');
          await tmp.writeAsString(jsonEncode([
            for (final p in list)
              {
                ...p.toJson(),
                'categories': [
                  for (final name in p.categoryNames ?? [?p.categoryName]) {'name': name},
                ],
              },
          ]));
          await tmp.rename(file.path);
        } catch (e) {
          debugPrint('[OfflineArticles] save: $e');
        }
      });
}
