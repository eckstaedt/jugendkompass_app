import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/services/offline_article_service.dart';

void main() {
  test('zuletzt geöffnete Artikel: gespeichert, begrenzt, nach Neustart da, Reset löscht', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('jk_offline');
    addTearDown(() => dir.delete(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
    PostModel post(int i, {String body = '<p>Text</p>'}) => PostModel(
        id: '$i', title: 'Artikel $i', body: body, categoryNames: const ['Glaube'], createdAt: DateTime(2026));
    final service = OfflineArticleService.instance;
    for (var i = 0; i < 52; i++) {
      await service.remember(post(i));
    }
    await service.remember(post(10));
    await service.remember(post(99, body: ''));
    expect(service.articles.value.length, OfflineArticleService.maxArticles);
    expect(service.articles.value.first.id, '10');
    expect(service.byId('0'), isNull);
    expect(service.byId('99'), isNull);

    final file = File('${dir.path}/offline_articles.json');
    final stored = (jsonDecode(await file.readAsString()) as List)
        .map((j) => PostModel.fromJson(Map<String, dynamic>.from(j as Map)))
        .toList();
    expect(stored.first.body, '<p>Text</p>');
    expect(stored.first.categoryNames, ['Glaube']);
    await service.removeAll();
    expect(file.existsSync(), isFalse);
  });
}
