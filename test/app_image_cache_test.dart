import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/services/app_image_cache.dart';

void main() {
  const base = 'https://api.jugendkompass.com';
  const img = '$base/storage/v1/object/public/posts/abc.jpeg';

  setUpAll(() => dotenv.testLoad(fileInput: 'SUPABASE_URL=$base'));

  test('scales storage images to the next width step', () {
    expect(AppImageCache.sized(img, 60),
        '$base/storage/v1/render/image/public/posts/abc.jpeg?width=320&quality=75');
    expect(AppImageCache.sized(img, 46, devicePixelRatio: 2),
        '$base/storage/v1/render/image/public/posts/abc.jpeg?width=160&quality=75');
  });

  test('keeps originals when scaling makes no sense', () {
    expect(AppImageCache.sized(img, null), img);
    expect(AppImageCache.sized(img, 2000), img);
    expect(AppImageCache.sized('$base/storage/v1/object/public/posts/a.gif', 60), endsWith('a.gif'));
    expect(AppImageCache.sized('https://i.ytimg.com/vi/x/hq.jpg', 60), 'https://i.ytimg.com/vi/x/hq.jpg');
  });

  test('finds the original of a scaled URL', () {
    expect(AppImageCache.originalOf(AppImageCache.sized(img, 100)), img);
    expect(AppImageCache.originalOf(img), isNull);
  });
}
