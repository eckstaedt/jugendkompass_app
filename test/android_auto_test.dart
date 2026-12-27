import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jugendkompass_app/core/services/android_auto_service.dart';
import 'package:jugendkompass_app/core/services/car_library.dart';
import 'package:jugendkompass_app/data/models/audio_model.dart';
import 'package:jugendkompass_app/data/models/post_model.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

AudioModel _audio(String id, String title, {String? category, String? image}) => AudioModel(
      id: id,
      url: 'https://api.jugendkompass.com/storage/v1/object/public/audios/$id.mp3',
      title: title,
      post: PostModel(
        id: 'p$id',
        title: title,
        body: '',
        categoryName: category,
        imageUrl: image,
        createdAt: DateTime(2026, 12, 1),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final auto = AndroidAutoService.instance;

  setUp(() async {
    dotenv.testLoad(fileInput: 'SUPABASE_URL=https://api.jugendkompass.com');
    SharedPreferences.setMockInitialValues({});
    await UserPreferencesService.instance.init();
    CarLibrary.init(ProviderContainer());
    CarLibrary.audios = [
      _audio('a1', 'Mut im Alltag', category: 'Glaube', image: 'https://wp.jugendkompass.com/a1.jpg'),
      _audio('a2', 'Freundschaft', category: 'Leben'),
      _audio('a3', 'Gebet am Morgen', category: 'Glaube'),
      _audio('a4', 'Ohne Kategorie'),
    ];
    CarLibrary.videos = [AudioModel(id: 'v1', url: 'https://x/v1.mp4', title: 'Jugendtag 2026')];
    auto.debugMarkLoaded();
  });

  test('eigene Bilder klein laden, nicht das Original', () async {
    CarLibrary.audios = [
      _audio('a1', 'Mut', image: 'https://api.jugendkompass.com/storage/v1/object/public/posts/a.jpg'),
    ];
    final art = (await auto.getChildren('audios')).single.artUri!;
    expect(art.queryParameters['u'],
        'https://api.jugendkompass.com/storage/v1/render/image/public/posts/a.jpg?width=320&quality=75');
  });

  test('Startmenü: Audios, Kategorien, Videos als Ordner', () async {
    final root = await auto.getChildren(AndroidAutoService.root);
    expect(root.map((m) => m.id), ['audios', 'categories', 'videos']);
    expect(root.every((m) => m.playable == false), isTrue);
    expect(await auto.getChildren(AndroidAutoService.recent), isEmpty);
  });

  test('Audios sind abspielbar, mit Kategorie und Bild über content://', () async {
    final audios = await auto.getChildren('audios');
    expect(audios.map((m) => m.id), ['audios/a1', 'audios/a2', 'audios/a3', 'audios/a4']);
    expect(audios.first.playable, isTrue);
    expect(audios.first.displaySubtitle, 'Glaube');
    final art = audios.first.artUri!;
    expect(art.scheme, 'content');
    expect(art.host, 'io.stephanus.jugendkompass.carart');
    expect(art.queryParameters['u'], 'https://wp.jugendkompass.com/a1.jpg');
    expect(audios[1].artUri, isNull);
  });

  test('Kategorien: sortiert, „Sonstiges“ für Audios ohne Kategorie', () async {
    final cats = await auto.getChildren('categories');
    expect(cats.map((m) => m.title).take(2), ['Glaube', 'Leben']);
    expect(cats.length, 3);
    final glaube = await auto.getChildren(cats.first.id);
    expect(glaube.map((m) => m.title), ['Mut im Alltag', 'Gebet am Morgen']);
    final other = await auto.getChildren(cats.last.id);
    expect(other.map((m) => m.title), ['Ohne Kategorie']);
  });

  test('Kategorie mit Sonderzeichen bleibt eindeutig', () async {
    CarLibrary.audios = [_audio('x', 'Test', category: 'Bibel / Fragen & Antworten')];
    final cats = await auto.getChildren('categories');
    final items = await auto.getChildren(cats.single.id);
    expect(items.single.title, 'Test');
    expect((await auto.getMediaItem(items.single.id))?.title, 'Test');
  });

  test('Videos und Suche', () async {
    final videos = await auto.getChildren('videos');
    expect(videos.single.id, 'videos/v1');
    final found = await auto.search('glaube');
    expect(found.map((m) => m.id), ['audios/a1', 'audios/a3']);
    expect((await auto.search('jugendtag')).single.id, 'videos/v1');
    expect(await auto.getMediaItem('quatsch'), isNull);
  });
}
