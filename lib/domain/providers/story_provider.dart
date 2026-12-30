import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/story_model.dart';
import 'package:jugendkompass_app/data/repositories/story_repository.dart';
import 'package:jugendkompass_app/data/services/user_preferences_service.dart';
import 'package:jugendkompass_app/domain/providers/language_provider.dart';
import 'package:jugendkompass_app/domain/providers/supabase_provider.dart';

final storyRepositoryProvider = Provider<StoryRepository>((ref) => StoryRepository(ref.watch(supabaseProvider)));

typedef StoriesState = ({List<Story> stories, Set<String> seen});

/// The stories of the last 24 hours and which of them were seen here.
class StoriesNotifier extends AsyncNotifier<StoriesState> {
  static const _keySeen = 'stories_seen';

  StoryRepository get _repo => ref.read(storyRepositoryProvider);

  /// Last successful load, for the refresh after coming back to the app.
  DateTime? loadedAt;

  @override
  Future<StoriesState> build() async {
    final language = ref.watch(languageProvider).locale.languageCode;
    final seen = UserPreferencesService.instance.getStringList(_keySeen).toSet();
    try {
      final stories = await _repo.load(language);
      loadedAt = DateTime.now();
      return (stories: stories, seen: seen);
    } catch (e) {
      // Offline, or a server without stories: the home screen works without.
      debugPrint('[Stories] load failed: $e');
      return (stories: state.valueOrNull?.stories ?? const <Story>[], seen: seen);
    }
  }

  void markSeen(String id) {
    final now = state.valueOrNull;
    if (now == null || now.seen.contains(id)) return;
    // Only ids still online are worth remembering.
    final online = now.stories.map((s) => s.id).toSet();
    final seen = {...now.seen.where(online.contains), id};
    state = AsyncData((stories: now.stories, seen: seen));
    unawaited(UserPreferencesService.instance.setStringList(_keySeen, seen.toList()));
    _send(() => _repo.seen(id));
  }

  void react(String id, String? reaction) {
    _replace(id, (s) => s.reactedWith(reaction));
    _send(() => _repo.react(id, reaction));
  }

  /// Throws when the answer did not reach the server.
  Future<void> answer(String id, int answer) async {
    final (mine, results) = await _repo.answer(id, answer);
    _replace(id, (s) => s.answeredWith(mine, results));
  }

  void _replace(String id, Story Function(Story) change) {
    final now = state.valueOrNull;
    if (now == null) return;
    state = AsyncData((stories: [for (final s in now.stories) s.id == id ? change(s) : s], seen: now.seen));
  }

  /// Views and reactions are only counted; losing one is no error for the user.
  void _send(Future<void> Function() call) =>
      unawaited(call().catchError((Object e) => debugPrint('[Stories] $e')));
}

final storiesProvider = AsyncNotifierProvider<StoriesNotifier, StoriesState>(StoriesNotifier.new);
