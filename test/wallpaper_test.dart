import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/services/verse_wallpaper_service.dart';
import 'package:jugendkompass_app/data/models/verse_model.dart';

void main() {
  test('wallpaper is always upright in phone format, never square', () {
    for (final (screen, name) in [
      (const Size(393, 852), 'iPhone'),
      (const Size(360, 800), 'Android'),
      (const Size(375, 667), 'iPhone SE'),
      (const Size(852, 393), 'turned phone'),
      (const Size(820, 1180), 'iPad'),
      (const Size(673, 720), 'open foldable'),
      (Size.zero, 'no size'),
    ]) {
      final s = VerseWallpaperService.wallpaperSize(screen, 3);
      expect(s.height / s.width, greaterThan(1.7), reason: name);
      expect(s.width, inInclusiveRange(1080, 1440), reason: name);
    }
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('window shows the whole wallpaper (${platform.name})', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = const Size(320 * 2, 568 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final png = (await tester.runAsync(() async {
        final bytes = await VerseWallpaperService.render(
          VerseModel(id: '1', verse: 'Harre auf den HERRN! ' * 12, reference: 'Psalm 27,14', date: DateTime(2027)),
          1080, 2340, null,
        );
        final image = (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
        expect((image.width, image.height), (1080, 2340));
        return bytes;
      }))!;
      await tester.pumpWidget(MaterialApp(home: WallpaperDialog(png: png, ratio: 1080 / 2340)));
      await tester.pump();
      final box = tester.getSize(find.byType(Image));
      expect(box.width / box.height, closeTo(1080 / 2340, 0.01));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
