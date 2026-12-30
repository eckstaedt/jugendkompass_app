import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/data/services/content_localizer.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Stories. Reads and writes only through the server functions.
class StoryRepository {
  StoryRepository(this._supabase);

  final SupabaseClient _supabase;

  static const _keyViewer = 'story_viewer_key';

  /// Random key of this device, used for stories only. Never the device id:
  /// that one is publicly readable in `likes`.
  Future<String> _viewerKey() async {
    final prefs = UserPreferencesService.instance;
    final saved = prefs.getString(_keyViewer);
    if (saved != null) return saved;
    final key = const Uuid().v4();
    await prefs.setString(_keyViewer, key);
    return key;
  }

  Future<List<Story>> load(String language) async {
    final data = await _supabase.rpc('get_stories', params: {'p_key': await _viewerKey()});
    final rows = [for (final r in data as List) Map<String, dynamic>.from(r as Map)];
    // Options are translated one by one ("option:0", "option:1" …).
    for (final row in rows) {
      final options = (row['options'] as List?) ?? const [];
      for (var i = 0; i < options.length; i++) {
        row['option:$i'] = options[i];
      }
    }
    await ContentLocalizer.forClient(_supabase).localizeEntityRows(
      rows,
      language,
      entityType: 'story',
      fields: {
        for (final f in const ['headline', 'subline', 'body', 'button_label', 'option:0', 'option:1', 'option:2', 'option:3'])
          f: f,
      },
    );
    for (final row in rows) {
      final options = (row['options'] as List?) ?? const [];
      row['options'] = [for (var i = 0; i < options.length; i++) row['option:$i']];
    }
    return rows.map(Story.fromJson).toList();
  }

  Future<void> seen(String id) async =>
      _supabase.rpc('story_seen', params: {'p_id': id, 'p_key': await _viewerKey()});

  Future<void> react(String id, String? reaction) async => _supabase
      .rpc('story_react', params: {'p_id': id, 'p_key': await _viewerKey(), 'p_reaction': reaction});

  /// The answer that counts (the first one) and the results.
  Future<(int, StoryResults)> answer(String id, int answer) async {
    final data = await _supabase
        .rpc('story_answer', params: {'p_id': id, 'p_key': await _viewerKey(), 'p_answer': answer}) as Map;
    return ((data['mine'] as num?)?.toInt() ?? answer, StoryResults.parse(data)!);
  }
}
