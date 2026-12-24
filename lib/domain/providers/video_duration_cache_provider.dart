import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jugendkompass_app/data/models/video_model.dart';

/// Cache provider for video durations to avoid re-fetching from network
final videoDurationCacheProvider = StateNotifierProvider<VideoDurationCache, Map<String, int>>((ref) {
  return VideoDurationCache({});
});

class VideoDurationCache extends StateNotifier<Map<String, int>> {
  VideoDurationCache(super.state);

  Future<int> getDuration(VideoModel video) async {
    // Return cached duration if available
    if (state.containsKey(video.id)) {
      return state[video.id]!;
    }

    // If video model already has duration, cache and return it
    if (video.duration != null && video.duration! > 0) {
      state = {...state, video.id: video.duration!};
      return video.duration!;
    }

    // Nicht aus der Videodatei laden (große Dateien blockieren den Server)
    return 0;
  }
}
